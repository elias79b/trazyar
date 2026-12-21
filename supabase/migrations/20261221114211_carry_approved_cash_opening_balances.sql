-- ماندهٔ تأییدشده فقط به ماه تقویمی بعد و همان حساب، صندوق یا تنخواه منتقل می‌شود.
create function tarazyar_private.seed_cash_opening_balances(target_period_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $carry$
declare
  target public.cash_fiscal_periods%rowtype;
  source_period_id uuid;
begin
  select * into target
  from public.cash_fiscal_periods
  where id = target_period_id and status = 'open'
  for update skip locked;
  if not found then return; end if;

  select id into source_period_id
  from public.cash_fiscal_periods
  where company_id = target.company_id
    and year = case when target.month = 1 then target.year - 1 else target.year end
    and month = case when target.month = 1 then 12 else target.month - 1 end
    and status = 'approved';
  if not found then return; end if;

  -- ثبت دستی موجود و گردش‌های واردشده با اجرای دوباره تغییر نمی‌کنند.
  insert into public.bank_account_periods
    (company_id, period_id, bank_account_id, opening_balance, closing_balance, ledger_balance, created_by)
  select target.company_id, target.id, row.bank_account_id,
         row.closing_balance, row.closing_balance, row.closing_balance, auth.uid()
  from public.bank_account_periods row
  where row.period_id = source_period_id and row.company_id = target.company_id
  on conflict (bank_account_id, period_id) do nothing;

  insert into public.cash_box_periods
    (company_id, period_id, cash_box_id, opening_balance, closing_balance, ledger_balance, created_by)
  select target.company_id, target.id, row.cash_box_id,
         row.closing_balance, row.closing_balance, row.closing_balance, auth.uid()
  from public.cash_box_periods row
  where row.period_id = source_period_id and row.company_id = target.company_id
  on conflict (cash_box_id, period_id) do nothing;

  insert into public.petty_cash_periods
    (company_id, period_id, petty_cash_id, opening_balance, closing_balance, ledger_balance, created_by)
  select target.company_id, target.id, row.petty_cash_id,
         row.closing_balance, row.closing_balance, row.closing_balance, auth.uid()
  from public.petty_cash_periods row
  where row.period_id = source_period_id and row.company_id = target.company_id
  on conflict (petty_cash_id, period_id) do nothing;
end;
$carry$;

revoke all on function tarazyar_private.seed_cash_opening_balances(uuid)
  from public, anon, authenticated, service_role;

create function tarazyar_private.carry_cash_opening_on_period_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $carry$
declare
  next_period_id uuid;
begin
  if tg_op = 'UPDATE' and old.status is not distinct from new.status then
    return new;
  end if;

  if new.status = 'open' then
    perform tarazyar_private.seed_cash_opening_balances(new.id);
  elsif new.status = 'approved' then
    select id into next_period_id
    from public.cash_fiscal_periods
    where company_id = new.company_id
      and year = case when new.month = 12 then new.year + 1 else new.year end
      and month = case when new.month = 12 then 1 else new.month + 1 end
      and status = 'open';
    if found then
      perform tarazyar_private.seed_cash_opening_balances(next_period_id);
    end if;
  end if;

  return new;
end;
$carry$;

revoke all on function tarazyar_private.carry_cash_opening_on_period_change()
  from public, anon, authenticated, service_role;

create trigger carry_cash_opening_on_period_change
after insert or update of status on public.cash_fiscal_periods
for each row execute function tarazyar_private.carry_cash_opening_on_period_change();

-- دوره‌های بازِ موجود نیز فقط هنگام نبود ثبت برای یک حساب تکمیل می‌شوند.
do $backfill$
declare
  period_id uuid;
begin
  for period_id in
    select target.id
    from public.cash_fiscal_periods target
    join public.cash_fiscal_periods source
      on source.company_id = target.company_id
      and source.year = case when target.month = 1 then target.year - 1 else target.year end
      and source.month = case when target.month = 1 then 12 else target.month - 1 end
    where target.status = 'open' and source.status = 'approved'
  loop
    perform tarazyar_private.seed_cash_opening_balances(period_id);
  end loop;
end;
$backfill$;
