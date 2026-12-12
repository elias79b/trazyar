-- مبلغ هزینه، ناخالص پرداختی و حق بیمهٔ ثبت‌شدهٔ بر عهدهٔ کارفرماست.
-- در ثبت واحدی، سهم کارفرما و بیکاری در دو ستون نگهداری می‌شوند.
create function tarazyar_reports.payroll_period_expense(p_company uuid, p_period uuid)
returns numeric language sql stable set search_path = '' as $$
  select tarazyar_reports.payroll_period_gross(p_company, p_period)
    + coalesce(
        case when count(*) > 0 then
          sum(coalesce(u.employer_insurance, 0) + coalesce(u.unemployment_insurance, 0))
        else (
          select sum(r.employer_insurance)
          from public.payroll_records r
          where r.company_id=p_company and r.payroll_period_id=p_period
        ) end, 0
      )
  from public.payroll_cost_center_records u
  where u.company_id=p_company and u.payroll_period_id=p_period;
$$;
revoke all on function tarazyar_reports.payroll_period_expense(uuid, uuid)
  from public, anon, authenticated;

create or replace function tarazyar_reports.sync_open_payroll_expense(
  p_company_id uuid, p_year int, p_month int
)
returns void language plpgsql security definer set search_path = '' as $$
declare
  expense_period uuid;
  category uuid;
  payroll_amount numeric;
begin
  select e.id into expense_period
  from public.expense_fiscal_periods e
  where e.company_id=p_company_id and e.year=p_year and e.month=p_month and e.status='open'
  for update;
  if expense_period is null then return; end if;

  -- هزینهٔ حقوق دستی قدیمی از همان دوره دوباره شناسایی نمی‌شود.
  if exists (
    select 1 from public.expense_recognitions r
    join public.expense_categories c on c.id=r.category_id
    where r.fiscal_period_id=expense_period and c.code is distinct from 'OP-PAYROLL'
      and r.amount > 0 and tarazyar_reports.is_payroll_expense_category(c.code, c.name)
  ) then
    return;
  end if;

  select sum(tarazyar_reports.payroll_period_expense(p.company_id, p.id))
  into payroll_amount
  from public.payroll_periods p
  where p.company_id=p_company_id and p.period_year=p_year and p.period_month=p_month
    and p.status in ('consultant_approved', 'paid');
  if payroll_amount is null then return; end if;

  insert into public.expense_categories (company_id, code, name, expense_type, is_active, is_system)
  values (p_company_id, 'OP-PAYROLL', 'حقوق و دستمزد', 'operational', true, true)
  on conflict (company_id, code) do update set is_active=true, is_system=true
  returning id into category;

  insert into public.expense_recognitions (company_id, fiscal_period_id, category_id, amount, description)
  values (
    p_company_id, expense_period, category, payroll_amount,
    'ناخالص حقوق + بیمهٔ سهم کارفرما و بیمهٔ بیکاری از دورهٔ تأییدشدهٔ همین ماه'
  )
  on conflict (fiscal_period_id, category_id) do update
  set amount=excluded.amount, description=excluded.description, updated_at=now()
  where public.expense_recognitions.amount is distinct from excluded.amount
     or public.expense_recognitions.description is distinct from excluded.description;
end;
$$;

-- مبلغ ثبت‌های سیستمی دوره‌های باز با فرمول جدید همگام می‌شود.
do $$
declare
  period record;
begin
  for period in
    select e.company_id, e.year, e.month from public.expense_fiscal_periods e
    where e.status='open' and exists (
      select 1 from public.payroll_periods p
      where p.company_id=e.company_id and p.period_year=e.year and p.period_month=e.month
        and p.status in ('consultant_approved', 'paid')
    )
    order by e.company_id, e.year, e.month
  loop
    perform tarazyar_reports.sync_open_payroll_expense(period.company_id, period.year, period.month);
  end loop;
end;
$$;
