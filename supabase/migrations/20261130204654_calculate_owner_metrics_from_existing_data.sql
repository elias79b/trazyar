-- شاخص‌های مالک از جدول‌های موجود و بدون ذخیرهٔ نسخهٔ تکراری خوانده می‌شوند.
create or replace function public.owner_dashboard_summary()
returns json language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_owner() then
    raise exception 'این گزارش ویژهٔ مالک سامانه است' using errcode = '42501';
  end if;
  return json_build_object(
    'total_users', (select count(*) from public.users),
    'active_users', (select count(*) from public.users where is_active),
    'total_companies', (select count(*) from public.companies),
    'active_companies', (select count(*) from public.companies where is_active),
    'active_subscriptions', (select count(*) from public.subscriptions where status = 'active'),
    'paid_subscription_total', (select coalesce(sum(amount),0) from public.subscriptions where payment_status = 'paid'),
    'today_activities', (select count(*) from public.activity_logs
      where created_at >= date_trunc('day',now(),'Asia/Tehran'))
  );
end;
$$;
revoke execute on function public.owner_dashboard_summary() from public, anon;
grant execute on function public.owner_dashboard_summary() to authenticated;
