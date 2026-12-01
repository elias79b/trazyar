-- تابع‌های trigger از مسیر API فراخوانی نمی‌شوند و مسیر جست‌وجوی ثابت دارند.
revoke execute on function
  public.create_default_expense_categories_for_company(),
  public.prevent_cash_period_edit_after_approval(),
  public.prevent_payroll_period_edit_after_submission(),
  public.prevent_system_expense_category_delete(),
  public.prevent_system_income_category_delete(),
  public.validate_cash_bank_period_company(),
  public.validate_expense(),
  public.validate_expense_recognition_period()
from public, anon, authenticated;

alter function public.calculate_bank_period_closing() set search_path = '';
alter function public.calculate_cash_box_period_closing() set search_path = '';
alter function public.calculate_petty_cash_period_closing() set search_path = '';
alter function public.cash_bank_set_updated_at() set search_path = '';
alter function public.prevent_final_cash_period_edit() set search_path = '';
alter function public.set_consultant_assignment_updated_at() set search_path = '';
alter function public.set_expense_updated_at() set search_path = '';
alter function public.set_income_updated_at() set search_path = '';
alter function public.set_payable_updated_at() set search_path = '';
alter function public.set_updated_at() set search_path = '';
