import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final companyAdminCompanyIdProvider = FutureProvider.autoDispose<String>((
  ref,
) async {
  final client = Supabase.instance.client;
  final user = client.auth.currentUser;
  if (user == null) throw StateError('کاربر وارد سیستم نشده است.');

  final membership =
      await client
          .from('company_users')
          .select('company_id')
          .eq('user_id', user.id)
          .eq('role', 'company_admin')
          .eq('is_active', true)
          .maybeSingle();
  final companyId = membership?['company_id']?.toString();
  if (companyId == null || companyId.isEmpty) {
    throw StateError('شرکت فعالی برای این مدیرعامل پیدا نشد.');
  }
  return companyId;
});
