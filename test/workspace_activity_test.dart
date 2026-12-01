import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarazyar/core/theme/app_theme.dart';
import 'package:tarazyar/shared/application/workspace_providers.dart';
import 'package:tarazyar/shared/presentation/pages/workspace_notifications_page.dart';

void main() {
  testWidgets(
    'اعلان دلیل برگشت و مسیر همان دوره را در عرض ۳۲۰ پیکسل نشان می‌دهد',
    (tester) async {
      tester.view.physicalSize = const Size(320, 750);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final event = WorkspaceNotification.fromJson({
        'id': 'returned',
        'company_id': 'test-company',
        'company_name': 'شرکت آزمایشی',
        'module': 'income',
        'kind': 'returned',
        'period_id': 'period-a',
        'period_year': 1405,
        'period_month': 9,
        'note': 'اسناد فروش تکمیل شود.',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const WorkspaceNotificationsPage(),
          ),
          GoRoute(
            path: '/accountant/income/recognition/:period',
            builder:
                (_, state) =>
                    Scaffold(body: Text(state.pathParameters['period']!)),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workspaceAccountProvider.overrideWith(
              (ref) => const WorkspaceAccount(
                id: 'test-user',
                name: 'حسابدار',
                email: 'accountant@example.invalid',
                mobile: '',
                role: 'accountant',
              ),
            ),
            workspaceNotificationsProvider.overrideWith((ref) => [event]),
            workspacePreferencesProvider.overrideWith(
              (ref) => const WorkspacePreferences(readIds: {'returned'}),
            ),
          ],
          child: MaterialApp.router(
            theme: TarazyarTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('اسناد فروش تکمیل شود.'), findsOneWidget);
      expect(find.byTooltip('علامت‌زدن به‌عنوان خوانده‌شده'), findsNothing);
      await tester.tap(find.text('مشاهدهٔ دوره'));
      await tester.pumpAndSettle();
      expect(find.text('period-a'), findsOneWidget);
    },
  );
}
