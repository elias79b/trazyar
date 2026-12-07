-- ریز اسناد برای مشاور و مدیرعامل خواندنی است. فرایند تصمیم دوره از RPCهای خودش عبور می‌کند.
do $$
declare
  ledger text;
  can_write text := 'coalesce((select u.role not in (''consultant'', ''company_admin'')
    from public.users u where u.id = (select auth.uid())), false)';
begin
  foreach ledger in array array[
    'bank_account_periods', 'cash_box_periods', 'petty_cash_periods',
    'income_recognitions', 'income_receivables', 'expense_recognitions',
    'payables', 'payroll_records', 'payroll_cost_center_records'
  ]
  loop
    execute format('create policy financial_reviewers_no_insert on public.%I as restrictive for insert to authenticated with check (%s)', ledger, can_write);
    execute format('create policy financial_reviewers_no_update on public.%I as restrictive for update to authenticated using (%s) with check (%s)', ledger, can_write, can_write);
    execute format('create policy financial_reviewers_no_delete on public.%I as restrictive for delete to authenticated using (%s)', ledger, can_write);
  end loop;
end;
$$;

-- تصمیم در سطح دوره ثبت می‌شود تا مشاور وضعیت تک‌سند را جداگانه عوض نکند.
revoke execute on function public.process_income_receivable(uuid, text, text)
  from public, anon, authenticated;

create or replace function public.confirm_legacy_payroll_unit_net(p_unit_id uuid, p_net numeric)
returns void language plpgsql security definer set search_path = '' as $$
declare
  actor uuid := auth.uid();
  period public.payroll_periods;
begin
  if actor is null or not exists (
    select 1 from public.users u where u.id=actor and u.is_active and u.role = 'owner'
  ) then raise exception using errcode = '42501', message = 'تأیید خالص سابقه در اختیار مالک سامانه است.'; end if;
  if p_net is null or p_net not between 0 and 90071992547409 or p_net <> round(p_net,2) then
    raise exception 'خالص پرداختی معتبر نیست.';
  end if;
  select p.* into period from public.payroll_cost_center_records u join public.payroll_periods p
    on p.id=u.payroll_period_id and p.company_id=u.company_id
  where u.id=p_unit_id and public.user_can_access_company(p.company_id)
    and p.status in ('consultant_approved','paid') for update of p;
  if not found then raise exception using errcode='42501', message='سابقهٔ قطعی در این شرکت در دسترس نیست.'; end if;
  update public.payroll_cost_center_records
  set net_paid_amount=p_net, net_confirmed_by=actor, net_confirmed_at=now()
  where id=p_unit_id and company_id=period.company_id and net_paid_amount is null;
  if not found then raise exception 'خالص این سابقه قبلاً تأیید شده است.'; end if;
  perform tarazyar_reports.sync_open_payroll_expense(period.company_id, period.period_year, period.period_month);
end;
$$;
