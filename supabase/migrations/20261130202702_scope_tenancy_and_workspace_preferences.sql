-- مرز دسترسی شرکت باید در دیتابیس کنترل شود تا همهٔ مصرف‌کنندگان API آن را رعایت کنند.
create or replace function public.user_can_access_company(target_company_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.users u cross join public.companies c
    where u.id = auth.uid() and u.is_active and c.id = target_company_id
      and (u.role = 'owner' or (c.is_active and (
        c.owner_id = u.id or c.owner_user_id = u.id
        or exists (select 1 from public.company_users m
          where m.user_id = u.id and m.company_id = c.id and m.is_active)
        or (u.role = 'consultant' and exists (
          select 1 from public.consultant_company_assignments a
          where a.consultant_user_id = u.id and a.company_id = c.id and a.is_active
           and (a.start_date is null or a.start_date <= current_date)
           and (a.end_date is null or a.end_date >= current_date)))
      )))
  );
$$;

create or replace function public.user_has_company_permission(target_company_id uuid, required_permission_code text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.users u
    where u.id = auth.uid() and u.is_active
      and public.user_can_access_company(target_company_id)
      and (u.role = 'owner' or exists (
        select 1 from public.role_permissions rp
        join public.permissions p on p.id = rp.permission_id
        where p.code = required_permission_code
          and rp.role = coalesce(
            (select m.role from public.company_users m
             where m.user_id = u.id and m.company_id = target_company_id and m.is_active
             order by m.id limit 1),
            u.role
          )
      ))
  );
$$;

create or replace function public.user_has_payable_company_access(p_company_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select public.user_can_access_company(p_company_id);
$$;

drop policy activity_select on public.activity_logs;
create policy activity_user_or_owner on public.activity_logs
for select to authenticated using (user_id = (select auth.uid()) or (select public.is_owner()));

drop policy authenticated_select_subscriptions on public.subscriptions;
create policy subscriptions_company_scope on public.subscriptions for select to authenticated
using ((select public.is_owner()) or (
    public.user_can_access_company(company_id) and exists (
       select 1 from public.company_users m where m.user_id = (select auth.uid())
        and m.company_id = subscriptions.company_id and m.is_active and m.role = 'company_admin'
    )
));

create schema if not exists tarazyar_private;
revoke all on schema tarazyar_private from public, anon, authenticated;

create or replace function tarazyar_private.prevent_company_reassignment()
returns trigger language plpgsql set search_path = '' as $$
begin
  if old.company_id is distinct from new.company_id then
    raise exception 'انتقال رکورد به شرکت دیگر مجاز نیست' using errcode = '23514';
  end if;
  return new;
end;
$$;

-- شرط به‌روزرسانی روی ردیف جدید هم اعمال می‌شود.
alter policy expense_fiscal_periods_update on public.expense_fiscal_periods
  with check (public.user_can_access_company(company_id) and ((EXISTS ( SELECT 1
   FROM users u
  WHERE ((u.id = auth.uid()) AND (u.is_active = true) AND (u.role = 'owner'::text)))) OR (EXISTS ( SELECT 1
   FROM companies c
  WHERE ((c.id = expense_fiscal_periods.company_id) AND ((c.owner_user_id = auth.uid()) OR (c.owner_id = auth.uid()))))) OR (EXISTS ( SELECT 1
   FROM company_users cu
  WHERE ((cu.company_id = expense_fiscal_periods.company_id) AND (cu.user_id = auth.uid()) AND (cu.is_active = true) AND (cu.role = ANY (ARRAY['company_admin'::text, 'accountant'::text]))))) OR user_has_company_permission(company_id, 'expense.periods.submit'::text)));
create trigger expense_fiscal_periods_company_immutable before update of company_id on public.expense_fiscal_periods
for each row execute function tarazyar_private.prevent_company_reassignment();
alter policy expense_fiscal_years_update on public.expense_fiscal_years
  with check (public.user_can_access_company(company_id) and ((EXISTS ( SELECT 1
   FROM users u
  WHERE ((u.id = auth.uid()) AND (u.is_active = true) AND (u.role = 'owner'::text)))) OR (EXISTS ( SELECT 1
   FROM companies c
  WHERE ((c.id = expense_fiscal_years.company_id) AND ((c.owner_user_id = auth.uid()) OR (c.owner_id = auth.uid()))))) OR (EXISTS ( SELECT 1
   FROM company_users cu
  WHERE ((cu.company_id = expense_fiscal_years.company_id) AND (cu.user_id = auth.uid()) AND (cu.is_active = true) AND (cu.role = ANY (ARRAY['company_admin'::text, 'accountant'::text]))))) OR user_has_company_permission(company_id, 'expense.periods.submit'::text)));
create trigger expense_fiscal_years_company_immutable before update of company_id on public.expense_fiscal_years
for each row execute function tarazyar_private.prevent_company_reassignment();

drop policy payroll_cost_center_records_select_authenticated on public.payroll_cost_center_records;
drop policy payroll_cost_center_records_insert_authenticated on public.payroll_cost_center_records;
drop policy payroll_cost_center_records_update_authenticated on public.payroll_cost_center_records;
drop policy payroll_cost_center_records_delete_authenticated on public.payroll_cost_center_records;

create policy payroll_centers_read on public.payroll_cost_center_records for select to authenticated
using (public.user_can_access_company(company_id));
create policy payroll_centers_insert on public.payroll_cost_center_records for insert to authenticated
with check (public.user_can_access_company(company_id)
  and (select auth.uid()) = created_by
  and exists (select 1 from public.users u where u.id = (select auth.uid())
    and u.role in ('owner', 'consultant','accountant')));
create policy payroll_centers_update on public.payroll_cost_center_records for update to authenticated
using (public.user_can_access_company(company_id) and exists (
  select 1 from public.users u where u.id = (select auth.uid()) and u.role in ('owner','consultant','accountant')
)) with check (public.user_can_access_company(company_id));
create policy payroll_centers_delete on public.payroll_cost_center_records for delete to authenticated
using (public.user_can_access_company(company_id) and exists (
  select 1 from public.users u where u.id = (select auth.uid()) and u.role in ('owner','consultant','accountant')
));
create trigger payroll_cost_center_records_company_immutable
before update of company_id on public.payroll_cost_center_records
for each row execute function tarazyar_private.prevent_company_reassignment();

-- ارتباط مرکز هزینه و دوره، شناسه و شرکت را با هم کنترل می‌کند.
alter table public.payroll_periods add constraint payroll_period_company_identity unique (company_id, id);
alter table public.cost_centers add constraint cost_center_company_identity unique (company_id, id);
alter table public.payroll_cost_center_records
  add constraint payroll_center_same_period_company foreign key (company_id, payroll_period_id)
    references public.payroll_periods(company_id, id) on delete cascade not valid,
  add constraint payroll_center_same_cost_center_company foreign key (company_id, cost_center_id)
    references public.cost_centers(company_id, id) not valid;
alter table public.payroll_cost_center_records validate constraint payroll_center_same_period_company;
alter table public.payroll_cost_center_records validate constraint payroll_center_same_cost_center_company;

create or replace function public.calculate_payroll_employer_cost(target_payroll_period_id uuid)
returns numeric language sql stable security invoker set search_path = '' as $$
  select coalesce(sum(coalesce(pr.gross_salary, 0) + coalesce(pr.employer_insurance, 0)), 0)
  from public.payroll_records pr where pr.payroll_period_id = target_payroll_period_id;
$$;

create or replace function public.create_cash_fiscal_year(p_company_id uuid, p_year integer) returns uuid
language plpgsql security definer set search_path = public, pg_temp
as $function$
declare
  v_year_id uuid;
  v_month integer;
  v_month_name text;
begin
  if p_year is null or p_year not between 1300 and 1600 then
    raise exception 'سال مالی نامعتبر است' using errcode = '22023';
  end if;
  if not exists (select 1 from public.users u where u.id = auth.uid()
      and u.is_active and u.role in ('owner','consultant','accountant','company_admin')) then
    raise exception 'ایجاد سال مالی مجاز نیست' using errcode = '42501';
  end if;


  if not public.user_can_access_company(p_company_id) then
    raise exception 'دسترسی به شرکت مجاز نیست';
  end if;

  insert into public.cash_fiscal_years (
    company_id,
    year,
    title,
    created_by
  )
  values (
    p_company_id,
    p_year,
    'سال مالی ' || p_year,
    auth.uid()
  )
  on conflict (company_id, year)
  do update set
    updated_at = now()
  returning id into v_year_id;


  for v_month in 1..12 loop

    v_month_name :=
      case v_month
        when 1 then 'فروردین'
        when 2 then 'اردیبهشت'
        when 3 then 'خرداد'
        when 4 then 'تیر'
        when 5 then 'مرداد'
        when 6 then 'شهریور'
        when 7 then 'مهر'
        when 8 then 'آبان'
        when 9 then 'آذر'
        when 10 then 'دی'
        when 11 then 'بهمن'
        when 12 then 'اسفند'
      end;

    insert into public.cash_fiscal_periods (
      fiscal_year_id,
      company_id,
      year,
      month,
      title
    )
    values (
      v_year_id,
      p_company_id,
      p_year,
      v_month,
      v_month_name || ' ' || p_year
    )
    on conflict (company_id, year, month)
    do nothing;

  end loop;

  return v_year_id;
end;
$function$;

-- امضای قبلی برای سازگاری حفظ می‌شود. شناسهٔ ثبت‌کننده از نشست می‌آید.
drop function public.create_cash_fiscal_year(uuid,integer,uuid);
create function public.create_cash_fiscal_year(p_company_id uuid, p_year integer, p_created_by uuid)
returns uuid language sql security invoker set search_path = '' as $$
  select public.create_cash_fiscal_year(p_company_id,p_year);
$$;
revoke execute on function public.create_cash_fiscal_year(uuid,integer,uuid) from public, anon;
grant execute on function public.create_cash_fiscal_year(uuid,integer,uuid) to authenticated, service_role;

create or replace function public.owner_dashboard_summary() returns json
language plpgsql security definer set search_path = public, pg_temp
as $function$
declare
result json;
begin
  if not public.is_owner() then
    raise exception 'این گزارش ویژهٔ مالک سامانه است' using errcode = '42501';
  end if;


select json_build_object(

'total_users',
(
select count(*) from users
),

'active_users',
(
select count(*) from users
where is_active=true
),

'total_companies',
(
select count(*) from companies
),

'active_companies',
(
select count(*) from companies
where is_active=true
),

'active_subscriptions',
(
select count(*) from subscriptions
where status='active'
),

'monthly_revenue',
coalesce(
(
select sum(amount)
from payments
where date_trunc('month',created_at)=date_trunc('month',now())
),
0
),

'yearly_revenue',
coalesce(
(
select sum(amount)
from payments
where date_trunc('year',created_at)=date_trunc('year',now())
),
0
),

'today_logins',
(
select count(*)
from activity_logs
where action='login'
and created_at::date=current_date
),

'online_users',
(
select count(*)
from users
where is_online=true
),

'today_activities',
(
select count(*)
from activity_logs
where created_at::date=current_date
)

)

into result;

return result;

end;
$function$;

create or replace function public.ensure_default_expense_categories(p_company_id uuid) returns void
language plpgsql security definer set search_path = public, pg_temp
as $function$
begin
  if pg_trigger_depth() = 0 and not public.user_can_access_company(p_company_id) then
    raise exception 'دسترسی به شرکت مجاز نیست' using errcode = '42501';
  end if;


  if p_company_id is null then
    raise exception 'شناسه شرکت الزامی است.';
  end if;

  if not exists (
    select 1
    from public.companies
    where id = p_company_id
  ) then
    raise exception 'شرکت پیدا نشد.';
  end if;


  insert into public.expense_categories (
    company_id,
    code,
    name,
    expense_type,
    is_active
  )
  values
    (p_company_id, 'NON-001', 'هزینه مالی و کارمزد بانکی', 'non_operational', true),
    (p_company_id, 'NON-002', 'جرائم و خسارات', 'non_operational', true),
    (p_company_id, 'NON-003', 'سایر هزینه‌های غیرعملیاتی', 'non_operational', true),

    (p_company_id, 'OP-001', 'مواد و ملزومات', 'operational', true),
    (p_company_id, 'OP-002', 'اجاره', 'operational', true),
    (p_company_id, 'OP-003', 'برق', 'operational', true),
    (p_company_id, 'OP-004', 'آب', 'operational', true),
    (p_company_id, 'OP-005', 'گاز', 'operational', true),
    (p_company_id, 'OP-006', 'تعمیر و نگهداری', 'operational', true),
    (p_company_id, 'OP-007', 'حمل و نقل', 'operational', true),
    (p_company_id, 'OP-008', 'بازاریابی و تبلیغات', 'operational', true),
    (p_company_id, 'OP-009', 'خدمات و پیمانکاری', 'operational', true),
    (p_company_id, 'OP-010', 'استهلاک', 'operational', true),
    (p_company_id, 'OP-011', 'سایر هزینه‌های عملیاتی', 'operational', true),
    (p_company_id, 'OP-012', 'حقوق و مزایا', 'operational', true)

  on conflict (company_id, code)
  do update set
    name = excluded.name,
    expense_type = excluded.expense_type,
    is_active = true;

end;
$function$;

create or replace function public.ensure_default_income_categories(p_company_id uuid) returns void
language plpgsql security definer set search_path = public, pg_temp
as $function$
begin
  if pg_trigger_depth() = 0 and not public.user_can_access_company(p_company_id) then
    raise exception 'دسترسی به شرکت مجاز نیست' using errcode = '42501';
  end if;


    if p_company_id is null then
        raise exception 'شناسه شرکت الزامی است.';
    end if;


    insert into public.income_categories (
        company_id,
        name,
        code,
        description,
        is_active,
        is_system,
        category_type
    )

    values

    (
        p_company_id,
        'فروش کالا',
        'OP-SALES',
        'درآمد حاصل از فروش کالا',
        true,
        true,
        'operational'
    ),

    (
        p_company_id,
        'ارائه خدمات',
        'OP-SERVICE',
        'درآمد حاصل از ارائه خدمات',
        true,
        true,
        'operational'
    ),

    (
        p_company_id,
        'قراردادهای پیمانکاری',
        'OP-CONTRACT',
        'درآمد حاصل از قراردادهای پیمانکاری',
        true,
        true,
        'operational'
    ),

    (
        p_company_id,
        'سایر درآمدهای عملیاتی',
        'OP-OTHER',
        'سایر درآمدهای مرتبط با فعالیت اصلی شرکت',
        true,
        true,
        'operational'
    ),

    (
        p_company_id,
        'سود و درآمد بانکی',
        'NONOP-BANK',
        'سود و درآمد حاصل از منابع بانکی',
        true,
        true,
        'non_operational'
    ),

    (
        p_company_id,
        'درآمد حاصل از فروش دارایی‌ها',
        'NONOP-ASSET',
        'درآمد حاصل از فروش دارایی‌های شرکت',
        true,
        true,
        'non_operational'
    ),

    (
        p_company_id,
        'سایر درآمدهای غیرعملیاتی',
        'NONOP-OTHER',
        'سایر درآمدهای غیرمرتبط با فعالیت اصلی شرکت',
        true,
        true,
        'non_operational'
    )

    -- نکته اصلی:
    -- چون index ما partial است، شرط WHERE باید اینجا هم باشد.
    on conflict (company_id, code)
    where code is not null

    do update set
        name = excluded.name,
        description = excluded.description,
        is_system = true,
        category_type = excluded.category_type,
        is_active = true,
        updated_at = now();

end;
$function$;

alter function public.get_previous_bank_closing_balance(uuid,uuid) security invoker;
alter function public.get_previous_cash_box_closing_balance(uuid,uuid) security invoker;
alter function public.get_previous_petty_cash_closing_balance(uuid,uuid) security invoker;

-- مجوز اجرایی توابع مدیریتی از نقش مهمان گرفته می‌شود. مجوز صریح نقش‌های قبلی حفظ می‌شود.
do $$
declare f record;
begin
  for f in select p.oid::regprocedure::text as signature,
       has_function_privilege('authenticated',p.oid,'execute') as app_access,
       has_function_privilege('service_role',p.oid,'execute') as service_access
    from pg_proc p where p.pronamespace='public'::regnamespace
      and (p.prosecdef or p.proname in ('calculate_payroll_employer_cost','get_previous_bank_closing_balance',
        'get_previous_cash_box_closing_balance','get_previous_petty_cash_closing_balance'))
      and p.prorettype <> 'trigger'::regtype
      and not exists (select 1 from pg_depend d where d.classid='pg_proc'::regclass
        and d.objid=p.oid and d.deptype='e')
  loop
    execute format('revoke execute on function %s from public, anon',f.signature);
    if f.app_access then execute format('grant execute on function %s to authenticated',f.signature); end if;
    if f.service_access then execute format('grant execute on function %s to service_role',f.signature); end if;
  end loop;
end;
$$;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('company-logos','company-logos',true,524288,array['image/png','image/jpeg','image/webp'])
on conflict (id) do update set file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

drop policy company_logo_select on storage.objects;
drop policy company_logo_upload on storage.objects;
drop policy company_logo_update on storage.objects;
drop policy company_logo_delete on storage.objects;
create policy owner_company_logo_management on storage.objects for all to authenticated
using (bucket_id = 'company-logos' and (select public.is_owner())
  and (storage.foldername(name))[1] = (select auth.uid())::text)
with check (bucket_id = 'company-logos' and (select public.is_owner())
  and (storage.foldername(name))[1] = (select auth.uid())::text);

-- وضعیت خواندن هر کاربر یک ردیف است. متن و تاریخ اعلان از رخدادهای موجود خوانده می‌شود.
create table public.workspace_preferences (
  user_id uuid primary key references public.users(id) on delete cascade,
  notifications_read_at timestamptz,
  show_notification_badge boolean not null default true
);
alter table public.workspace_preferences enable row level security;
revoke all on public.workspace_preferences from public, anon, authenticated;
grant select on public.workspace_preferences to authenticated;
grant insert (user_id,show_notification_badge), update (user_id,show_notification_badge)
  on public.workspace_preferences to authenticated;
create policy own_active_workspace_preferences on public.workspace_preferences for all to authenticated
using (user_id = (select auth.uid()) and exists (
  select 1 from public.users u where u.id = (select auth.uid()) and u.is_active
))
with check (user_id = (select auth.uid()) and exists (
  select 1 from public.users u where u.id = (select auth.uid()) and u.is_active
));

create or replace function public.update_my_workspace_profile(p_full_name text, p_mobile text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if length(trim(coalesce(p_full_name,''))) not between 1 and 100
      or length(coalesce(p_mobile,'')) > 30 then
    raise exception 'اطلاعات پروفایل معتبر نیست' using errcode = '22023';
  end if;
  update public.users set full_name = trim(p_full_name), mobile = nullif(trim(p_mobile),''),
    updated_at = now() where id = auth.uid() and is_active;
  if not found then raise exception 'حساب فعال پیدا نشد' using errcode = '42501'; end if;
end;
$$;

create or replace function public.mark_workspace_notifications_read(p_through timestamptz)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_through is null or not exists (select 1 from public.users u where u.id = auth.uid() and u.is_active) then
    raise exception 'ثبت وضعیت خواندن مجاز نیست' using errcode = '42501';
  end if;
  insert into public.workspace_preferences(user_id,notifications_read_at)
    values (auth.uid(),least(p_through,now()))
    on conflict (user_id) do update set notifications_read_at =
      greatest(workspace_preferences.notifications_read_at, excluded.notifications_read_at);
end;
$$;

create or replace function public.get_workspace_notifications()
returns table(id uuid,company_id uuid,company_name text,module text,status text,created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  with relevant_companies as materialized (
    select c.id,c.name from public.companies c
    where exists (
      select 1 from public.users u where u.id = (select auth.uid()) and u.is_active
        and u.role in ('owner','consultant','company_admin','accountant')
    ) and public.user_can_access_company(c.id)
  ), workflow_events as (
    select w.id,w.company_id,c.name,'payroll'::text as module,w.to_status,w.created_at
    from public.payroll_period_workflow w join relevant_companies c on c.id=w.company_id
    where w.created_at >= now() - interval '90 days'
    union all
    select w.id,w.company_id,c.name,'banking'::text as module,w.to_status,w.created_at
    from public.cash_fiscal_period_workflow w join relevant_companies c on c.id=w.company_id
    where w.created_at >= now() - interval '90 days'
    union all
    select w.id,w.company_id,c.name,'income'::text as module,w.to_status,w.created_at
    from public.income_fiscal_period_workflow w join relevant_companies c on c.id=w.company_id
    where w.created_at >= now() - interval '90 days'
    union all
    select w.id,w.company_id,c.name,'expense'::text as module,w.to_status,w.created_at
    from public.expense_fiscal_period_workflow w join relevant_companies c on c.id=w.company_id
    where w.created_at >= now() - interval '90 days'
    union all
    select w.id,w.company_id,c.name,'receivables'::text as module,w.to_status,w.created_at
    from public.income_receivable_period_workflow w join relevant_companies c on c.id=w.company_id
    where w.created_at >= now() - interval '90 days'
    union all
    select w.id,w.company_id,c.name,'payables'::text as module,w.to_status,w.created_at
    from public.payable_fiscal_period_workflow w join relevant_companies c on c.id=w.company_id
    where w.created_at >= now() - interval '90 days'
  ) select * from workflow_events w order by w.created_at desc, w.id desc limit 50;
$$;
revoke execute on function public.update_my_workspace_profile(text,text),
  public.mark_workspace_notifications_read(timestamptz), public.get_workspace_notifications() from public, anon;
grant execute on function public.update_my_workspace_profile(text,text),
  public.mark_workspace_notifications_read(timestamptz), public.get_workspace_notifications() to authenticated;

-- حساب در انتظار پذیرش و حسابی که مدیر تعلیق کرده است وضعیت یکسان ندارند.
alter table public.users add column invitation_pending_at timestamptz;

create or replace function tarazyar_private.sync_invitation_state()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    new.invitation_pending_at := null;
    if not new.is_active and new.role in ('consultant','accountant','company_admin') then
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
create trigger workspace_invitation_state before insert or update on public.users
for each row execute function tarazyar_private.sync_invitation_state();

create or replace function public.accept_my_workspace_invitation(p_role text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  account public.users%rowtype;
begin
  select * into account from public.users where id = auth.uid() for update;
  if not found or p_role is null or p_role not in ('consultant','accountant','company_admin')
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
revoke execute on function public.accept_my_workspace_invitation(text) from public, anon;
grant execute on function public.accept_my_workspace_invitation(text) to authenticated;
