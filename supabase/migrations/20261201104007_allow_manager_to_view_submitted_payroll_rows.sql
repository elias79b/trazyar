-- مدیرعامل برای تصمیم‌گیری به اسناد حقوق دورهٔ ارسالی شرکت خودش دسترسی خواندن دارد.
create policy company_admin_reads_submitted_payroll_rows on public.payroll_records
for select to authenticated using (
  exists (
    select 1 from public.company_users m
    join public.users u on u.id=m.user_id and u.is_active and u.role='company_admin'
    where m.user_id=(select auth.uid()) and m.company_id=payroll_records.company_id
      and m.is_active and m.role='company_admin'
  )
  and exists (
    select 1 from public.payroll_periods p
    where p.id=payroll_records.payroll_period_id and p.company_id=payroll_records.company_id
      and p.status in ('pending_ceo','ceo_approved','pending_consultant','consultant_approved','paid')
  )
);
