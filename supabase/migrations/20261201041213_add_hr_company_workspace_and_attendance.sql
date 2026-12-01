-- عضویت منابع انسانی فقط برای فرم‌های پرسنل، قرارداد، تردد و پیش‌نویس حقوق معتبر است.
create table tarazyar_reports.hr_company (
  user_id uuid primary key references public.users(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade
);
revoke all on table tarazyar_reports.hr_company from public, anon, authenticated;
grant select,insert on tarazyar_reports.hr_company to service_role;
create index hr_company_scope_idx on tarazyar_reports.hr_company(company_id);

create function tarazyar_reports.current_hr_company()
returns jsonb language sql stable security definer set search_path = '' as $hr$
  select jsonb_build_object('id',c.id,'name',c.name)
  from tarazyar_reports.hr_company m
  join public.users u on u.id=m.user_id and u.is_active and u.role='hr'
  join public.companies c on c.id=m.company_id and c.is_active
  where m.user_id=(select auth.uid());
$hr$;
revoke all on function tarazyar_reports.current_hr_company() from public, anon, service_role;
grant execute on function tarazyar_reports.current_hr_company() to authenticated;

create function public.get_my_hr_company()
returns jsonb language sql stable security invoker set search_path = '' as $hr$
  select tarazyar_reports.current_hr_company();
$hr$;
revoke all on function public.get_my_hr_company() from public, anon, service_role;
grant execute on function public.get_my_hr_company() to authenticated;

do $policies$
declare
  t record;
  scope text := 'company_id = ((select tarazyar_reports.current_hr_company())->>''id'')::uuid';
  hr_check text := 'exists (select 1 from public.users u where u.id = auth.uid() and u.role = ''hr'')';
begin
  for t in select c.relname from pg_class c
    where c.relnamespace = 'public'::regnamespace and c.relkind in ('r','p')
      and c.relrowsecurity and c.relname not in ('users','workspace_preferences')
  loop
    if t.relname in ('employees','employment_contracts','cost_centers','payroll_periods','payroll_records') then
      execute format('create policy isolate_hr_company on public.%I as restrictive for all to authenticated
        using (not (select %s) or (%s)) with check (not (select %s) or (%s))',
        t.relname,hr_check,scope,hr_check,scope);
      execute format('create policy hr_select_assigned on public.%I for select to authenticated using (%s)',
        t.relname,scope);
    else
      execute format('create policy exclude_hr_operational_access on public.%I as restrictive for all to authenticated
        using (not (select %s)) with check (not (select %s))',t.relname,hr_check,hr_check);
    end if;
  end loop;

  execute format('create policy hr_add_employee on public.employees for insert to authenticated
    with check (%s and created_by = (select auth.uid()))',scope);
  execute format('create policy hr_edit_employee on public.employees for update to authenticated using (%s) with check (%s)',
    scope,scope);

  execute format('create policy hr_add_contract on public.employment_contracts for insert to authenticated
    with check (%s and created_by = (select auth.uid())
      and exists (select 1 from public.employees e where e.id = employment_contracts.employee_id and e.company_id = employment_contracts.company_id)
      and exists (select 1 from public.cost_centers c where c.id = employment_contracts.cost_center_id and c.company_id = employment_contracts.company_id))',scope);
  execute format('create policy hr_edit_contract on public.employment_contracts for update to authenticated using (%s)
    with check (%s
      and exists (select 1 from public.employees e where e.id = employment_contracts.employee_id and e.company_id = employment_contracts.company_id)
      and exists (select 1 from public.cost_centers c where c.id = employment_contracts.cost_center_id and c.company_id = employment_contracts.company_id))',
    scope,scope);

  execute format('create policy hr_insert_draft_period on public.payroll_periods for insert to authenticated
    with check (%s and status = ''draft'' and cost_center_id is null and created_by = (select auth.uid()))',scope);
  execute format('create policy hr_update_draft_period on public.payroll_periods for update to authenticated
    using (%s and status = ''draft'') with check (%s and status in (''draft'',''pending_ceo''))',scope,scope);
  execute format('create policy hr_delete_draft_period on public.payroll_periods for delete to authenticated
    using (%s and status = ''draft'')',scope);

  scope := scope || ' and exists (
    select 1 from public.payroll_periods p
    where p.company_id = payroll_records.company_id and p.id = payroll_records.payroll_period_id
      and p.status = ''draft''
  ) and exists (
    select 1 from public.employees e where e.id = payroll_records.employee_id
      and e.company_id = payroll_records.company_id
  ) and (contract_id is null or exists (
    select 1 from public.employment_contracts c where c.id = payroll_records.contract_id
      and c.company_id = payroll_records.company_id and c.employee_id = payroll_records.employee_id
  ))';
  execute format('create policy hr_insert_draft_payroll on public.payroll_records for insert to authenticated
    with check (%s and created_by = (select auth.uid()))',scope);
  execute format('create policy hr_update_draft_payroll on public.payroll_records for update to authenticated
    using (%s) with check (%s)',scope,scope);
  execute format('create policy hr_delete_draft_payroll on public.payroll_records for delete to authenticated using (%s)',scope);
end;
$policies$;

-- تاریخ و شناسه‌ها پس از ایجاد دوره حقوق تثبیت می‌شوند.
create function tarazyar_private.lock_hr_payroll_identity()
returns trigger language plpgsql security invoker set search_path = '' as $hr$
begin
  if (select exists (select 1 from public.users u where u.id=auth.uid() and u.role='hr')) and (
    new.period_year is distinct from old.period_year or
    new.period_month is distinct from old.period_month or
    new.cost_center_id is distinct from old.cost_center_id or
    new.created_by is distinct from old.created_by
  ) then
    raise exception using errcode='42501',message='Payroll period identity is locked';
  end if;
  return new;
end;
$hr$;
revoke all on function tarazyar_private.lock_hr_payroll_identity() from public, anon, authenticated, service_role;
create trigger lock_hr_payroll_identity before update on public.payroll_periods
for each row execute function tarazyar_private.lock_hr_payroll_identity();

create policy hr_no_operational_files on storage.objects as restrictive
  for all to authenticated
  using ((select not exists (select 1 from public.users u where u.id = auth.uid() and u.role = 'hr')))
  with check ((select not exists (select 1 from public.users u where u.id = auth.uid() and u.role = 'hr')));

alter table public.employees add constraint employees_company_id_key unique (company_id,id);

-- اطلاعات تردد به‌صورت فشرده و بدون فایل جانبی ذخیره می‌شود.
create table public.employee_attendance (
  company_id uuid not null,
  employee_id uuid not null,
  work_date date not null,
  start_minute smallint not null check (start_minute between 0 and 1439),
  end_minute smallint check (end_minute between 0 and 1439),
  ends_next_day boolean not null default false,
  note text check (char_length(note)<=250),
  recorded_by uuid not null references public.users(id),
  updated_at timestamptz not null default now(),
  primary key (employee_id,work_date),
  foreign key (company_id,employee_id) references public.employees(company_id,id),
  constraint employee_attendance_valid_shift check (
    case when end_minute is null then not ends_next_day
      when ends_next_day then end_minute < start_minute
      else end_minute > start_minute end
  )
);
create index employee_attendance_company_day_idx on public.employee_attendance(company_id,work_date);
alter table public.employee_attendance enable row level security;
revoke all on table public.employee_attendance from public, anon, authenticated;
grant select,insert,update on table public.employee_attendance to authenticated;
create policy hr_read_attendance on public.employee_attendance for select to authenticated
  using (company_id = ((select tarazyar_reports.current_hr_company())->>'id')::uuid);
create policy hr_add_attendance on public.employee_attendance for insert to authenticated
  with check (company_id = ((select tarazyar_reports.current_hr_company())->>'id')::uuid and recorded_by = (select auth.uid()));
create policy hr_edit_attendance on public.employee_attendance for update to authenticated
  using (company_id = ((select tarazyar_reports.current_hr_company())->>'id')::uuid)
  with check (company_id = ((select tarazyar_reports.current_hr_company())->>'id')::uuid and recorded_by = (select auth.uid()));


create or replace function tarazyar_private.sync_invitation_state()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    new.invitation_pending_at := null;
    if not new.is_active and new.role in ('consultant','accountant','company_admin','observer','hr') then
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
  if not found or p_role is null or p_role not in ('consultant','accountant','company_admin','observer','hr')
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
  elsif p_role = 'hr' then
    if not exists (
      select 1 from tarazyar_reports.hr_company m join public.companies c
        on c.id=m.company_id and c.is_active where m.user_id=account.id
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
  if p_role is null or p_role not in ('consultant','accountant','company_admin','observer','hr')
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
  elsif p_role = 'hr' then
    insert into tarazyar_reports.hr_company(user_id,company_id)
      values (p_user_id,p_company_ids[1]);
  else
    insert into public.company_users (user_id,company_id,role,is_active)
      values (p_user_id,p_company_ids[1],p_role,false);
  end if;
end;
$$;
