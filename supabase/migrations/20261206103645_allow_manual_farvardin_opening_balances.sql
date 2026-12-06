-- ماندهٔ دستی فقط در فروردین باز و برای حسابدار همان شرکت ثبت می‌شود.
alter table public.income_receivables
  add column is_manual_opening_balance boolean not null default false;
alter table public.payables
  add column is_manual_opening_balance boolean not null default false;

create function tarazyar_reports.validate_manual_opening_balance()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  period_table text;
  allowed boolean;
  transferred boolean;
begin
  if tg_op = 'UPDATE' then
    if new.is_manual_opening_balance is distinct from old.is_manual_opening_balance
      or (old.is_manual_opening_balance and
        (new.fiscal_period_id is distinct from old.fiscal_period_id
         or new.company_id is distinct from old.company_id)) then
      raise exception 'تغییر منشأ سند افتتاحیه مجاز نیست.';
    end if;
    return new;
  end if;
  if not new.is_manual_opening_balance then return new; end if;
  if new.amount is null or new.amount <= 0 or new.carried_from_id is not null then
    raise exception 'برای افتتاحیهٔ دستی مبلغ مثبت وارد کنید.';
  end if;
  if actor is null or new.created_by is distinct from actor then
    raise exception using errcode = '42501', message = 'به این دوره دسترسی ثبت ندارید.';
  end if;

  period_table := case tg_table_name
    when 'income_receivables' then 'income_receivable_fiscal_periods'
    when 'payables' then 'payable_fiscal_periods'
  end;

  -- هر دو روش از قفل همین دوره استفاده می‌کنند تا مانده دوبار ثبت نشود.
  execute format('select p.month=1 and p.status=''open'' from public.%I p
    where p.id=$1 and p.company_id=$2 and exists (
      select 1 from public.company_users cu join public.users u on u.id=cu.user_id
      where cu.company_id=p.company_id and cu.user_id=$3 and cu.role=''accountant'' and cu.is_active
        and u.role=''accountant'' and u.is_active
    ) and public.user_can_access_company(p.company_id) for update of p', period_table)
  into allowed using new.fiscal_period_id, new.company_id, actor;
  if allowed is null then
    raise exception using errcode = '42501', message = 'به این دوره دسترسی ثبت ندارید.';
  end if;
  if not allowed then
    raise exception 'افتتاحیهٔ دستی فقط در دورهٔ باز فروردین ثبت می‌شود.';
  end if;
  execute format('select exists (
    select 1 from public.%I where fiscal_period_id=$1 and company_id=$2 and carried_from_id is not null
  )', tg_table_name) into transferred using new.fiscal_period_id, new.company_id;
  if transferred then
    raise exception 'ماندهٔ این دوره از سال قبل منتقل شده است.';
  end if;
  return new;
end;
$$;
revoke all on function tarazyar_reports.validate_manual_opening_balance() from public, anon, authenticated;

create trigger validate_manual_opening_balance
before insert or update of is_manual_opening_balance, fiscal_period_id, company_id on public.income_receivables
for each row execute function tarazyar_reports.validate_manual_opening_balance();
create trigger validate_manual_opening_balance
before insert or update of is_manual_opening_balance, fiscal_period_id, company_id on public.payables
for each row execute function tarazyar_reports.validate_manual_opening_balance();

create or replace function public.carry_prior_year_open_balances(p_module text, p_period_id uuid)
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

  if (p_module = 'receivable' and exists (
    select 1 from public.income_receivables
    where fiscal_period_id=p_period_id and company_id=company and is_manual_opening_balance
  )) or (p_module = 'payable' and exists (
    select 1 from public.payables
    where fiscal_period_id=p_period_id and company_id=company and is_manual_opening_balance
  )) then
    raise exception 'ماندهٔ افتتاحیهٔ این دوره قبلاً دستی ثبت شده است.';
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
