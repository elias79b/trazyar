-- یک رابطهٔ معتبر برای هر اتصال نگه داشته می‌شود تا گزارش‌های PostgREST ابهام نداشته باشند.
alter table public.payroll_cost_center_records
  drop constraint payroll_cost_center_records_cost_center_fkey,
  drop constraint payroll_cost_center_records_period_fkey;
alter table public.payroll_cost_center_records
  rename constraint payroll_center_same_cost_center_company to payroll_cost_center_records_cost_center_fkey;
alter table public.payroll_cost_center_records
  rename constraint payroll_center_same_period_company to payroll_cost_center_records_period_fkey;

alter policy payroll_centers_read on public.payroll_cost_center_records
using (public.user_can_access_company(company_id) and exists (
  select 1 from public.users u where u.id = (select auth.uid())
    and u.role in ('owner','consultant','accountant','company_admin')
));
