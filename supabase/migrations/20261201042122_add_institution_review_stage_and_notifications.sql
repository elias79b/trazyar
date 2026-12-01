-- نقش کارشناس مؤسسه به صف بررسی واگذارشده دسترسی دارد.
alter table public.users drop constraint user_role_check;
alter table public.users add constraint user_role_check check (
  role in ('owner','consultant','company_admin','accountant','cashier','warehouse','hr','observer','institution_reviewer')
);

create table tarazyar_reports.reviewer_company (
  user_id uuid primary key references public.users(id) on delete cascade,
  company_id uuid not null references public.companies(id) on delete cascade
);
create index reviewer_company_scope_idx on tarazyar_reports.reviewer_company(company_id);
revoke all on table tarazyar_reports.reviewer_company from public, anon, authenticated;
grant select,insert on tarazyar_reports.reviewer_company to service_role;

create table tarazyar_reports.institution_signoff (
  module text not null,
  period_id uuid not null,
  company_id uuid not null references public.companies(id) on delete cascade,
  reviewer_id uuid references public.users(id) on delete set null,
  reviewed_at timestamptz not null default now(),
  primary key (module,period_id)
);
revoke all on table tarazyar_reports.institution_signoff from public, anon, authenticated;

do $policies$
declare t record;
begin
  for t in select c.relname from pg_class c where c.relnamespace='public'::regnamespace
    and c.relkind in ('r','p') and c.relrowsecurity and c.relname not in ('users','workspace_preferences')
  loop
    execute format($policy$
      create policy reviewer_no_direct_operational_access on public.%I as restrictive for all to authenticated
      using ((select not exists (select 1 from public.users u where u.id=auth.uid() and u.role='institution_reviewer')))
      with check ((select not exists (select 1 from public.users u where u.id=auth.uid() and u.role='institution_reviewer')))
    $policy$,t.relname);
  end loop;
end;
$policies$;
create policy reviewer_no_operational_files on storage.objects as restrictive for all to authenticated
using ((select not exists (select 1 from public.users u where u.id=auth.uid() and u.role='institution_reviewer')))
with check ((select not exists (select 1 from public.users u where u.id=auth.uid() and u.role='institution_reviewer')));

create view tarazyar_reports.waiting_institution_periods as
  select 'banking'::text as module, p.id, p.company_id, p.year, p.month
  from public.cash_fiscal_periods p where p.status='submitted_to_consultant'
  union all
  select 'income'::text as module, p.id, p.company_id, p.year, p.month
  from public.income_fiscal_periods p where p.status='submitted_to_consultant'
  union all
  select 'expense'::text as module, p.id, p.company_id, p.year, p.month
  from public.expense_fiscal_periods p where p.status='submitted_to_consultant'
  union all
  select 'receivables'::text as module, p.id, p.company_id, p.year, p.month
  from public.income_receivable_fiscal_periods p where p.status='submitted_to_consultant'
  union all
  select 'payables'::text as module, p.id, p.company_id, p.year, p.month
  from public.payable_fiscal_periods p where p.status='submitted_to_consultant'
  union all
  select 'payroll'::text as module, p.id, p.company_id, p.period_year as year, p.period_month as month
  from public.payroll_periods p where p.status='pending_consultant';
revoke all on tarazyar_reports.waiting_institution_periods from public, anon, authenticated;

create function tarazyar_reports.current_reviewer_company()
returns uuid language sql stable security definer set search_path = '' as $review$
  select m.company_id from tarazyar_reports.reviewer_company m
  join public.users u on u.id=m.user_id and u.is_active and u.role='institution_reviewer'
  join public.companies c on c.id=m.company_id and c.is_active
  where m.user_id=(select auth.uid());
$review$;
revoke all on function tarazyar_reports.current_reviewer_company() from public, anon, authenticated, service_role;

-- با ارسال دوباره، تأیید قبلی از چرخهٔ جاری کنار می‌رود. تصمیم‌های قبلی در تاریخچهٔ موجود باقی می‌مانند.
create function tarazyar_reports.validate_institution_gate()
returns trigger language plpgsql security definer set search_path = '' as $review$
declare
  gate_module text := tg_argv[0];
  old_state text;
  is_payroll boolean := gate_module='payroll';
  pending_state text := case when is_payroll then 'pending_consultant' else 'submitted_to_consultant' end;
  final_states text[] := case when is_payroll then array['consultant_approved','paid'] else array['approved','closed'] end;
begin
  if tg_op='UPDATE' then
    old_state := old.status;
    if new.status is not distinct from old_state then return new; end if;
  end if;
  if new.status=pending_state then
    delete from tarazyar_reports.institution_signoff s
      where s.module=gate_module and s.period_id=new.id;
  end if;
  if new.status=any(final_states)
    and (old_state is null or not old_state=any(final_states))
    and exists (
      select 1 from tarazyar_reports.reviewer_company m
      join public.users u on u.id=m.user_id and u.is_active and u.role='institution_reviewer'
      where m.company_id=new.company_id
    ) and (old_state is distinct from pending_state or not exists (
      select 1 from tarazyar_reports.institution_signoff s
      where s.module=gate_module and s.period_id=new.id and s.company_id=new.company_id
    )) then
      raise exception using errcode='42501',message='پیش از تأیید نهایی، بررسی کارشناس مؤسسه لازم است.';
  end if;
  return new;
end;
$review$;
revoke all on function tarazyar_reports.validate_institution_gate() from public, anon, authenticated, service_role;
create trigger require_institution_review before update of status or insert on public.cash_fiscal_periods
for each row execute function tarazyar_reports.validate_institution_gate('banking');
create trigger require_institution_review before update of status or insert on public.income_fiscal_periods
for each row execute function tarazyar_reports.validate_institution_gate('income');
create trigger require_institution_review before update of status or insert on public.expense_fiscal_periods
for each row execute function tarazyar_reports.validate_institution_gate('expense');
create trigger require_institution_review before update of status or insert on public.income_receivable_fiscal_periods
for each row execute function tarazyar_reports.validate_institution_gate('receivables');
create trigger require_institution_review before update of status or insert on public.payable_fiscal_periods
for each row execute function tarazyar_reports.validate_institution_gate('payables');
create trigger require_institution_review before update of status or insert on public.payroll_periods
for each row execute function tarazyar_reports.validate_institution_gate('payroll');

create function tarazyar_reports.current_institution_queue()
returns jsonb language sql stable security definer set search_path = '' as $review$
  select jsonb_build_object('company_name',c.name,'periods',coalesce((
    select jsonb_agg(q.item order by q.year desc,q.month desc,q.module) from (
      select p.year,p.month,p.module,jsonb_build_object(
        'module',p.module,'id',p.id,'year',p.year,'month',p.month,'reviewed',s.period_id is not null
      ) as item
      from tarazyar_reports.waiting_institution_periods p
      left join tarazyar_reports.institution_signoff s
        on s.module=p.module and s.period_id=p.id and s.company_id=p.company_id
      where p.company_id=c.id order by p.year desc,p.month desc,p.module,p.id limit 150
    ) q
  ),'[]'::jsonb)) from public.companies c where c.id=tarazyar_reports.current_reviewer_company();
$review$;
revoke all on function tarazyar_reports.current_institution_queue() from public, anon, service_role;
grant execute on function tarazyar_reports.current_institution_queue() to authenticated;



create function tarazyar_reports.institution_period_detail(p_module text,p_period_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $review$
  with selected as materialized (
    select p.* from tarazyar_reports.waiting_institution_periods p
    where p.company_id=tarazyar_reports.current_reviewer_company()
      and p.module=p_module and p.id=p_period_id
  ), lines as materialized (
    select coalesce(c.name,'سرفصل درآمد') as label,r.amount,r.id
    from selected p join public.income_recognitions r
      on p.module='income' and r.fiscal_period_id=p.id and r.company_id=p.company_id
    left join public.income_categories c on c.id=r.category_id and c.company_id=p.company_id
    union all
    select coalesce(c.name,'سرفصل هزینه'),r.amount,r.id
    from selected p join public.expense_recognitions r
      on p.module='expense' and r.fiscal_period_id=p.id and r.company_id=p.company_id
    left join public.expense_categories c on c.id=r.category_id and c.company_id=p.company_id
    union all
    select r.title,r.amount,r.id
    from selected p join public.income_receivables r
      on p.module='receivables' and r.fiscal_period_id=p.id and r.company_id=p.company_id
    where r.status is distinct from 'cancelled'
    union all
    select r.title,r.amount,r.id
    from selected p join public.payables r
      on p.module='payables' and r.fiscal_period_id=p.id and r.company_id=p.company_id
    where r.status is distinct from 'cancelled'
    union all
    select coalesce(e.personnel_code,'رکورد حقوق'),r.net_salary,r.id
    from selected p join public.payroll_records r
      on p.module='payroll' and r.payroll_period_id=p.id and r.company_id=p.company_id
    left join public.employees e on e.id=r.employee_id and e.company_id=p.company_id
    union all
    select coalesce(a.bank_name,'حساب بانکی'),r.closing_balance,r.id
    from selected p join public.bank_account_periods r
      on p.module='banking' and r.period_id=p.id and r.company_id=p.company_id
    left join public.bank_accounts a on a.id=r.bank_account_id and a.company_id=p.company_id
    union all
    select 'صندوق',r.closing_balance,r.id
    from selected p join public.cash_box_periods r
      on p.module='banking' and r.period_id=p.id and r.company_id=p.company_id
    union all
    select 'تنخواه',r.closing_balance,r.id
    from selected p join public.petty_cash_periods r
      on p.module='banking' and r.period_id=p.id and r.company_id=p.company_id
  )
  select jsonb_build_object(
    'count',(select count(*) from lines),
    'total',(select coalesce(sum(amount),0) from lines),
    'rows',coalesce((
      select jsonb_agg(jsonb_build_object('label',line.label,'amount',line.amount) order by line.label,line.id)
      from (select label,amount,id from lines order by label,id limit 200) line
    ),'[]'::jsonb)
  ) from selected;
$review$;
revoke all on function tarazyar_reports.institution_period_detail(text,uuid) from public, anon, service_role;
grant execute on function tarazyar_reports.institution_period_detail(text,uuid) to authenticated;

create function tarazyar_reports.record_institution_decision(
  p_module text,p_period_id uuid,p_decision text,p_note text
) returns void language plpgsql security definer set search_path = '' as $review$
declare
  company uuid := tarazyar_reports.current_reviewer_company();
  actor uuid := auth.uid();
  status text;
  period_table text;
  workflow_table text;
  pending_status text := case when p_module='payroll' then 'pending_consultant' else 'submitted_to_consultant' end;
  next_status text;
  note text := nullif(btrim(p_note),'');
begin
  if company is null or actor is null then
    raise exception using errcode='42501',message='کارشناس فعال شرکت لازم است.';
  end if;
  if p_decision is null or p_decision not in ('approve','return')
    or char_length(coalesce(note,''))>500 or (p_decision='return' and note is null) then
    raise exception using errcode='22023',message='نتیجه یا یادداشت بررسی معتبر نیست.';
  end if;
  case p_module
    when 'banking' then period_table := 'cash_fiscal_periods'; workflow_table := 'cash_fiscal_period_workflow';
    when 'income' then period_table := 'income_fiscal_periods'; workflow_table := 'income_fiscal_period_workflow';
    when 'expense' then period_table := 'expense_fiscal_periods'; workflow_table := 'expense_fiscal_period_workflow';
    when 'receivables' then period_table := 'income_receivable_fiscal_periods'; workflow_table := 'income_receivable_period_workflow';
    when 'payables' then period_table := 'payable_fiscal_periods'; workflow_table := 'payable_fiscal_period_workflow';
    when 'payroll' then period_table := 'payroll_periods'; workflow_table := 'payroll_period_workflow';
    else raise exception using errcode='22023',message='ماژول معتبر نیست.';
  end case;
  execute format('select p.status from public.%I p where p.id=$1 and p.company_id=$2 for update',period_table)
    into status using p_period_id,company;
  if status is distinct from pending_status or exists (
    select 1 from tarazyar_reports.institution_signoff s
    where s.module=p_module and s.period_id=p_period_id and s.company_id=company
  ) then
    raise exception using errcode='42501',message='این دوره دیگر آمادهٔ بررسی نیست.';
  end if;

  if p_decision='approve' then
    insert into tarazyar_reports.institution_signoff(module,period_id,company_id,reviewer_id)
      values (p_module,p_period_id,company,actor);
    next_status := pending_status;
    note := concat('تأیید اولیه کارشناس مؤسسه',case when note is null then '' else ' — ' || note end);
  else
    next_status := case when p_module='payroll' then 'draft' else 'open' end;
    execute format('update public.%I p set status=$1,updated_at=now() where p.id=$2 and p.company_id=$3',period_table)
      using next_status,p_period_id,company;
    note := 'درخواست اصلاح کارشناس مؤسسه — ' || note;
  end if;

  execute format('insert into public.%I(period_id,company_id,from_status,to_status,acted_by,note)
    values ($1,$2,$3,$4,$5,$6)',workflow_table)
    using p_period_id,company,pending_status,next_status,actor,note;
end;
$review$;
revoke all on function tarazyar_reports.record_institution_decision(text,uuid,text,text) from public, anon, service_role;
grant execute on function tarazyar_reports.record_institution_decision(text,uuid,text,text) to authenticated;

-- رابط API فقط توابع دارای کنترل نقش و شرکت را فراخوانی می‌کند.
create function public.get_my_institution_queue()
returns jsonb language sql stable security invoker set search_path='' as $review$
  select tarazyar_reports.current_institution_queue();
$review$;
create function public.get_my_institution_period(p_module text,p_period_id uuid)
returns jsonb language sql stable security invoker set search_path='' as $review$
  select tarazyar_reports.institution_period_detail(p_module,p_period_id);
$review$;
create function public.submit_my_institution_review(p_module text,p_period_id uuid,p_decision text,p_note text)
returns void language sql security invoker set search_path='' as $review$
  select tarazyar_reports.record_institution_decision(p_module,p_period_id,p_decision,p_note);
$review$;
revoke all on function public.get_my_institution_queue(),
  public.get_my_institution_period(text,uuid),
  public.submit_my_institution_review(text,uuid,text,text) from public, anon, service_role;
grant execute on function public.get_my_institution_queue(),
  public.get_my_institution_period(text,uuid),
  public.submit_my_institution_review(text,uuid,text,text) to authenticated;


create or replace function tarazyar_private.sync_invitation_state()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    new.invitation_pending_at := null;
    if not new.is_active and new.role in ('consultant','accountant','company_admin','observer','hr','institution_reviewer') then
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
  if not found or p_role is null or p_role not in ('consultant','accountant','company_admin','observer','hr','institution_reviewer')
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
  elsif p_role = 'institution_reviewer' then
    if not exists (
      select 1 from tarazyar_reports.reviewer_company m join public.companies c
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
  if p_role is null or p_role not in ('consultant','accountant','company_admin','observer','hr','institution_reviewer')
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
  elsif p_role = 'institution_reviewer' then
    insert into tarazyar_reports.reviewer_company(user_id,company_id)
      values (p_user_id,p_company_ids[1]);
  else
    insert into public.company_users (user_id,company_id,role,is_active)
      values (p_user_id,p_company_ids[1],p_role,false);
  end if;
end;
$$;

-- اعلان نقش‌های جدید از گردش کار موجود خوانده می‌شود و جدول اعلان افزوده نمی‌شود.
create or replace function public.get_workspace_notifications()
returns table(id uuid,company_id uuid,company_name text,module text,status text,created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  with actor as materialized (
    select u.role from public.users u where u.id=(select auth.uid()) and u.is_active
  ), relevant_companies as materialized (
    select c.id,c.name,a.role from public.companies c cross join actor a
    where (a.role in ('owner','consultant','company_admin','accountant') and public.user_can_access_company(c.id))
       or (a.role='hr' and c.id=((select tarazyar_reports.current_hr_company())->>'id')::uuid)
       or (a.role='institution_reviewer' and c.id=(select tarazyar_reports.current_reviewer_company()))
  ), workflow_events as (
    select w.id,w.company_id,c.name,'payroll'::text as module,w.to_status,w.created_at,c.role,w.period_id,w.acted_by
    from public.payroll_period_workflow w join relevant_companies c on c.id=w.company_id
    where w.created_at >= now() - interval '90 days'
    union all
    select w.id,w.company_id,c.name,'banking'::text as module,w.to_status,w.created_at,c.role,w.period_id,w.acted_by
    from public.cash_fiscal_period_workflow w join relevant_companies c on c.id=w.company_id
    where w.created_at >= now() - interval '90 days'
    union all
    select w.id,w.company_id,c.name,'income'::text as module,w.to_status,w.created_at,c.role,w.period_id,w.acted_by
    from public.income_fiscal_period_workflow w join relevant_companies c on c.id=w.company_id
    where w.created_at >= now() - interval '90 days'
    union all
    select w.id,w.company_id,c.name,'expense'::text as module,w.to_status,w.created_at,c.role,w.period_id,w.acted_by
    from public.expense_fiscal_period_workflow w join relevant_companies c on c.id=w.company_id
    where w.created_at >= now() - interval '90 days'
    union all
    select w.id,w.company_id,c.name,'receivables'::text as module,w.to_status,w.created_at,c.role,w.period_id,w.acted_by
    from public.income_receivable_period_workflow w join relevant_companies c on c.id=w.company_id
    where w.created_at >= now() - interval '90 days'
    union all
    select w.id,w.company_id,c.name,'payables'::text as module,w.to_status,w.created_at,c.role,w.period_id,w.acted_by
    from public.payable_fiscal_period_workflow w join relevant_companies c on c.id=w.company_id
    where w.created_at >= now() - interval '90 days'
  ) select w.id,w.company_id,w.name,w.module,
    case when w.role='institution_reviewer' then 'institution_pending' else w.to_status end,
    w.created_at
  from workflow_events w
  where (w.role='hr' and w.module='payroll')
    or (w.role='institution_reviewer' and w.acted_by is distinct from (select auth.uid())
      and w.to_status in ('submitted_to_consultant','pending_consultant')
      and exists (select 1 from tarazyar_reports.waiting_institution_periods p
        where p.id=w.period_id and p.company_id=w.company_id and p.module=w.module)
      and not exists (select 1 from tarazyar_reports.institution_signoff s
        where s.period_id=w.period_id and s.company_id=w.company_id and s.module=w.module))
    or w.role in ('owner','consultant','company_admin','accountant')
  order by w.created_at desc,w.id desc limit 50;
$$;


-- داده‌های دوره هنگام بررسی ثابت می‌مانند. قفل دوره، تغییر هم‌زمان داده و وضعیت را هماهنگ می‌کند.
create function tarazyar_reports.freeze_institution_period_rows()
returns trigger language plpgsql security definer set search_path='' as $review$
declare
  period_table text:=tg_argv[0];
  period_column text:=tg_argv[1];
  edit_status text:=tg_argv[2];
  old_row jsonb;
  new_row jsonb;
  row_data jsonb;
  company uuid;
  period uuid;
  current_status text;
begin
  if tg_op<>'INSERT' then old_row:=to_jsonb(old); end if;
  if tg_op<>'DELETE' then new_row:=to_jsonb(new); end if;

  foreach row_data in array array[old_row,new_row] loop
    if row_data is null then continue; end if;
    company:=(row_data->>'company_id')::uuid;
    period:=(row_data->>period_column)::uuid;
    if not exists (
      select 1 from tarazyar_reports.reviewer_company m
      join public.users u on u.id=m.user_id and u.is_active and u.role='institution_reviewer'
      where m.company_id=company
    ) then continue; end if;
    execute format('select p.status from public.%I p where p.id=$1 and p.company_id=$2 for share',period_table)
      into current_status using period,company;
    if tg_op='DELETE' and current_status is null and pg_trigger_depth()>1 then
      continue;
    end if;
    if current_status is distinct from edit_status then
      raise exception using errcode='42501',message='ویرایش اطلاعات دوره پس از ارسال برای بررسی مجاز نیست.';
    end if;
  end loop;
  if tg_op='DELETE' then return old; end if;
  return new;
end;
$review$;
revoke all on function tarazyar_reports.freeze_institution_period_rows() from public, anon, authenticated, service_role;
create trigger freeze_institution_period_rows before insert or update or delete on public.income_recognitions
for each row execute function tarazyar_reports.freeze_institution_period_rows('income_fiscal_periods','fiscal_period_id','open');
create trigger freeze_institution_period_rows before insert or update or delete on public.expense_recognitions
for each row execute function tarazyar_reports.freeze_institution_period_rows('expense_fiscal_periods','fiscal_period_id','open');
create trigger freeze_institution_period_rows before insert or update or delete on public.income_receivables
for each row execute function tarazyar_reports.freeze_institution_period_rows('income_receivable_fiscal_periods','fiscal_period_id','open');
create trigger freeze_institution_period_rows before insert or update or delete on public.payables
for each row execute function tarazyar_reports.freeze_institution_period_rows('payable_fiscal_periods','fiscal_period_id','open');
create trigger freeze_institution_period_rows before insert or update or delete on public.payroll_records
for each row execute function tarazyar_reports.freeze_institution_period_rows('payroll_periods','payroll_period_id','draft');
create trigger freeze_institution_period_rows before insert or update or delete on public.bank_account_periods
for each row execute function tarazyar_reports.freeze_institution_period_rows('cash_fiscal_periods','period_id','open');
create trigger freeze_institution_period_rows before insert or update or delete on public.cash_box_periods
for each row execute function tarazyar_reports.freeze_institution_period_rows('cash_fiscal_periods','period_id','open');
create trigger freeze_institution_period_rows before insert or update or delete on public.petty_cash_periods
for each row execute function tarazyar_reports.freeze_institution_period_rows('cash_fiscal_periods','period_id','open');
