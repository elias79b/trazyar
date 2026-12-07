-- ناخالص حقوق، پایه و مزایای پرداختی پیش از کسورات است.
-- ذخایر، ایاب‌وذهاب مأموریت و بیمهٔ سهم کارفرما به ناخالص اضافه نمی‌شوند.
create function tarazyar_reports.payroll_period_gross(p_company uuid, p_period uuid)
returns numeric language sql stable set search_path = '' as $$
  select case when count(*) > 0 then sum(
    coalesce(u.base_salary, 0) + coalesce(u.seniority_salary, 0)
    + coalesce(u.meal_allowance, 0) + coalesce(u.housing_allowance, 0)
    + coalesce(u.marital_allowance, 0) + coalesce(u.overtime_amount, 0)
    + coalesce(u.mission_allowance, 0) + coalesce(u.performance_bonus, 0)
    + coalesce(u.production_increase_bonus, 0)
  ) else (
    select sum(r.gross_salary) from public.payroll_records r
    where r.company_id=p_company and r.payroll_period_id=p_period
  ) end
  from public.payroll_cost_center_records u
  where u.company_id=p_company and u.payroll_period_id=p_period;
$$;
revoke all on function tarazyar_reports.payroll_period_gross(uuid, uuid) from public, anon, authenticated;

-- سابقهٔ پرداخت حفظ می‌شود. از این نسخه تأیید نهایی پایان گردش کار است.
create function tarazyar_reports.reject_new_payroll_paid_status()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.status = 'paid' and (tg_op='INSERT' or old.status is distinct from new.status) then
    raise exception 'گردش کار حقوق با تأیید نهایی مشاور کامل می‌شود.';
  end if;
  return new;
end;
$$;
revoke all on function tarazyar_reports.reject_new_payroll_paid_status() from public, anon, authenticated;
create trigger reject_new_payroll_paid_status before insert or update of status on public.payroll_periods
for each row execute function tarazyar_reports.reject_new_payroll_paid_status();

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

  select sum(tarazyar_reports.payroll_period_gross(p.company_id, p.id)) into payroll_amount
  from public.payroll_periods p
  where p.company_id=p_company_id and p.period_year=p_year and p.period_month=p_month
    and p.status in ('consultant_approved','paid');

  if payroll_amount is null then return; end if;

  insert into public.expense_categories (company_id, code, name, expense_type, is_active, is_system)
  values (p_company_id, 'OP-PAYROLL', 'حقوق و دستمزد', 'operational', true, true)
  on conflict (company_id, code) do update set is_active = true, is_system = true
  returning id into category;

  insert into public.expense_recognitions (company_id, fiscal_period_id, category_id, amount, description)
  values (p_company_id, expense_period, category, payroll_amount, 'ناخالص پرداختی حقوق و دستمزد از دورهٔ تأییدشدهٔ همین ماه')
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
    perform tarazyar_reports.sync_open_payroll_expense(old.company_id, old.year, old.month);
  end if;
  return new;
end;
$$;

-- دوره‌های باز با همان قاعدهٔ ثبت سیستمی به‌روز می‌شوند.
do $$
declare
  period record;
begin
  for period in
    select distinct e.company_id, e.year, e.month from public.expense_fiscal_periods e
    where e.status='open' and exists (
      select 1 from public.payroll_periods p
      where p.company_id=e.company_id and p.period_year=e.year and p.period_month=e.month
        and p.status in ('consultant_approved','paid')
    )
    order by e.company_id, e.year, e.month
  loop
    perform tarazyar_reports.sync_open_payroll_expense(period.company_id, period.year, period.month);
  end loop;
end;
$$;
