-- مشخصات فایل مرجع پرسنل در همان ردیف کارمند و بدون نگهداری فایل ذخیره می‌شوند.
alter table public.employees
  add column identity_number text,
  add column father_name text,
  add column birth_date date,
  add column birth_place text,
  add column marital_status text check (marital_status in ('single','married')),
  add column child_count smallint check (child_count between 0 and 99),
  add column cost_center_id uuid,
  add column duties text,
  add column guarantee_status text,
  add column guarantee_type text,
  add column guarantee_amount numeric(16,0) check (guarantee_amount >= 0),
  add column guarantee_notes text,
  add constraint employees_company_cost_center_fk
    foreign key (company_id, cost_center_id) references public.cost_centers(company_id, id);

create index employees_company_cost_center_idx on public.employees(company_id, cost_center_id)
  where cost_center_id is not null;
create unique index employees_company_national_id_idx on public.employees (
  company_id,
  translate(btrim(national_id), '۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩', '01234567890123456789')
) where translate(btrim(national_id), '۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩', '01234567890123456789') ~ '^[0-9]{10}$';

-- سیاست‌های محدودکننده مستقل از سیاست‌های مجازکننده عمل می‌کنند.
-- ویرایش فقط در دوره باز و با سرفصل همان شرکت مجاز است.
do $policies$
declare
  m text;
  recognition_table text;
  same_company_period text;
  same_company_category text;
begin
  foreach m in array array['income','expense'] loop
    recognition_table := m || '_recognitions';
    same_company_period := format(
      'exists (select 1 from public.%I p where p.id = %I.fiscal_period_id and p.company_id = %I.company_id and p.status = ''open'')',
      m || '_fiscal_periods', recognition_table, recognition_table
    );
    same_company_category := format(
      'exists (select 1 from public.%I c where c.id = %I.category_id and c.company_id = %I.company_id)',
      m || '_categories', recognition_table, recognition_table
    );
    execute format('create policy matching_open_period_insert on public.%I as restrictive for insert to authenticated with check (%s and %s and created_by = (select auth.uid()))',
        recognition_table, same_company_period, same_company_category);
    execute format('create policy matching_open_period_update on public.%I as restrictive for update to authenticated using (%s) with check (%s and %s)',
        recognition_table, same_company_period, same_company_period, same_company_category);
    execute format('create policy matching_open_period_delete on public.%I as restrictive for delete to authenticated using (%s)',
        recognition_table, same_company_period);
  end loop;
end;
$policies$;

drop policy income_recognitions_insert_created_by on public.income_recognitions;

create function public.import_accounting_recognitions(
  p_module text, p_period_id uuid, p_values jsonb
) returns integer
language plpgsql
security invoker
set search_path = ''
as $import$
declare
  actor uuid := auth.uid();
  company uuid;
  period_status text;
  row_count integer;
  valid_rows integer;
begin
  if actor is null then
    raise exception using errcode = '42501', message = 'Active company accountant required';
  end if;
  if p_module is null or p_module not in ('income','expense')
    or jsonb_typeof(p_values) is distinct from 'array' then
    raise exception using errcode = '22023', message = 'Invalid import type';
  end if;
  row_count := jsonb_array_length(p_values);
  if row_count not between 1 and 200 or octet_length(p_values::text) > 524288 then
    raise exception using errcode = '22023', message = 'Invalid import size';
  end if;

  -- قفل دوره تا پایان تراکنش مانع هم‌زمانی ورود فایل و ارسال دوره می‌شود.
  execute format('select p.company_id, p.status from public.%I p
    where p.id = $1 and exists (
      select 1 from public.company_users cu
      where cu.company_id = p.company_id and cu.user_id = $2
        and cu.role = ''accountant'' and cu.is_active
    ) for update of p', p_module || '_fiscal_periods')
  into company, period_status using p_period_id, actor;
  if company is null or period_status <> 'open' then
    raise exception using errcode = '42501', message = 'Open assigned accounting period required';
  end if;

  execute format('select count(distinct r.category_id)
    from jsonb_to_recordset($1) as r(category_id uuid, amount numeric, description text)
    join public.%I c on c.id = r.category_id and c.company_id = $2 and c.is_active
    where r.amount between 0 and 9007199254740991 and r.amount = trunc(r.amount)
      and coalesce(char_length(r.description),0) <= 2000', p_module || '_categories')
  into valid_rows using p_values, company;
  if valid_rows <> row_count then
    raise exception using errcode = '22023', message = 'Invalid or duplicate accounting row';
  end if;

  execute format('insert into public.%I (
    company_id, fiscal_period_id, category_id, amount, description, created_by
  ) select $1, $2, r.category_id, r.amount, r.description, $3
    from jsonb_to_recordset($4) as r(category_id uuid, amount numeric, description text)
  on conflict (fiscal_period_id, category_id) do update
    set amount = excluded.amount, description = excluded.description, updated_at = now()',
    p_module || '_recognitions') using company, p_period_id, actor, p_values;
  return row_count;
end;
$import$;
revoke all on function public.import_accounting_recognitions(text, uuid, jsonb) from public, anon, service_role;
grant execute on function public.import_accounting_recognitions(text, uuid, jsonb) to authenticated;
