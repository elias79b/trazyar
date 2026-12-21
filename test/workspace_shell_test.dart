import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarazyar/core/theme/app_theme.dart';
import 'package:tarazyar/shared/application/workspace_providers.dart';
import 'package:tarazyar/shared/presentation/widgets/workspace_navigation.dart';
import 'package:tarazyar/shared/presentation/widgets/workspace_shell.dart';

void main() {
  test('گزارش درآمد در زیرمنوی درآمد حسابدار قرار دارد', () {
    final income = WorkspaceNavigation.accountant.links.singleWhere(
      (link) => link.path == '/accountant/income',
    );
    expect(
      income.children.map((link) => link.path),
      contains('/accountant/income/reports'),
    );
  });

  testWidgets('منوی مالک و اعلان در عرض ۳۲۰ پیکسل کار می‌کنند', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder:
              (_, _) => const WorkspaceShell(
                navigation: WorkspaceNavigation.owner,
                location: '/owner',
                title: 'داشبورد مدیریت ترازیار',
                body: Center(child: Text('صفحهٔ آزمایشی')),
              ),
        ),
        GoRoute(
          path: '/notifications',
          builder: (_, _) => const Scaffold(body: Text('مرکز اعلان‌ها')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspacePreferencesProvider.overrideWith(
            (ref) => const WorkspacePreferences(),
          ),
          workspaceNotificationsProvider.overrideWith(
            (ref) => [
              WorkspaceNotification(
                id: 'event',
                companyId: 'company',
                company: 'شرکت آزمایشی',
                module: 'income',
                status: 'approved',
                createdAt: DateTime.utc(2026, 11, 30),
              ),
            ],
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
    await tester.tap(find.byTooltip('باز کردن ناوبری'));
    await tester.pumpAndSettle();
    expect(find.text('تنظیمات سامانه'), findsOneWidget);
    await tester.tapAt(const Offset(4, 420));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('1 اعلان خوانده‌نشده'));
    await tester.pumpAndSettle();
    expect(find.text('مرکز اعلان‌ها'), findsOneWidget);
  });

  test('تنظیمات سامانه فقط در ناوبری مالک نمایش داده می‌شود', () {
    for (final (role, allowed) in [
      ('owner', true),
      ('accountant', false),
      ('consultant', false),
      ('company_admin', false),
    ]) {
      final navigation = WorkspaceNavigation.forRole(role)!;
      expect(
        navigation.links.any((item) => item.path == '/owner/settings'),
        allowed,
      );
    }
  });
}
