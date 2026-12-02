-- ماندهٔ دفاتر از گردش حساب محاسبه می‌شود. ماندهٔ صورتحساب بانک ورودی مستقل است.
create or replace function public.calculate_bank_period_closing()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.ledger_balance := round(
    coalesce(new.opening_balance, 0) + coalesce(new.debit_turnover, 0) -
    coalesce(new.credit_turnover, 0), 2
  );
  new.discrepancy := round(coalesce(new.closing_balance, 0) - new.ledger_balance, 2);
  new.updated_at := now();
  return new;
end;
$$;

-- اجرای دوباره، فقط ماه‌های جاافتاده را ایجاد می‌کند.
create or replace function public.create_income_receivable_fiscal_year(
  p_company_id uuid, p_year integer, p_title text default null
) returns public.income_receivable_fiscal_years
language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  fiscal_year public.income_receivable_fiscal_years;
begin
  if actor is null or not public.user_can_access_company(p_company_id) or not (
    public.user_has_company_permission(p_company_id, 'income.periods.create') or
    public.user_has_company_permission(p_company_id, 'income.receivables.entry') or
    exists (select 1 from public.users u where u.id = actor and u.role = 'owner' and u.is_active)
  ) then
    raise exception using errcode = '42501', message = 'مجوز ایجاد سال مالی دریافتنی را ندارید.';
  end if;
  if p_year is null or p_year not between 1300 and 1600 then
    raise exception 'سال مالی نامعتبر است.';
  end if;

  insert into public.income_receivable_fiscal_years (company_id, year, title, status, created_by)
  values (p_company_id, p_year, coalesce(nullif(btrim(p_title), ''), 'سال مالی مطالبات ' || p_year), 'open', actor)
  on conflict (company_id, year) do nothing;
  select * into strict fiscal_year from public.income_receivable_fiscal_years
  where company_id = p_company_id and year = p_year;
  perform public.ensure_income_receivable_fiscal_periods(fiscal_year.id);
  return fiscal_year;
end;
$$;

-- جمع زیرسرفصل‌ها در همان ردیف درآمد نگه داشته می‌شود تا گزارش‌های موجود دوباره‌شماری نکنند.
alter table public.income_categories add constraint income_category_company_identity unique (company_id, id);
create table public.income_subcategories (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null,
  parent_category_id uuid not null,
  name text not null check (char_length(btrim(name)) between 1 and 100),
  is_active boolean not null default true,
  constraint income_subcategory_same_company foreign key (company_id, parent_category_id)
    references public.income_categories (company_id, id) on delete restrict
);
create unique index income_subcategory_name_unique on public.income_subcategories (parent_category_id, lower(btrim(name)));
create index income_subcategory_company_idx on public.income_subcategories (company_id);
alter table public.income_subcategories enable row level security;
revoke all on table public.income_subcategories from public, anon, authenticated;
grant select on table public.income_subcategories to authenticated;
grant insert (company_id, parent_category_id, name) on table public.income_subcategories to authenticated;
grant update (is_active) on table public.income_subcategories to authenticated;
create policy income_subcategories_read on public.income_subcategories for select to authenticated
using (public.user_can_access_company(company_id));
create policy income_subcategories_create on public.income_subcategories for insert to authenticated
with check (public.user_can_access_company(company_id) and exists (
  select 1 from public.company_users cu where cu.company_id = income_subcategories.company_id
  and cu.user_id = (select auth.uid()) and cu.role = 'accountant' and cu.is_active
));
create policy income_subcategories_set_active on public.income_subcategories for update to authenticated
using (public.user_can_access_company(company_id) and exists (
  select 1 from public.company_users cu where cu.company_id = income_subcategories.company_id
  and cu.user_id = (select auth.uid()) and cu.role = 'accountant' and cu.is_active
)) with check (public.user_can_access_company(company_id));
alter table public.income_recognitions add column breakdown jsonb;

create function tarazyar_reports.total_income_breakdown()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  valid_count integer;
  total numeric;
begin
  if new.breakdown is null then
    if tg_op = 'UPDATE' and old.breakdown is not null then
      raise exception 'مبلغ این سرفصل از زیرسرفصل‌ها محاسبه می‌شود.';
    end if;
    if exists (select 1 from public.income_subcategories c
      where c.company_id = new.company_id and c.parent_category_id = new.category_id and c.is_active) then
      raise exception 'برای این سرفصل، مبلغ‌ها را به تفکیک زیرسرفصل ثبت کنید.';
    end if;
    return new;
  end if;
  if jsonb_typeof(new.breakdown) is distinct from 'array' then
    raise exception 'ساختار زیرسرفصل‌های درآمد نامعتبر است.';
  end if;
  if jsonb_array_length(new.breakdown) not between 1 and 200 or
     octet_length(new.breakdown::text) > 40000 then
    raise exception 'تعداد زیرسرفصل‌های درآمد نامعتبر است.';
  end if;
  if tg_op = 'UPDATE' and new.breakdown = old.breakdown and new.amount is distinct from old.amount then
    raise exception 'مبلغ این سرفصل از زیرسرفصل‌ها محاسبه می‌شود.';
  end if;
  select count(distinct c.id), sum(x.amount) into valid_count, total
  from jsonb_to_recordset(new.breakdown) x(subcategory_id uuid, amount numeric)
  join public.income_subcategories c on c.id = x.subcategory_id and c.company_id = new.company_id
    and c.parent_category_id = new.category_id
  where x.amount between 0 and 45000000000000 and x.amount = round(x.amount, 2);
  if valid_count <> jsonb_array_length(new.breakdown) or total > 90071992547409 then
    raise exception 'نام یا مبلغ یک یا چند زیرسرفصل معتبر نیست.';
  end if;
  new.amount := total;
  if tg_op = 'UPDATE' then
    new.created_by := coalesce(old.created_by, new.created_by);
  end if;
  return new;
end;
$$;
revoke all on function tarazyar_reports.total_income_breakdown() from public, anon, authenticated;
create trigger income_recognition_total_breakdown
before insert or update of breakdown, amount, company_id, category_id on public.income_recognitions
for each row execute function tarazyar_reports.total_income_breakdown();

-- ثبت پیش‌نویس هزینه همان مسیر تراکنشی ورود فایل را با مبلغ اعشاری به کار می‌گیرد.
create or replace function public.import_accounting_recognitions(
  p_module text, p_period_id uuid, p_values jsonb
) returns integer
language plpgsql
security invoker
set search_path = ''
as $import$
declare
  actor uuid := auth.uid();
  company uuid;
  period_status text;
  row_count integer;
  valid_rows integer;
begin
  if actor is null then
    raise exception using errcode = '42501', message = 'Active company accountant required';
  end if;
  if p_module is null or p_module not in ('income','expense')
    or jsonb_typeof(p_values) is distinct from 'array' then
    raise exception using errcode = '22023', message = 'Invalid import type';
  end if;
  row_count := jsonb_array_length(p_values);
  if row_count not between 1 and 200 or octet_length(p_values::text) > 524288 then
    raise exception using errcode = '22023', message = 'Invalid import size';
  end if;

  -- قفل دوره تا پایان تراکنش مانع هم‌زمانی ورود فایل و ارسال دوره می‌شود.
  execute format('select p.company_id, p.status from public.%I p
    where p.id = $1 and exists (
      select 1 from public.company_users cu
      where cu.company_id = p.company_id and cu.user_id = $2
        and cu.role = ''accountant'' and cu.is_active
    ) for update of p', p_module || '_fiscal_periods')
  into company, period_status using p_period_id, actor;
  if company is null or period_status <> 'open' then
    raise exception using errcode = '42501', message = 'Open assigned accounting period required';
  end if;

  execute format('select count(distinct r.category_id)
    from jsonb_to_recordset($1) as r(category_id uuid, amount numeric, description text)
    join public.%I c on c.id = r.category_id and c.company_id = $2 and c.is_active
    where r.amount between 0 and 9007199254740991 and r.amount = case when $3 = ''expense'' then round(r.amount, 2) else trunc(r.amount) end
      and coalesce(char_length(r.description),0) <= 2000', p_module || '_categories')
  into valid_rows using p_values, company, p_module;
  if valid_rows <> row_count then
    raise exception using errcode = '22023', message = 'Invalid or duplicate accounting row';
  end if;

  execute format('insert into public.%I (
    company_id, fiscal_period_id, category_id, amount, description, created_by
  ) select $1, $2, r.category_id, r.amount, r.description, $3
    from jsonb_to_recordset($4) as r(category_id uuid, amount numeric, description text)
  on conflict (fiscal_period_id, category_id) do update
    set amount = excluded.amount, description = excluded.description, updated_at = now()',
    p_module || '_recognitions') using company, p_period_id, actor, p_values;
  return row_count;
end;
$import$;

-- عنوان و کدهای حقوق برای سابقه قابل نمایش هستند. ثبت مبلغ فقط از مسیر حقوق انجام می‌شود.
create function tarazyar_reports.is_payroll_expense_category(p_code text, p_name text)
returns boolean language sql immutable set search_path = '' as $$
  select coalesce(upper(btrim(p_code)) in ('OP-PAYROLL', 'OP-012'), false)
    or coalesce(btrim(replace(p_name, '‌', ' ')) ~
      '(^حقوق$|حقوق[[:space:]]+و[[:space:]]+(مزایا|دستمزد)|دستمزد|حقوق[[:space:]]+کارکنان)', false);
$$;

revoke all on function tarazyar_reports.is_payroll_expense_category(text, text) from public, anon;
grant execute on function tarazyar_reports.is_payroll_expense_category(text, text) to authenticated;

create function tarazyar_reports.lock_payroll_expense_input()
returns trigger language plpgsql set search_path = '' as $$
declare
  category_is_payroll boolean := false;
  previous_category uuid;
  next_category uuid;
begin
  if current_user not in ('authenticated', 'anon') or (tg_op = 'DELETE' and pg_trigger_depth() > 1) then
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;
  if tg_table_name = 'expense_categories' then
    if tg_op <> 'INSERT' then
      category_is_payroll := tarazyar_reports.is_payroll_expense_category(old.code, old.name);
    end if;
    if tg_op <> 'DELETE' then
      category_is_payroll := category_is_payroll or tarazyar_reports.is_payroll_expense_category(new.code, new.name);
    end if;
  else
    if tg_op <> 'INSERT' then previous_category := old.category_id; end if;
    if tg_op <> 'DELETE' then next_category := new.category_id; end if;
    select exists (
      select 1 from public.expense_categories c
      where c.id in (previous_category, next_category)
      and tarazyar_reports.is_payroll_expense_category(c.code, c.name)
    ) into category_is_payroll;
  end if;
  if category_is_payroll then
    raise exception 'هزینهٔ حقوق فقط به‌صورت خودکار از ماژول حقوق و دستمزد ثبت می‌شود.';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;
revoke all on function tarazyar_reports.lock_payroll_expense_input() from public, anon, authenticated;
create trigger lock_payroll_expense_category before insert or update or delete on public.expense_categories
for each row execute function tarazyar_reports.lock_payroll_expense_input();
create trigger lock_payroll_expense_recognition before insert or update or delete on public.expense_recognitions
for each row execute function tarazyar_reports.lock_payroll_expense_input();

CREATE OR REPLACE FUNCTION public.ensure_default_expense_categories(p_company_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if pg_trigger_depth() = 0 and not public.user_can_access_company(p_company_id) then
    raise exception 'دسترسی به شرکت مجاز نیست' using errcode = '42501';
  end if;


  if p_company_id is null then
    raise exception 'شناسه شرکت الزامی است.';
  end if;

  if not exists (
    select 1
    from public.companies
    where id = p_company_id
  ) then
    raise exception 'شرکت پیدا نشد.';
  end if;


  insert into public.expense_categories (
    company_id,
    code,
    name,
    expense_type,
    is_active
  )
  values
    (p_company_id, 'NON-001', 'هزینه مالی و کارمزد بانکی', 'non_operational', true),
    (p_company_id, 'NON-002', 'جرائم و خسارات', 'non_operational', true),
    (p_company_id, 'NON-003', 'سایر هزینه‌های غیرعملیاتی', 'non_operational', true),

    (p_company_id, 'OP-001', 'مواد و ملزومات', 'operational', true),
    (p_company_id, 'OP-002', 'اجاره', 'operational', true),
    (p_company_id, 'OP-003', 'برق', 'operational', true),
    (p_company_id, 'OP-004', 'آب', 'operational', true),
    (p_company_id, 'OP-005', 'گاز', 'operational', true),
    (p_company_id, 'OP-006', 'تعمیر و نگهداری', 'operational', true),
    (p_company_id, 'OP-007', 'حمل و نقل', 'operational', true),
    (p_company_id, 'OP-008', 'بازاریابی و تبلیغات', 'operational', true),
    (p_company_id, 'OP-009', 'خدمات و پیمانکاری', 'operational', true),
    (p_company_id, 'OP-010', 'استهلاک', 'operational', true),
    (p_company_id, 'OP-011', 'سایر هزینه‌های عملیاتی', 'operational', true)

  on conflict (company_id, code)
  do update set
    name = excluded.name,
    expense_type = excluded.expense_type,
    is_active = true;

end;
$function$;

-- ثبت واحد هم مانند سرفصل هزینه با ارسال دوره قفل می‌شود.
create function tarazyar_reports.lock_payroll_unit_period()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  period_id uuid;
  period_status text;
begin
  if tg_op = 'UPDATE' and new.payroll_period_id is distinct from old.payroll_period_id then
    raise exception 'انتقال ثبت حقوق واحد به دورهٔ دیگر مجاز نیست.';
  end if;
  period_id := case when tg_op = 'DELETE' then old.payroll_period_id else new.payroll_period_id end;
  select p.status into period_status from public.payroll_periods p where p.id = period_id for share;
  if tg_op = 'DELETE' and period_status is null and pg_trigger_depth() > 1 then return old; end if;
  if period_status is distinct from 'draft' then
    raise exception 'ثبت حقوق واحد فقط در دورهٔ پیش‌نویس قابل ویرایش است.';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;
revoke all on function tarazyar_reports.lock_payroll_unit_period() from public, anon, authenticated;
create trigger lock_payroll_unit_period before insert or update or delete on public.payroll_cost_center_records
for each row execute function tarazyar_reports.lock_payroll_unit_period();

create function tarazyar_reports.payroll_unit_total(u public.payroll_cost_center_records)
returns numeric language sql immutable set search_path = '' as $$
  select coalesce(u.base_salary,0) + coalesce(u.seniority_salary,0) + coalesce(u.meal_allowance,0) +
    coalesce(u.housing_allowance,0) + coalesce(u.marital_allowance,0) + coalesce(u.overtime_amount,0) +
    coalesce(u.mission_allowance,0) + coalesce(u.performance_bonus,0) + coalesce(u.production_increase_bonus,0) +
    coalesce(u.monthly_seniority_benefit,0) + coalesce(u.monthly_end_service_bonus,0) + coalesce(u.mission_travel_cost,0) +
    coalesce(u.employer_insurance,0) + coalesce(u.unemployment_insurance,0);
$$;

create function tarazyar_reports.sync_open_payroll_expense(p_company_id uuid, p_year int, p_month int)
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

  -- اسناد فردی فقط برای دوره‌های قدیمی که ثبت واحدی ندارند استفاده می‌شوند.
  select sum(coalesce(units.amount, people.amount)) into payroll_amount
  from public.payroll_periods p
  cross join lateral (
    select sum(tarazyar_reports.payroll_unit_total(u)) amount
    from public.payroll_cost_center_records u where u.payroll_period_id = p.id and u.company_id = p.company_id
  ) units
  cross join lateral (
    select sum(coalesce(r.gross_salary, 0) + coalesce(r.employer_insurance, 0)) amount
    from public.payroll_records r where r.payroll_period_id = p.id and r.company_id = p.company_id and units.amount is null
  ) people
  where p.company_id = p_company_id and p.period_year = p_year and p.period_month = p_month
    and p.status in ('consultant_approved', 'paid');
  if payroll_amount is null then return; end if;

  insert into public.expense_categories (company_id, code, name, expense_type, is_active, is_system)
  values (p_company_id, 'OP-PAYROLL', 'حقوق و دستمزد', 'operational', true, true)
  on conflict (company_id, code) do update set is_active = true, is_system = true
  returning id into category;

  insert into public.expense_recognitions (company_id, fiscal_period_id, category_id, amount, description)
  values (p_company_id, expense_period, category, payroll_amount, 'انتقال خودکار از حقوق و دستمزد تأییدشدهٔ همین ماه')
  on conflict (fiscal_period_id, category_id) do update
  set amount = excluded.amount, description = excluded.description, updated_at = now()
  where public.expense_recognitions.amount is distinct from excluded.amount
     or public.expense_recognitions.description is distinct from excluded.description;
end;
$$;
revoke all on function tarazyar_reports.sync_open_payroll_expense(uuid, int, int) from public, anon, authenticated;

create function tarazyar_reports.refresh_payroll_expense()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_table_name = 'payroll_periods' then
    if new.status in ('consultant_approved', 'paid') and
       (tg_op = 'INSERT' or new.status is distinct from old.status) then
      perform tarazyar_reports.sync_open_payroll_expense(new.company_id, new.period_year, new.period_month);
    end if;
  elsif new.status = 'open' and (tg_op = 'INSERT' or old.status is distinct from 'open') then
    perform tarazyar_reports.sync_open_payroll_expense(new.company_id, new.year, new.month);
  end if;
  return new;
end;
$$;
revoke all on function tarazyar_reports.refresh_payroll_expense() from public, anon, authenticated;
create trigger refresh_payroll_expense after insert or update of status on public.payroll_periods
for each row execute function tarazyar_reports.refresh_payroll_expense();
create trigger refresh_payroll_expense after insert or update of status on public.expense_fiscal_periods
for each row execute function tarazyar_reports.refresh_payroll_expense();

create function tarazyar_reports.prepare_payroll_expense_for_submission()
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
    perform tarazyar_reports.sync_open_payroll_expense(old.company_id, old.year, old.month);
  end if;
  return new;
end;
$$;
revoke all on function tarazyar_reports.prepare_payroll_expense_for_submission() from public, anon, authenticated;
create trigger prepare_payroll_expense_for_submission before update of status on public.expense_fiscal_periods
for each row execute function tarazyar_reports.prepare_payroll_expense_for_submission();

CREATE OR REPLACE FUNCTION tarazyar_reports.institution_period_detail(p_module text, p_period_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with selected as materialized (
    select p.* from tarazyar_reports.waiting_institution_periods p
    where p.company_id=tarazyar_reports.current_reviewer_company()
      and p.module=p_module and p.id=p_period_id
  ), lines as materialized (
    select coalesce(c.name,'سرفصل درآمد') as label,r.amount,r.id
    from selected p join public.income_recognitions r
      on p.module='income' and r.fiscal_period_id=p.id and r.company_id=p.company_id
    left join public.income_categories c on c.id=r.category_id and c.company_id=p.company_id
    union all
    select coalesce(c.name,'سرفصل هزینه'),r.amount,r.id
    from selected p join public.expense_recognitions r
      on p.module='expense' and r.fiscal_period_id=p.id and r.company_id=p.company_id
    left join public.expense_categories c on c.id=r.category_id and c.company_id=p.company_id
    union all
    select r.title,r.amount,r.id
    from selected p join public.income_receivables r
      on p.module='receivables' and r.fiscal_period_id=p.id and r.company_id=p.company_id
    where r.status is distinct from 'cancelled'
    union all
    select r.title,r.amount,r.id
    from selected p join public.payables r
      on p.module='payables' and r.fiscal_period_id=p.id and r.company_id=p.company_id
    where r.status is distinct from 'cancelled'
    union all
    select coalesce(c.name, 'مرکز هزینه'), tarazyar_reports.payroll_unit_total(u), u.id
    from selected p join public.payroll_cost_center_records u
      on p.module='payroll' and u.payroll_period_id=p.id and u.company_id=p.company_id
    left join public.cost_centers c on c.id=u.cost_center_id and c.company_id=u.company_id
    union all
    select coalesce(e.personnel_code,'رکورد حقوق'),r.net_salary,r.id
    from selected p join public.payroll_records r
      on p.module='payroll' and r.payroll_period_id=p.id and r.company_id=p.company_id
    left join public.employees e on e.id=r.employee_id and e.company_id=p.company_id
    where not exists (select 1 from public.payroll_cost_center_records u
      where u.payroll_period_id=p.id and u.company_id=p.company_id)
    union all
    select coalesce(a.bank_name,'حساب بانکی'),r.closing_balance,r.id
    from selected p join public.bank_account_periods r
      on p.module='banking' and r.period_id=p.id and r.company_id=p.company_id
    left join public.bank_accounts a on a.id=r.bank_account_id and a.company_id=p.company_id
    union all
    select 'صندوق',r.closing_balance,r.id
    from selected p join public.cash_box_periods r
      on p.module='banking' and r.period_id=p.id and r.company_id=p.company_id
    union all
    select 'تنخواه',r.closing_balance,r.id
    from selected p join public.petty_cash_periods r
      on p.module='banking' and r.period_id=p.id and r.company_id=p.company_id
  )
  select jsonb_build_object(
    'count',(select count(*) from lines),
    'total',(select coalesce(sum(amount),0) from lines),
    'rows',coalesce((
      select jsonb_agg(jsonb_build_object('label',line.label,'amount',line.amount) order by line.label,line.id)
      from (select label,amount,id from lines order by label,id limit 200) line
    ),'[]'::jsonb)
  ) from selected;
$function$;

-- برای دوره‌های باز قدیمی مبلغ تأییدشده همین ماه را وارد می‌کنیم.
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
