-- مشاور تخصیص‌یافته، جزئیات همان دوره را بعد از ارسال مدیرعامل برای تصمیم‌گیری می‌خواند.
create policy expense_recognitions_consultant_review
on public.expense_recognitions for select to authenticated
using (
  public.user_can_access_company(company_id)
  and exists (
    select 1 from public.users u
    where u.id = (select auth.uid()) and u.is_active and u.role = 'consultant'
  )
  and exists (
    select 1 from public.expense_fiscal_periods p
    where p.id = expense_recognitions.fiscal_period_id
      and p.company_id = expense_recognitions.company_id
      and p.status in ('submitted_to_consultant', 'approved', 'closed')
  )
);
