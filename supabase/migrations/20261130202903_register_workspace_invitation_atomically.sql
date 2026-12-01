-- ثبت پروفایل و عضویت در یک تراکنش انجام می‌شود. فقط تابع سرور به آن دسترسی دارد.
create or replace function public.store_workspace_invitation(
  p_actor_id uuid, p_user_id uuid, p_full_name text, p_email text,
  p_mobile text, p_role text, p_company_ids uuid[]
) returns void language plpgsql security invoker set search_path = '' as $$
begin
  if not exists (select 1 from public.users u where u.id=p_actor_id and u.is_active and u.role='owner') then
    raise exception 'دعوت فقط از پنل مالک امکان دارد' using errcode = '42501';
  end if;
  if p_role is null or p_role not in ('consultant','accountant','company_admin')
     or coalesce(cardinality(p_company_ids),0) not between 1 and 100
     or (p_role <> 'consultant' and cardinality(p_company_ids) <> 1)
     or length(trim(coalesce(p_full_name,''))) not between 1 and 100
     or length(coalesce(p_mobile,'')) > 30 then
    raise exception 'اطلاعات دعوت معتبر نیست' using errcode = '22023';
  end if;
  if (select count(*) from public.companies c where c.id = any(p_company_ids) and c.is_active)
     <> cardinality(p_company_ids) then
    raise exception 'شرکت فعال برای دعوت پیدا نشد' using errcode = '22023';
  end if;
  insert into public.users (id,full_name,email,mobile,role,is_active)
    values (p_user_id,trim(p_full_name),lower(trim(p_email)),nullif(trim(p_mobile),''),p_role,false);
  if p_role = 'consultant' then
    insert into public.consultant_company_assignments (consultant_user_id,company_id,is_active,start_date)
      select p_user_id, company_id, true, current_date from unnest(p_company_ids) as choices(company_id);
  else
    insert into public.company_users (user_id,company_id,role,is_active)
      values (p_user_id,p_company_ids[1],p_role,false);
  end if;
end;
$$;
revoke execute on function public.store_workspace_invitation(uuid,uuid,text,text,text,text,uuid[])
  from public, anon, authenticated;
grant execute on function public.store_workspace_invitation(uuid,uuid,text,text,text,text,uuid[])
  to service_role;
