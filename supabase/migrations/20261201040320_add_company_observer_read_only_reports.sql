-- عضویت ناظر از عضویت عملیاتی جداست تا مجوزهای ثبت مالی به آن ارث نرسد.
alter table public.users drop constraint user_role_check;
alter table public.users add constraint user_role_check check (
  role in ('owner','consultant','company_admin','accountant','cashier','warehouse','hr','observer')
);

create schema tarazyar_reports;
revoke all on schema tarazyar_reports from public, anon, authenticated;
grant usage on schema tarazyar_reports to authenticated, service_role;
create table tarazyar_reports.observer_company (
  user_id uuid primary key references public.users(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade
);
revoke all on table tarazyar_reports.observer_company from public, anon, authenticated;
grant select,insert on tarazyar_reports.observer_company to service_role;
create index observer_company_scope_idx on tarazyar_reports.observer_company(company_id);

-- یک لایه محدودکننده مستقل از سیاست‌های فعلی، دسترسی مستقیم ناظر را می‌بندد.
do $restrict$
declare t record;
begin
  for t in select c.relname from pg_class c
    where c.relnamespace = 'public'::regnamespace and c.relkind in ('r','p')
      and c.relrowsecurity and c.relname not in ('users','workspace_preferences')
  loop
    execute format($policy$
      create policy exclude_observer_direct_access on public.%I as restrictive for all to authenticated
      using ((select not exists (select 1 from public.users u where u.id = auth.uid() and u.role = 'observer')))
      with check ((select not exists (select 1 from public.users u where u.id = auth.uid() and u.role = 'observer')))
    $policy$, t.relname);
  end loop;
end;
$restrict$;

create policy observer_no_operational_files on storage.objects as restrictive
  for all to authenticated
  using ((select not exists (select 1 from public.users u where u.id = auth.uid() and u.role = 'observer')))
  with check ((select not exists (select 1 from public.users u where u.id = auth.uid() and u.role = 'observer')));


create or replace function tarazyar_private.sync_invitation_state()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    new.invitation_pending_at := null;
    if not new.is_active and new.role in ('consultant','accountant','company_admin','observer') then
      select a.invited_at into new.invitation_pending_at from auth.users a
      where a.id = new.id and coalesce(a.encrypted_password,'') = '';
    end if;
    return new;
  end if;
  new.invitation_pending_at := old.invitation_pending_at;
  if not old.is_active and new.is_active
     and (select auth.jwt() ->> 'role') = 'service_role'
     and (old.invitation_pending_at is null or old.invitation_pending_at < now() - interval '7 days') then
    raise exception 'دعوت در انتظار نیست' using errcode = '42501';
  end if;
  if new.is_active or old.role is distinct from new.role then
    new.invitation_pending_at := null;
  end if;
  return new;
end;
$$;

create or replace function public.accept_my_workspace_invitation(p_role text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  account public.users%rowtype;
begin
  select * into account from public.users where id = auth.uid() for update;
  if not found or p_role is null or p_role not in ('consultant','accountant','company_admin','observer')
      or account.role is distinct from p_role then
    raise exception 'دعوت این حساب معتبر نیست' using errcode = '42501';
  end if;
  if account.is_active then return false; end if;
  if account.invitation_pending_at is null or account.invitation_pending_at < now() - interval '7 days'
     or not exists (select 1 from auth.users a where a.id = account.id
       and coalesce(a.encrypted_password,'') <> '') then
    raise exception 'دعوت در انتظار پذیرش نیست' using errcode = '42501';
  end if;

  if p_role = 'consultant' then
    if not exists (select 1 from public.consultant_company_assignments c
     join public.companies co on co.id=c.company_id and co.is_active
     where c.consultant_user_id=account.id and c.is_active) then
      raise exception 'شرکت معتبر برای این دعوت پیدا نشد' using errcode = '42501';
    end if;
  elsif p_role = 'observer' then
    if not exists (
      select 1 from tarazyar_reports.observer_company m join public.companies c
        on c.id = m.company_id and c.is_active where m.user_id = account.id
    ) then
      raise exception 'شرکت معتبر برای این دعوت پیدا نشد' using errcode = '42501';
    end if;
  else
    update public.company_users m set is_active = true, updated_at = now()
      where m.user_id = account.id and m.role = p_role
        and exists (select 1 from public.companies co where co.id=m.company_id and co.is_active);
    if not found then raise exception 'عضویت معتبر پیدا نشد' using errcode = '42501'; end if;
  end if;

  update public.users set is_active=true, updated_at=now() where id=account.id;
  return true;
end;
$$;

create or replace function public.store_workspace_invitation(
  p_actor_id uuid, p_user_id uuid, p_full_name text, p_email text,
  p_mobile text, p_role text, p_company_ids uuid[]
) returns void language plpgsql security invoker set search_path = '' as $$
begin
  if not exists (select 1 from public.users u where u.id=p_actor_id and u.is_active and u.role='owner') then
    raise exception 'دعوت فقط از پنل مالک امکان دارد' using errcode = '42501';
  end if;
  if p_role is null or p_role not in ('consultant','accountant','company_admin','observer')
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
  elsif p_role = 'observer' then
    insert into tarazyar_reports.observer_company(user_id,company_id)
      values (p_user_id,p_company_ids[1]);
  else
    insert into public.company_users (user_id,company_id,role,is_active)
      values (p_user_id,p_company_ids[1],p_role,false);
  end if;
end;
$$;

-- گزارش فقط مبالغ تجمیعی دوره‌های نهایی شرکت واگذارشده را برمی‌گرداند.
create function tarazyar_reports.current_observer_summary()
returns jsonb language sql stable security definer set search_path = '' as $report$
  with assigned as materialized (
    select c.id,c.name
    from tarazyar_reports.observer_company m
    join public.users u on u.id=m.user_id and u.is_active and u.role='observer'
    join public.companies c on c.id=m.company_id and c.is_active
    where m.user_id=(select auth.uid())
  ), figures as (
    select p.year,p.month,'income'::text as module,coalesce(sum(r.amount),0) as amount
      from assigned a join public.income_fiscal_periods p on p.company_id=a.id
      left join public.income_recognitions r on r.company_id=p.company_id and r.fiscal_period_id=p.id
      where p.status in ('approved','closed') group by p.year,p.month
    union all
    select p.year,p.month,'expense',coalesce(sum(r.amount),0)
      from assigned a join public.expense_fiscal_periods p on p.company_id=a.id
      left join public.expense_recognitions r on r.company_id=p.company_id and r.fiscal_period_id=p.id
      where p.status in ('approved','closed') group by p.year,p.month
    union all
    select p.period_year,p.period_month,'payroll',coalesce(sum(r.net_salary),0)
      from assigned a join public.payroll_periods p on p.company_id=a.id
      left join public.payroll_records r on r.company_id=p.company_id and r.payroll_period_id=p.id
      where p.status in ('consultant_approved','paid') group by p.period_year,p.period_month
    union all
    select p.year,p.month,'cash',coalesce(sum(summary.amount),0)
      from assigned a join public.cash_fiscal_periods p on p.company_id=a.id
      left join lateral (
        select sum(b.closing_balance) as amount from public.bank_account_periods b
          where b.period_id=p.id and b.company_id=p.company_id
        union all
        select sum(b.closing_balance) from public.cash_box_periods b
          where b.period_id=p.id and b.company_id=p.company_id
        union all
        select sum(b.closing_balance) from public.petty_cash_periods b
          where b.period_id=p.id and b.company_id=p.company_id
      ) summary on true
      where p.status='approved' group by p.year,p.month
  ), latest as (
    select *,row_number() over(partition by module order by year desc,month desc) as position
    from figures where month between 1 and 12
  )
  select jsonb_build_object(
    'company_name', a.name,
    'periods', coalesce((
      select jsonb_agg(jsonb_build_object('year',p.year,'month',p.month,'module',p.module,'amount',p.amount)
        order by p.year desc,p.month desc,p.module)
      from latest p where p.position<=12
    ),'[]'::jsonb)
  ) from assigned a;
$report$;
revoke all on function tarazyar_reports.current_observer_summary() from public, anon, service_role;
grant execute on function tarazyar_reports.current_observer_summary() to authenticated;

create function public.get_my_observer_summary()
returns jsonb language sql stable security invoker set search_path = '' as $report$
  select tarazyar_reports.current_observer_summary();
$report$;
revoke all on function public.get_my_observer_summary() from public, anon, service_role;
grant execute on function public.get_my_observer_summary() to authenticated;
