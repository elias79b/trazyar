-- کنترل دسترسی دوره‌های هزینه، پرداختنی و ارسال حقوق منابع انسانی.
CREATE OR REPLACE FUNCTION public.process_expense_fiscal_period(p_period_id uuid, p_action text, p_note text DEFAULT NULL::text)
 RETURNS expense_fiscal_periods
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_period public.expense_fiscal_periods%rowtype;
  v_old_status text;
  v_new_status text;
  v_role text;
begin

  select *
  into v_period
  from public.expense_fiscal_periods
  where id = p_period_id
  for update;

  if not found then
    raise exception 'دوره هزینه پیدا نشد';
  end if;

  select role
  into v_role
  from public.users
  where id = auth.uid() and is_active;

  if v_role is null or not public.user_can_access_company(v_period.company_id) then
    raise exception 'دسترسی به دوره هزینه مجاز نیست.' using errcode='42501';
  end if;

  v_old_status := v_period.status;

  -- ----------------------------------------------------------
  -- حسابدار → مدیرعامل
  -- ----------------------------------------------------------

  if p_action = 'submit_to_company_admin' then

    if v_role <> 'accountant' then
      raise exception 'فقط حسابدار می‌تواند دوره را ارسال کند';
    end if;

    if v_old_status <> 'open' then
      raise exception 'این دوره قابل ارسال نیست';
    end if;

    v_new_status := 'submitted_to_company_admin';

  -- ----------------------------------------------------------
  -- مدیرعامل → مشاور
  -- ----------------------------------------------------------

  elsif p_action = 'approve_and_send_to_consultant' then

    if v_role not in ('company_admin', 'owner') then
      raise exception 'فقط مدیرعامل یا مالک می‌تواند دوره را تأیید کند';
    end if;

    if v_old_status <> 'submitted_to_company_admin' then
      raise exception 'وضعیت دوره برای این عملیات صحیح نیست';
    end if;

    v_new_status := 'submitted_to_consultant';

  -- ----------------------------------------------------------
  -- مدیرعامل → برگشت به حسابدار
  -- ----------------------------------------------------------

  elsif p_action = 'return_to_accountant' then

    if v_role not in ('company_admin', 'owner') then
      raise exception 'فقط مدیرعامل یا مالک می‌تواند دوره را برگشت بزند';
    end if;

    if v_old_status <> 'submitted_to_company_admin' then
      raise exception 'وضعیت دوره برای برگشت صحیح نیست';
    end if;

    v_new_status := 'open';

  -- ----------------------------------------------------------
  -- مشاور → تأیید نهایی
  -- ----------------------------------------------------------

  elsif p_action = 'approve_by_consultant' then

    if v_role <> 'consultant' then
      raise exception 'فقط مشاور می‌تواند تأیید نهایی کند';
    end if;

    if v_old_status <> 'submitted_to_consultant' then
      raise exception 'وضعیت دوره برای تأیید مشاور صحیح نیست';
    end if;

    if not exists (
      select 1
      from public.consultant_company_assignments cca
      where cca.company_id = v_period.company_id
        and cca.consultant_user_id = auth.uid()
        and cca.is_active = true
    ) then
      raise exception 'این مشاور به شرکت دسترسی ندارد';
    end if;

    v_new_status := 'approved';

  -- ----------------------------------------------------------
  -- مشاور → برگشت به حسابدار
  -- ----------------------------------------------------------

  elsif p_action = 'return_by_consultant' then

    if v_role <> 'consultant' then
      raise exception 'فقط مشاور می‌تواند دوره را برگشت بزند';
    end if;

    if v_old_status <> 'submitted_to_consultant' then
      raise exception 'وضعیت دوره برای برگشت صحیح نیست';
    end if;

    if not exists (
      select 1
      from public.consultant_company_assignments cca
      where cca.company_id = v_period.company_id
        and cca.consultant_user_id = auth.uid()
        and cca.is_active = true
    ) then
      raise exception 'این مشاور به شرکت دسترسی ندارد';
    end if;

    v_new_status := 'open';

  -- ----------------------------------------------------------
  -- بستن دوره
  -- ----------------------------------------------------------

  elsif p_action = 'close' then

    if v_role not in ('owner', 'company_admin', 'consultant') then
      raise exception 'شما مجوز بستن دوره را ندارید';
    end if;

    if v_old_status <> 'approved' then
      raise exception 'فقط دوره تأییدشده قابل بستن است';
    end if;

    v_new_status := 'closed';

  -- ----------------------------------------------------------
  -- بازگشایی
  -- ----------------------------------------------------------

  elsif p_action = 'reopen' then

    if v_role not in ('owner', 'company_admin') then
      raise exception 'فقط مالک یا مدیرعامل می‌تواند دوره را باز کند';
    end if;

    if v_old_status <> 'closed' then
      raise exception 'فقط دوره بسته‌شده قابل بازگشایی است';
    end if;

    v_new_status := 'open';

  else
    raise exception 'عملیات نامعتبر است';
  end if;

  update public.expense_fiscal_periods
  set
    status = v_new_status,
    updated_at = now()
  where id = p_period_id
  returning * into v_period;

  insert into public.expense_fiscal_period_workflow (
    period_id,
    company_id,
    from_status,
    to_status,
    acted_by,
    note
  )
  values (
    v_period.id,
    v_period.company_id,
    v_old_status,
    v_new_status,
    auth.uid(),
    p_note
  );

  return v_period;
end;
$function$;

CREATE OR REPLACE FUNCTION public.process_payroll_period(p_period_id uuid, p_action text, p_note text DEFAULT NULL::text)
 RETURNS payroll_periods
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$

declare
  v_period public.payroll_periods;
  v_user_id uuid;
  v_role text;

  v_old_status text;
  v_new_status text;

  v_note text;

begin

  -- ----------------------------------------------------------
  -- Current user
  -- ----------------------------------------------------------

  v_user_id := auth.uid();

  if v_user_id is null then
    raise exception 'کاربر وارد سیستم نشده است.';
  end if;


  -- ----------------------------------------------------------
  -- User role
  -- ----------------------------------------------------------

  select lower(trim(role))
  into v_role
  from public.users
  where id = v_user_id
    and is_active = true;

  if v_role is null then
    raise exception 'کاربر فعال پیدا نشد.';
  end if;


  -- ----------------------------------------------------------
  -- Payroll period
  -- ----------------------------------------------------------

  select *
  into v_period
  from public.payroll_periods
  where id = p_period_id
  for update;

  if not found then
    raise exception 'دوره حقوق و دستمزد پیدا نشد.';
  end if;


  -- ----------------------------------------------------------
  -- Company access
  -- ----------------------------------------------------------

  if not (public.user_can_access_company(v_period.company_id) or (
    v_role='hr' and p_action='submit_to_ceo'
    and v_period.company_id=((select tarazyar_reports.current_hr_company())->>'id')::uuid
  )) then
    raise exception 'شما به این شرکت دسترسی ندارید.';
  end if;


  v_old_status := v_period.status;
  v_note := nullif(trim(coalesce(p_note, '')), '');


  -- ==========================================================
  -- ACCOUNTANT
  --
  -- draft -> pending_ceo
  -- ==========================================================

  if p_action = 'submit_to_ceo' then

    if v_role not in ('accountant','hr') then
      raise exception
        'فقط حسابدار می‌تواند دوره حقوق را برای مدیرعامل ارسال کند.';
    end if;

    if v_old_status <> 'draft' then
      raise exception
        'این دوره در وضعیت قابل ارسال برای مدیرعامل نیست.';
    end if;

    if not user_has_company_permission(
      v_period.company_id,
      'payroll.periods.manage'
    ) then
      raise exception
        'شما مجوز ارسال دوره حقوق را ندارید.';
    end if;

    v_new_status := 'pending_ceo';


  -- ==========================================================
  -- COMPANY ADMIN / OWNER
  --
  -- pending_ceo -> ceo_approved
  -- ==========================================================

  elsif p_action = 'approve_by_ceo' then

    if v_role not in ('company_admin', 'owner') then
      raise exception
        'فقط مدیرعامل یا مالک می‌تواند دوره حقوق را تأیید کند.';
    end if;

    if v_old_status <> 'pending_ceo' then
      raise exception
        'این دوره در انتظار بررسی مدیرعامل نیست.';
    end if;

    v_new_status := 'ceo_approved';


  -- ==========================================================
  -- COMPANY ADMIN / OWNER
  --
  -- pending_ceo -> draft
  -- ==========================================================

  elsif p_action = 'return_to_accountant' then

    if v_role not in ('company_admin', 'owner') then
      raise exception
        'فقط مدیرعامل یا مالک می‌تواند دوره حقوق را برگشت دهد.';
    end if;

    if v_old_status <> 'pending_ceo' then
      raise exception
        'این دوره در وضعیت قابل برگشت نیست.';
    end if;

    v_new_status := 'draft';


  -- ==========================================================
  -- COMPANY ADMIN / OWNER
  --
  -- ceo_approved -> pending_consultant
  -- ==========================================================

  elsif p_action = 'send_to_consultant' then

    if v_role not in ('company_admin', 'owner') then
      raise exception
        'فقط مدیرعامل یا مالک می‌تواند دوره حقوق را برای مشاور ارسال کند.';
    end if;

    if v_old_status <> 'ceo_approved' then
      raise exception
        'این دوره تأیید مدیرعامل نشده است.';
    end if;

    v_new_status := 'pending_consultant';


  -- ==========================================================
  -- CONSULTANT
  --
  -- pending_consultant -> consultant_approved
  -- ==========================================================

  elsif p_action = 'approve_by_consultant' then

    if v_role <> 'consultant' then
      raise exception
        'فقط مشاور می‌تواند تأیید نهایی حقوق را انجام دهد.';
    end if;

    if v_old_status <> 'pending_consultant' then
      raise exception
        'این دوره در انتظار بررسی مشاور نیست.';
    end if;

    if not exists (
      select 1
      from public.consultant_company_assignments cca
      where cca.company_id = v_period.company_id
        and cca.consultant_user_id = v_user_id
        and cca.is_active = true
    ) then
      raise exception
        'این مشاور به شرکت دسترسی ندارد.';
    end if;

    v_new_status := 'consultant_approved';


  -- ==========================================================
  -- CONSULTANT
  --
  -- pending_consultant -> draft
  -- ==========================================================

  elsif p_action = 'return_by_consultant' then

    if v_role <> 'consultant' then
      raise exception
        'فقط مشاور می‌تواند دوره حقوق را برای اصلاح برگرداند.';
    end if;

    if v_old_status <> 'pending_consultant' then
      raise exception
        'این دوره در وضعیت قابل برگشت نیست.';
    end if;

    if not exists (
      select 1
      from public.consultant_company_assignments cca
      where cca.company_id = v_period.company_id
        and cca.consultant_user_id = v_user_id
        and cca.is_active = true
    ) then
      raise exception
        'این مشاور به شرکت دسترسی ندارد.';
    end if;

    v_new_status := 'draft';


  -- ==========================================================
  -- CLOSE / PAID
  -- ==========================================================

  elsif p_action = 'mark_paid' then

    if v_role not in ('owner', 'company_admin') then
      raise exception
        'فقط مالک یا مدیرعامل می‌تواند دوره حقوق را پرداخت‌شده ثبت کند.';
    end if;

    if v_old_status <> 'consultant_approved' then
      raise exception
        'فقط دوره‌ای که تأیید نهایی شده باشد قابل ثبت به‌عنوان پرداخت‌شده است.';
    end if;

    v_new_status := 'paid';


  -- ==========================================================
  -- CANCEL
  -- ==========================================================

  elsif p_action = 'cancel' then

    if v_role not in ('owner', 'company_admin') then
      raise exception
        'فقط مالک یا مدیرعامل می‌تواند دوره حقوق را لغو کند.';
    end if;

    if v_old_status in (
      'consultant_approved',
      'paid'
    ) then
      raise exception
        'این دوره پس از تأیید نهایی یا پرداخت قابل لغو نیست.';
    end if;

    v_new_status := 'cancelled';


  -- ==========================================================
  -- REOPEN CANCELLED
  -- ==========================================================

  elsif p_action = 'reopen' then

    if v_role not in ('owner', 'company_admin') then
      raise exception
        'فقط مالک یا مدیرعامل می‌تواند دوره لغوشده را باز کند.';
    end if;

    if v_old_status <> 'cancelled' then
      raise exception
        'فقط دوره لغوشده قابل بازگشایی است.';
    end if;

    v_new_status := 'draft';


  else

    raise exception
      'عملیات Workflow حقوق و دستمزد نامعتبر است: %',
      p_action;

  end if;


  -- ==========================================================
  -- Update payroll period
  -- ==========================================================

  update public.payroll_periods
  set
    status = v_new_status,
    updated_at = now()
  where id = p_period_id
  returning *
  into v_period;


  -- ==========================================================
  -- Workflow history
  -- ==========================================================

  insert into public.payroll_period_workflow (
    period_id,
    company_id,
    from_status,
    to_status,
    acted_by,
    note
  )
  values (
    v_period.id,
    v_period.company_id,
    v_old_status,
    v_new_status,
    v_user_id,
    v_note
  );


  return v_period;

end;

$function$;

CREATE OR REPLACE FUNCTION public.process_payable_fiscal_period(p_period_id uuid, p_action text, p_note text DEFAULT NULL::text)
 RETURNS payable_fiscal_periods
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_period public.payable_fiscal_periods;
  v_role text;
  v_new_status text;
BEGIN
  SELECT *
  INTO v_period
  FROM public.payable_fiscal_periods
  WHERE id = p_period_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'دوره پرداختنی یافت نشد';
  END IF;

  IF NOT public.user_has_payable_company_access(
    v_period.company_id
  ) THEN
    RAISE EXCEPTION 'دسترسی به این شرکت وجود ندارد';
  END IF;

  SELECT u.role
  INTO v_role
  FROM public.users u
  WHERE u.id = auth.uid() AND u.is_active;

  IF v_role IS NULL OR NOT public.user_can_access_company(v_period.company_id) THEN
    RAISE EXCEPTION 'دسترسی به دوره پرداختنی مجاز نیست.' USING errcode='42501';
  END IF;

  -- ==========================================================
  -- ACCOUNTANT
  -- ==========================================================

  IF p_action = 'submit_to_company_admin' THEN

    IF v_role <> 'accountant' THEN
      RAISE EXCEPTION 'فقط حسابدار می‌تواند دوره را ارسال کند';
    END IF;

    IF v_period.status <> 'open' THEN
      RAISE EXCEPTION 'دوره باید باز باشد';
    END IF;

    v_new_status := 'submitted_to_company_admin';

  -- ==========================================================
  -- COMPANY ADMIN / OWNER
  -- ==========================================================

  ELSIF p_action = 'approve_and_send_to_consultant' THEN

    IF v_role NOT IN (
      'company_admin',
      'owner'
    ) THEN
      RAISE EXCEPTION 'مجوز تأیید مدیر شرکت را ندارید';
    END IF;

    IF v_period.status <> 'submitted_to_company_admin' THEN
      RAISE EXCEPTION 'وضعیت دوره برای این عملیات معتبر نیست';
    END IF;

    v_new_status := 'submitted_to_consultant';

  ELSIF p_action = 'return_to_accountant' THEN

    IF v_role NOT IN (
      'company_admin',
      'owner'
    ) THEN
      RAISE EXCEPTION 'مجوز برگشت دوره را ندارید';
    END IF;

    IF v_period.status <> 'submitted_to_company_admin' THEN
      RAISE EXCEPTION 'وضعیت دوره برای برگشت معتبر نیست';
    END IF;

    v_new_status := 'open';

  -- ==========================================================
  -- CONSULTANT
  -- ==========================================================

  ELSIF p_action = 'approve_by_consultant' THEN

    IF v_role <> 'consultant' THEN
      RAISE EXCEPTION 'فقط مشاور می‌تواند دوره را تأیید کند';
    END IF;

    IF NOT EXISTS (
      SELECT 1
      FROM public.consultant_company_assignments cca
      WHERE cca.company_id = v_period.company_id
        AND cca.consultant_user_id = auth.uid()
        AND cca.is_active = true
    ) THEN
      RAISE EXCEPTION 'مشاور به این شرکت دسترسی ندارد';
    END IF;

    IF v_period.status <> 'submitted_to_consultant' THEN
      RAISE EXCEPTION 'وضعیت دوره برای تأیید معتبر نیست';
    END IF;

    v_new_status := 'approved';

  ELSIF p_action = 'return_by_consultant' THEN

    IF v_role <> 'consultant' THEN
      RAISE EXCEPTION 'فقط مشاور می‌تواند دوره را برگشت دهد';
    END IF;

    IF NOT EXISTS (
      SELECT 1
      FROM public.consultant_company_assignments cca
      WHERE cca.company_id = v_period.company_id
        AND cca.consultant_user_id = auth.uid()
        AND cca.is_active = true
    ) THEN
      RAISE EXCEPTION 'مشاور به این شرکت دسترسی ندارد';
    END IF;

    IF v_period.status <> 'submitted_to_consultant' THEN
      RAISE EXCEPTION 'وضعیت دوره برای برگشت معتبر نیست';
    END IF;

    v_new_status := 'open';

  -- ==========================================================
  -- CLOSE
  -- ==========================================================

  ELSIF p_action = 'close' THEN

    IF v_role NOT IN (
      'owner',
      'company_admin',
      'consultant'
    ) THEN
      RAISE EXCEPTION 'مجوز بستن دوره را ندارید';
    END IF;

    IF v_role = 'consultant' THEN
      IF NOT EXISTS (
        SELECT 1
        FROM public.consultant_company_assignments cca
        WHERE cca.company_id = v_period.company_id
          AND cca.consultant_user_id = auth.uid()
          AND cca.is_active = true
      ) THEN
        RAISE EXCEPTION 'مشاور به این شرکت دسترسی ندارد';
      END IF;
    END IF;

    IF v_period.status <> 'approved' THEN
      RAISE EXCEPTION 'فقط دوره تأییدشده قابل بستن است';
    END IF;

    v_new_status := 'closed';

  -- ==========================================================
  -- REOPEN
  -- ==========================================================

  ELSIF p_action = 'reopen' THEN

    IF v_role NOT IN (
      'owner',
      'company_admin'
    ) THEN
      RAISE EXCEPTION 'مجوز بازگشایی دوره را ندارید';
    END IF;

    IF v_period.status <> 'closed' THEN
      RAISE EXCEPTION 'فقط دوره بسته‌شده قابل بازگشایی است';
    END IF;

    v_new_status := 'open';

  ELSE
    RAISE EXCEPTION 'عملیات پرداختنی نامعتبر است';
  END IF;

  UPDATE public.payable_fiscal_periods
  SET
    status = v_new_status,
    updated_at = now()
  WHERE id = p_period_id
  RETURNING *
  INTO v_period;

  INSERT INTO public.payable_fiscal_period_workflow (
    period_id,
    company_id,
    from_status,
    to_status,
    acted_by,
    note
  )
  VALUES (
    v_period.id,
    v_period.company_id,
    CASE
      WHEN v_new_status = 'open'
        AND p_action IN (
          'return_to_accountant',
          'return_by_consultant',
          'reopen'
        )
      THEN
        CASE
          WHEN p_action = 'reopen'
            THEN 'closed'
          WHEN p_action = 'return_to_accountant'
            THEN 'submitted_to_company_admin'
          WHEN p_action = 'return_by_consultant'
            THEN 'submitted_to_consultant'
        END
      ELSE
        CASE
          WHEN p_action = 'submit_to_company_admin'
            THEN 'open'
          WHEN p_action = 'approve_and_send_to_consultant'
            THEN 'submitted_to_company_admin'
          WHEN p_action = 'approve_by_consultant'
            THEN 'submitted_to_consultant'
          WHEN p_action = 'close'
            THEN 'approved'
          ELSE v_period.status
        END
    END,
    v_new_status,
    auth.uid(),
    p_note
  );

  RETURN v_period;
END;
$function$;

-- اعلان با شناسهٔ دوره و مرحلهٔ مربوط به نقش کاربر، از تاریخچهٔ موجود خوانده می‌شود.
alter table public.workspace_preferences add column read_notification_ids uuid[] not null default array[]::uuid[]
  check (cardinality(read_notification_ids)<=50);

create function tarazyar_reports.activity_for_current_user()
returns table(id uuid,period_id uuid,company_id uuid,company_name text,module text,kind text,period_year integer,period_month integer,note text,created_at timestamptz)
language sql stable security definer set search_path='' as $activity$
  with actor as materialized (
    select u.role from public.users u where u.id=(select auth.uid()) and u.is_active
  ), relevant_companies as materialized (
    select c.id,c.name,a.role from public.companies c cross join actor a
    where (a.role in ('owner','consultant','company_admin','accountant') and public.user_can_access_company(c.id))
       or (a.role='hr' and c.id=((select tarazyar_reports.current_hr_company())->>'id')::uuid)
       or (a.role='institution_reviewer' and c.id=(select tarazyar_reports.current_reviewer_company()))
  ), events as (
    select w.id,w.period_id,w.company_id,c.name,'banking'::text as module,
      w.from_status,w.to_status,w.acted_by,w.note,w.created_at,c.role,
      p.year as year,p.month as month
    from relevant_companies c join public.cash_fiscal_period_workflow w on w.company_id=c.id
    join public.cash_fiscal_periods p on p.id=w.period_id and p.company_id=c.id
    where w.created_at>=now()-interval '90 days'
    union all
    select w.id,w.period_id,w.company_id,c.name,'payroll'::text as module,
      w.from_status,w.to_status,w.acted_by,w.note,w.created_at,c.role,
      p.period_year as year,p.period_month as month
    from relevant_companies c join public.payroll_period_workflow w on w.company_id=c.id
    join public.payroll_periods p on p.id=w.period_id and p.company_id=c.id
    where w.created_at>=now()-interval '90 days'
    union all
    select w.id,w.period_id,w.company_id,c.name,'income'::text as module,
      w.from_status,w.to_status,w.acted_by,w.note,w.created_at,c.role,
      p.year as year,p.month as month
    from relevant_companies c join public.income_fiscal_period_workflow w on w.company_id=c.id
    join public.income_fiscal_periods p on p.id=w.period_id and p.company_id=c.id
    where w.created_at>=now()-interval '90 days'
    union all
    select w.id,w.period_id,w.company_id,c.name,'expense'::text as module,
      w.from_status,w.to_status,w.acted_by,w.note,w.created_at,c.role,
      p.year as year,p.month as month
    from relevant_companies c join public.expense_fiscal_period_workflow w on w.company_id=c.id
    join public.expense_fiscal_periods p on p.id=w.period_id and p.company_id=c.id
    where w.created_at>=now()-interval '90 days'
    union all
    select w.id,w.period_id,w.company_id,c.name,'receivables'::text as module,
      w.from_status,w.to_status,w.acted_by,w.note,w.created_at,c.role,
      p.year as year,p.month as month
    from relevant_companies c join public.income_receivable_period_workflow w on w.company_id=c.id
    join public.income_receivable_fiscal_periods p on p.id=w.period_id and p.company_id=c.id
    where w.created_at>=now()-interval '90 days'
    union all
    select w.id,w.period_id,w.company_id,c.name,'payables'::text as module,
      w.from_status,w.to_status,w.acted_by,w.note,w.created_at,c.role,
      p.year as year,p.month as month
    from relevant_companies c join public.payable_fiscal_period_workflow w on w.company_id=c.id
    join public.payable_fiscal_periods p on p.id=w.period_id and p.company_id=c.id
    where w.created_at>=now()-interval '90 days'
  ), typed as (
    select w.*,case
      when w.to_status=w.from_status and w.to_status in ('submitted_to_consultant','pending_consultant')
        and exists(select 1 from public.users u where u.id=w.acted_by and u.role='institution_reviewer')
        then 'initial_approved'
      when w.to_status in ('submitted_to_company_admin','pending_ceo') then 'manager_pending'
      when w.to_status in ('submitted_to_consultant','pending_consultant') and w.from_status is distinct from w.to_status then 'review_pending'
      when w.to_status in ('approved','consultant_approved') then 'approved'
      when w.to_status in ('open','draft') and w.from_status in (
        'submitted_to_company_admin','submitted_to_consultant','pending_ceo','pending_consultant','ceo_approved'
      ) then 'returned'
      when w.to_status='ceo_approved' then 'manager_approved'
      when w.to_status='closed' then 'closed'
      when w.to_status='paid' then 'paid'
      else null end as event_kind
    from events w where w.role='owner' or w.acted_by is distinct from (select auth.uid())
  ), scoped as (
    select w.*,exists(select 1 from tarazyar_reports.reviewer_company m
      join public.users u on u.id=m.user_id and u.is_active and u.role='institution_reviewer'
      where m.company_id=w.company_id) as has_reviewer
    from typed w where w.event_kind is not null
  )
  select w.id,w.period_id,w.company_id,w.name,w.module,
    case when w.event_kind='review_pending' and w.has_reviewer then 'institution_pending' else w.event_kind end,
    w.year,w.month,left(nullif(btrim(w.note),''),500),w.created_at
  from scoped w where
    w.role='owner'
    or (w.role='accountant' and w.event_kind in ('returned','approved','closed','paid','manager_approved'))
    or (w.role='hr' and w.module='payroll' and w.event_kind in ('returned','approved','paid','manager_approved'))
    or (w.role='company_admin' and w.event_kind in ('manager_pending','returned','approved','initial_approved'))
    or (w.role='consultant' and (w.event_kind='initial_approved' or
      (w.event_kind='review_pending' and not w.has_reviewer)))
    or (w.role='institution_reviewer' and w.event_kind='review_pending')
  order by w.created_at desc,w.id desc limit 50;
$activity$;
revoke all on function tarazyar_reports.activity_for_current_user() from public, anon, service_role;
grant execute on function tarazyar_reports.activity_for_current_user() to authenticated;

create function public.get_workspace_activity()
returns table(id uuid,period_id uuid,company_id uuid,company_name text,module text,kind text,period_year integer,period_month integer,note text,created_at timestamptz)
language sql stable security invoker set search_path='' as $activity$
  select * from tarazyar_reports.activity_for_current_user();
$activity$;
revoke all on function public.get_workspace_activity() from public, anon, service_role;
grant execute on function public.get_workspace_activity() to authenticated;

create function tarazyar_reports.read_activity_item(p_id uuid)
returns void language plpgsql security definer set search_path='' as $activity$
begin
  if auth.uid() is null or not exists(select 1 from tarazyar_reports.activity_for_current_user() a where a.id=p_id) then
    raise exception 'اعلان برای این حساب در دسترس نیست.' using errcode='42501';
  end if;
  insert into public.workspace_preferences as prefs(user_id,read_notification_ids)
    values (auth.uid(),array[p_id])
  on conflict (user_id) do update set read_notification_ids=
    (array_prepend(p_id,array_remove(prefs.read_notification_ids,p_id)))[1:50];
end;
$activity$;
revoke all on function tarazyar_reports.read_activity_item(uuid) from public, anon, service_role;
grant execute on function tarazyar_reports.read_activity_item(uuid) to authenticated;

create function public.read_workspace_activity_item(p_id uuid)
returns void language sql security invoker set search_path='' as $activity$
  select tarazyar_reports.read_activity_item(p_id);
$activity$;
revoke all on function public.read_workspace_activity_item(uuid) from public, anon, service_role;
grant execute on function public.read_workspace_activity_item(uuid) to authenticated;
