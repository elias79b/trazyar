-- گردش مانده فقط بین اسفند قطعی سال قبل و فروردین باز همان شرکت انجام می‌شود.
alter table public.income_receivables
  add column carried_from_id uuid references public.income_receivables(id) deferrable initially deferred;
alter table public.payables
  add column carried_from_id uuid references public.payables(id) deferrable initially deferred;
create unique index receivable_carried_once on public.income_receivables(fiscal_period_id, carried_from_id) where carried_from_id is not null;
create unique index payable_carried_once on public.payables(fiscal_period_id, carried_from_id) where carried_from_id is not null;

create function tarazyar_reports.preserve_balance_origin()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    if new.carried_from_id is distinct from old.carried_from_id
      or (old.carried_from_id is not null and
        (new.fiscal_period_id is distinct from old.fiscal_period_id or new.company_id is distinct from old.company_id)) then
      raise exception 'تغییر منشأ سند انتقالی مجاز نیست.';
    end if;
  elsif new.carried_from_id is not null and current_user in ('authenticated', 'anon') then
    raise exception 'سند انتقالی را از گزینهٔ انتقال مانده ایجاد کنید.';
  end if;
  return new;
end;
$$;
revoke all on function tarazyar_reports.preserve_balance_origin() from public, anon, authenticated;
create trigger preserve_balance_origin before insert or update of carried_from_id, fiscal_period_id, company_id on public.income_receivables
for each row execute function tarazyar_reports.preserve_balance_origin();
create trigger preserve_balance_origin before insert or update of carried_from_id, fiscal_period_id, company_id on public.payables
for each row execute function tarazyar_reports.preserve_balance_origin();

create function public.carry_prior_year_open_balances(p_module text, p_period_id uuid)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  company uuid;
  fiscal_year int;
  source_period uuid;
  target_month int;
  period_status text;
  period_table text;
  moved integer;
begin
  case p_module
    when 'receivable' then period_table := 'income_receivable_fiscal_periods';
    when 'payable' then period_table := 'payable_fiscal_periods';
    else raise exception 'نوع حساب نامعتبر است.';
  end case;
  if actor is null then raise exception using errcode = '42501', message = 'ابتدا وارد حساب شوید.'; end if;
  -- قفل مقصد، انتقال را با ارسال دوره و درخواست‌های هم‌زمان هماهنگ می‌کند.
  execute format('select p.company_id, p.year, p.month, p.status from public.%I p
    where p.id=$1 and exists (
      select 1 from public.company_users cu join public.users u on u.id=cu.user_id
      where cu.company_id=p.company_id and cu.user_id=$2 and cu.role=''accountant'' and cu.is_active
        and u.role=''accountant'' and u.is_active
    ) and public.user_can_access_company(p.company_id) for update of p', period_table)
  into company, fiscal_year, target_month, period_status using p_period_id, actor;
  if company is null then raise exception using errcode = '42501', message = 'به این دوره دسترسی ثبت ندارید.'; end if;
  if target_month <> 1 or period_status <> 'open' then
    raise exception 'انتقال مانده فقط در دورهٔ باز فروردین امکان‌پذیر است.';
  end if;

  execute format('select p.id from public.%I p where p.company_id=$1 and p.year=$2 and p.month=12
      and p.status in (''approved'', ''closed'') order by p.id limit 1 for share', period_table)
  into source_period using company, fiscal_year - 1;
  if source_period is null then raise exception 'دورهٔ تأییدشدهٔ اسفند سال قبل پیدا نشد.'; end if;

  if p_module = 'receivable' then
    insert into public.income_receivables
      (company_id, fiscal_period_id, title, amount, received_documents_amount, description, created_by, status, carried_from_id)
    select company, p_period_id, r.title, r.amount - coalesce(r.received_documents_amount,0), 0,
      r.description, actor, 'open', r.id
    from public.income_receivables r
    where r.company_id=company and r.fiscal_period_id=source_period
      and r.amount > coalesce(r.received_documents_amount,0)
    on conflict (fiscal_period_id, carried_from_id) where carried_from_id is not null do nothing;
  else
    insert into public.payables
      (company_id, fiscal_period_id, creditor_name, title, amount, due_date, reference_number, description, created_by, status, carried_from_id)
    select company, p_period_id, r.creditor_name, r.title, r.amount, r.due_date,
      r.reference_number, r.description, actor, 'pending', r.id
    from public.payables r
    where r.company_id=company and r.fiscal_period_id=source_period and r.status='pending' and r.amount > 0
    on conflict (fiscal_period_id, carried_from_id) where carried_from_id is not null do nothing;
  end if;
  get diagnostics moved = row_count;
  return moved;
end;
$$;
revoke all on function public.carry_prior_year_open_balances(text, uuid) from public, anon, service_role;
grant execute on function public.carry_prior_year_open_balances(text, uuid) to authenticated;

-- مبلغ خالص واحد مستقلاً ثبت می‌شود. NULL یعنی برای سوابق قدیمی مبلغ قابل استناد موجود نیست.
alter table public.payroll_cost_center_records
  add column net_paid_amount numeric(20,2) check (net_paid_amount between 0 and 90071992547409),
  add column net_confirmed_by uuid,
  add column net_confirmed_at timestamptz;

create function tarazyar_reports.payroll_period_net(p_company uuid, p_period uuid)
returns numeric language sql stable set search_path = '' as $$
  select case when count(*) > 0 then
    case when count(*) = count(u.net_paid_amount) then sum(u.net_paid_amount) end
  else (
    select sum(r.net_salary) from public.payroll_records r
    where r.company_id=p_company and r.payroll_period_id=p_period
  ) end
  from public.payroll_cost_center_records u
  where u.company_id=p_company and u.payroll_period_id=p_period;
$$;
revoke all on function tarazyar_reports.payroll_period_net(uuid, uuid) from public, anon, authenticated;

create function tarazyar_reports.require_payroll_unit_net()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.status in ('pending_ceo','consultant_approved')
    and (tg_op='INSERT' or new.status is distinct from old.status)
    and exists (
      select 1 from public.payroll_cost_center_records u
      where u.payroll_period_id=new.id and u.company_id=new.company_id and u.net_paid_amount is null
    ) then
    raise exception 'ابتدا خالص پرداختی همهٔ واحدهای این دوره را ثبت کنید.';
  end if;
  return new;
end;
$$;
revoke all on function tarazyar_reports.require_payroll_unit_net() from public, anon, authenticated;
create trigger require_payroll_unit_net before insert or update of status on public.payroll_periods
for each row execute function tarazyar_reports.require_payroll_unit_net();


create function tarazyar_reports.lock_payroll_unit_parent(p_id uuid)
returns text language plpgsql security definer set search_path = '' as $$
declare period_status text;
begin
  select p.status into period_status from public.payroll_periods p
  where p.id=p_id and (public.user_can_access_company(p.company_id) or session_user = current_user)
  for share;
  return period_status;
end;
$$;
revoke all on function tarazyar_reports.lock_payroll_unit_parent(uuid) from public, anon;
grant execute on function tarazyar_reports.lock_payroll_unit_parent(uuid) to authenticated;
create or replace function tarazyar_reports.lock_payroll_unit_period()
returns trigger language plpgsql set search_path = '' as $$
declare
  period_id uuid;
  period_status text;
begin
  if current_user in ('authenticated','anon') and tg_op <> 'DELETE' then
    if (tg_op='INSERT' and (new.net_confirmed_by is not null or new.net_confirmed_at is not null)) or
       (tg_op='UPDATE' and (new.net_confirmed_by is distinct from old.net_confirmed_by or
                          new.net_confirmed_at is distinct from old.net_confirmed_at)) then
      raise exception 'اطلاعات تأیید خالص را سامانه ثبت می‌کند.';
    end if;
  end if;
  if tg_op = 'UPDATE' and new.payroll_period_id is distinct from old.payroll_period_id then
    raise exception 'انتقال ثبت حقوق واحد به دورهٔ دیگر مجاز نیست.';
  end if;
  period_id := case when tg_op = 'DELETE' then old.payroll_period_id else new.payroll_period_id end;
  select tarazyar_reports.lock_payroll_unit_parent(period_id) into period_status;
  if tg_op = 'DELETE' and period_status is null and pg_trigger_depth() > 1 then return old; end if;
  if tg_op = 'UPDATE' and current_user not in ('authenticated','anon')
    and period_status in ('consultant_approved','paid')
    and old.net_paid_amount is null and new.net_paid_amount is not null
    and new.net_confirmed_by is not null and new.net_confirmed_at is not null
    and (to_jsonb(new) - array['net_paid_amount','net_confirmed_by','net_confirmed_at']) =
        (to_jsonb(old) - array['net_paid_amount','net_confirmed_by','net_confirmed_at']) then
    return new;
  end if;
  if period_status is distinct from 'draft' then
    raise exception 'ثبت حقوق واحد فقط در دورهٔ پیش‌نویس قابل ویرایش است.';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

-- فقط مشاور شرکت یا مالک می‌تواند خالص فاقد ثبت در سابقهٔ قطعی را مستند کند.
create function public.confirm_legacy_payroll_unit_net(p_unit_id uuid, p_net numeric)
returns void language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  period public.payroll_periods;
begin
  if actor is null or not exists (
    select 1 from public.users u where u.id=actor and u.is_active and u.role in ('consultant','owner')
  ) then raise exception using errcode = '42501', message = 'تأیید خالص سابقه در اختیار مشاور یا مالک است.'; end if;
  if p_net is null or p_net not between 0 and 90071992547409 or p_net <> round(p_net,2) then
    raise exception 'خالص پرداختی معتبر نیست.';
  end if;
  select p.* into period from public.payroll_cost_center_records u join public.payroll_periods p
    on p.id=u.payroll_period_id and p.company_id=u.company_id
  where u.id=p_unit_id and public.user_can_access_company(p.company_id)
    and p.status in ('consultant_approved','paid') for update of p;
  if not found then raise exception using errcode='42501', message='سابقهٔ قطعی در این شرکت در دسترس نیست.'; end if;
  update public.payroll_cost_center_records
  set net_paid_amount=p_net, net_confirmed_by=actor, net_confirmed_at=now()
  where id=p_unit_id and company_id=period.company_id and net_paid_amount is null;
  if not found then raise exception 'خالص این سابقه قبلاً تأیید شده است.'; end if;
  perform tarazyar_reports.sync_open_payroll_expense(period.company_id, period.period_year, period.period_month);
end;
$$;
revoke all on function public.confirm_legacy_payroll_unit_net(uuid, numeric) from public, anon, service_role;
grant execute on function public.confirm_legacy_payroll_unit_net(uuid, numeric) to authenticated;
create or replace function tarazyar_reports.sync_open_payroll_expense(p_company_id uuid, p_year int, p_month int)
returns void language plpgsql security definer set search_path = '' as $$
declare
  expense_period uuid;
  category uuid;
  payroll_amount numeric;
begin
  select e.id into expense_period from public.expense_fiscal_periods e
  where e.company_id = p_company_id and e.year = p_year and e.month = p_month and e.status = 'open'
  for update;
  if expense_period is null then return; end if;

  -- سوابق دستی با کدهای قدیمی دوباره در جمع وارد نمی‌شوند.
  if exists (
    select 1 from public.expense_recognitions r join public.expense_categories c on c.id = r.category_id
    where r.fiscal_period_id = expense_period and c.code is distinct from 'OP-PAYROLL'
      and r.amount > 0 and tarazyar_reports.is_payroll_expense_category(c.code, c.name)
  ) then
    return;
  end if;

  -- اگر حتی یک دورهٔ دارای واحد خالص کامل ندارد، جمع ناقص منتشر نمی‌شود.
  select case when count(*) filter (where net.amount is null and exists (
    select 1 from public.payroll_cost_center_records u where u.payroll_period_id=p.id and u.company_id=p.company_id
  ))=0 then sum(net.amount) end into payroll_amount
  from public.payroll_periods p
  cross join lateral (select tarazyar_reports.payroll_period_net(p.company_id,p.id) amount) net
  where p.company_id=p_company_id and p.period_year=p_year and p.period_month=p_month
    and p.status in ('consultant_approved','paid');

  if payroll_amount is null then
    -- مبلغی که قبلاً خودکار از کل هزینه ساخته شده، دیگر نباید در پیش‌نویس ظاهر شود.
    delete from public.expense_recognitions r using public.expense_categories c
    where c.id=r.category_id and r.fiscal_period_id=expense_period and r.company_id=p_company_id
      and c.code='OP-PAYROLL'
      and r.description in ('انتقال خودکار از حقوق و دستمزد تأییدشدهٔ همین ماه', 'خالص پرداختی حقوق و دستمزد از دورهٔ تأییدشدهٔ همین ماه');
    return;
  end if;

  insert into public.expense_categories (company_id, code, name, expense_type, is_active, is_system)
  values (p_company_id, 'OP-PAYROLL', 'حقوق و دستمزد', 'operational', true, true)
  on conflict (company_id, code) do update set is_active = true, is_system = true
  returning id into category;

  insert into public.expense_recognitions (company_id, fiscal_period_id, category_id, amount, description)
  values (p_company_id, expense_period, category, payroll_amount, 'خالص پرداختی حقوق و دستمزد از دورهٔ تأییدشدهٔ همین ماه')
  on conflict (fiscal_period_id, category_id) do update
  set amount = excluded.amount, description = excluded.description, updated_at = now()
  where public.expense_recognitions.amount is distinct from excluded.amount
     or public.expense_recognitions.description is distinct from excluded.description;
end;
$$;
create or replace function tarazyar_reports.prepare_payroll_expense_for_submission()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.status = 'open' and new.status = 'submitted_to_company_admin' then
    if exists (
      select 1 from public.payroll_periods p
      where p.company_id = old.company_id and p.period_year = old.year and p.period_month = old.month
      and p.status not in ('consultant_approved', 'paid', 'cancelled')
      and (exists (select 1 from public.payroll_cost_center_records u where u.payroll_period_id = p.id)
           or exists (select 1 from public.payroll_records r where r.payroll_period_id = p.id))
    ) then
      raise exception 'حقوق این ماه هنوز تأیید نهایی نشده است. پیش‌نویس هزینه قابل ذخیره است.';
    end if;
    if exists (
      select 1 from public.payroll_periods p
      join public.payroll_cost_center_records u on u.payroll_period_id=p.id and u.company_id=p.company_id
      where p.company_id=old.company_id and p.period_year=old.year and p.period_month=old.month
        and p.status in ('consultant_approved','paid') and u.net_paid_amount is null
    ) then
      raise exception 'خالص پرداختی حقوق این ماه کامل نیست. پیش‌نویس هزینه قابل ذخیره است.';
    end if;
    perform tarazyar_reports.sync_open_payroll_expense(old.company_id, old.year, old.month);
  end if;
  return new;
end;
$$;
-- تصحیح ردیف‌های خودکار فقط در پیش‌نویس دوره‌های باز انجام می‌شود.
do $$
declare p record;
begin
  for p in select distinct company_id, period_year, period_month from public.payroll_periods
    where status in ('consultant_approved', 'paid')
  loop
    perform tarazyar_reports.sync_open_payroll_expense(p.company_id, p.period_year, p.period_month);
  end loop;
end;
$$;
