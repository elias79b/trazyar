-- حساب غیرفعال با نشست قدیمی هم نباید به داده‌های مالی دسترسی داشته باشد.
do $$
declare t record;
begin
  for t in select c.relname from pg_class c
    where c.relnamespace='public'::regnamespace and c.relkind in ('r','p')
      and c.relrowsecurity and c.relname not in ('users', 'workspace_preferences')
  loop
    execute format($policy$
      create policy only_active_workspace_account on public.%I as restrictive for all to authenticated
      using ((select exists (select 1 from public.users u where u.id = auth.uid() and u.is_active)))
      with check ((select exists (select 1 from public.users u where u.id = auth.uid() and u.is_active)))
    $policy$,t.relname);
  end loop;
end;
$$;

-- عملیات مدیریت عضویت در پنل مالک به مجوز خواندن و ویرایش همان جدول نیاز دارد.
create policy owner_read_company_members on public.company_users for select to authenticated
using ((select public.is_owner()));
create policy owner_update_company_members on public.company_users for update to authenticated
using ((select public.is_owner())) with check ((select public.is_owner()));
create policy owner_read_plan_catalog on public.plans for select to authenticated
using ((select public.is_owner()));
