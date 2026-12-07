import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final workspaceClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

final workspaceAuthProvider = StreamProvider.autoDispose<AuthState>(
  (ref) => ref.watch(workspaceClientProvider).auth.onAuthStateChange,
);

final workspaceAccountProvider = FutureProvider.autoDispose<WorkspaceAccount?>((
  ref,
) async {
  ref.watch(workspaceAuthProvider);
  final client = ref.watch(workspaceClientProvider);
  final user = client.auth.currentUser;
  if (user == null) return null;
  final row =
      await client
          .from('users')
          .select('full_name, email, mobile, role')
          .eq('id', user.id)
          .eq('is_active', true)
          .maybeSingle();
  if (row == null) return null;
  return WorkspaceAccount(
    id: user.id,
    name: row['full_name'] as String? ?? '',
    email: row['email'] as String? ?? user.email ?? '',
    mobile: row['mobile'] as String? ?? '',
    role: row['role'] as String,
  );
});

final workspacePreferencesProvider = FutureProvider.autoDispose<
  WorkspacePreferences
>((ref) async {
  ref.watch(workspaceAuthProvider);
  final client = ref.watch(workspaceClientProvider);
  final id = client.auth.currentUser?.id;
  if (id == null) return const WorkspacePreferences();
  final row =
      await client
          .from('workspace_preferences')
          .select(
            'notifications_read_at, show_notification_badge, read_notification_ids',
          )
          .eq('user_id', id)
          .maybeSingle();
  return WorkspacePreferences(
    readAt: DateTime.tryParse(row?['notifications_read_at'] as String? ?? ''),
    showBadge: row?['show_notification_badge'] as bool? ?? true,
    readIds:
        (row?['read_notification_ids'] as List?)?.cast<String>().toSet() ??
        const {},
  );
});

final workspaceNotificationsProvider =
    FutureProvider.autoDispose<List<WorkspaceNotification>>((ref) async {
      ref.watch(workspaceAuthProvider);
      final client = ref.watch(workspaceClientProvider);
      if (client.auth.currentUser == null) return [];
      final timer = Timer.periodic(
        const Duration(minutes: 2),
        (_) => ref.invalidateSelf(),
      );
      ref.onDispose(timer.cancel);
      final rows = await client.rpc<List<dynamic>>('get_workspace_activity');
      return rows
          .map(
            (row) => WorkspaceNotification.fromJson(
              Map<String, dynamic>.from(row as Map),
            ),
          )
          .toList(growable: false);
    });

class WorkspaceAccount {
  const WorkspaceAccount({
    required this.id,
    required this.name,
    required this.email,
    required this.mobile,
    required this.role,
  });

  final String id;
  final String name;
  final String email;
  final String mobile;
  final String role;

  bool get reviewsFinancialPeriods =>
      role == 'consultant' || role == 'company_admin';
}

class WorkspacePreferences {
  const WorkspacePreferences({
    this.readAt,
    this.showBadge = true,
    this.readIds = const {},
  });
  final DateTime? readAt;
  final bool showBadge;
  final Set<String> readIds;
}

class WorkspaceNotification {
  const WorkspaceNotification({
    required this.id,
    required this.companyId,
    required this.company,
    required this.module,
    required this.status,
    required this.createdAt,
    this.periodId,
    this.periodYear,
    this.periodMonth,
    this.note,
  });
  final String id;
  final String companyId;
  final String company;
  final String module;
  final String status;
  final DateTime createdAt;
  final String? periodId;
  final int? periodYear;
  final int? periodMonth;
  final String? note;

  bool isUnread(DateTime? readAt, [Set<String> readIds = const {}]) =>
      !readIds.contains(id) && (readAt == null || createdAt.isAfter(readAt));

  factory WorkspaceNotification.fromJson(Map<String, dynamic> row) =>
      WorkspaceNotification(
        id: row['id'] as String,
        companyId: row['company_id'] as String,
        company: row['company_name'] as String,
        module: row['module'] as String,
        status: (row['kind'] ?? row['status']) as String,
        createdAt: DateTime.parse(row['created_at'] as String),
        periodId: row['period_id'] as String?,
        periodYear: row['period_year'] as int?,
        periodMonth: row['period_month'] as int?,
        note: row['note'] as String?,
      );
}
