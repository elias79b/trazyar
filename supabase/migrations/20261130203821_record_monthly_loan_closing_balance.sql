-- ماندهٔ پایان ماه مستقل از ماندهٔ جاری وام‌هاست و فقط یک عدد به هر دوره اضافه می‌کند.
alter table public.cash_fiscal_periods
  add column loan_closing_balance numeric(18,0)
    check (loan_closing_balance is null or loan_closing_balance >= 0);
create trigger cash_period_company_immutable before update of company_id on public.cash_fiscal_periods
for each row execute function tarazyar_private.prevent_company_reassignment();

create or replace function tarazyar_private.validate_cash_period_loan_closing()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if (tg_op='INSERT' and new.loan_closing_balance is null)
      or (tg_op='UPDATE' and new.loan_closing_balance is not distinct from old.loan_closing_balance) then
    return new;
  end if;
  if new.status <> 'open' or (tg_op='UPDATE' and old.status <> 'open')
      or not public.user_can_access_company(new.company_id)
      or not exists (select 1 from public.users u
        join public.company_users m on m.user_id=u.id and m.is_active and m.role='accountant'
        where u.id=auth.uid() and u.is_active and u.role='accountant' and m.company_id=new.company_id) then
    raise exception 'ثبت مانده تسهیلات فقط برای حسابدار شرکت در دوره باز مجاز است' using errcode='42501';
  end if;
  return new;
end;
$$;
create trigger cash_period_loan_closing_scope before insert or update of loan_closing_balance on public.cash_fiscal_periods
for each row execute function tarazyar_private.validate_cash_period_loan_closing();

create or replace function public.set_cash_period_loan_closing_balance(p_period_id uuid,p_amount numeric)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_amount is not null and (p_amount < 0 or trunc(p_amount) <> p_amount or p_amount >= 1000000000000000000) then
    raise exception 'مانده باید عدد صحیح ریالی و غیرمنفی باشد' using errcode='22023';
  end if;
  update public.cash_fiscal_periods
    set loan_closing_balance=p_amount,updated_at=now()
    where id=p_period_id and status='open' and public.user_can_access_company(company_id)
      and exists (select 1 from public.users u join public.company_users m on m.user_id=u.id
        where u.id=auth.uid() and u.is_active and u.role='accountant' and m.is_active
          and m.role='accountant' and m.company_id=cash_fiscal_periods.company_id);
  if not found then raise exception 'دورهٔ مالی باز قابل ویرایش پیدا نشد' using errcode='42501'; end if;
end;
$$;
revoke execute on function public.set_cash_period_loan_closing_balance(uuid,numeric) from public, anon;
grant execute on function public.set_cash_period_loan_closing_balance(uuid,numeric) to authenticated;
