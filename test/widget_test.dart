import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tarazyar/authentication/presentation/pages/login_page.dart';

void main() {
  testWidgets('LoginPage renders', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: LoginPage())),
    );

    await tester.pumpAndSettle();

    expect(find.text('ورود به ترازیار'), findsOneWidget);
  });

  testWidgets('ورود در موبایل اعتبارسنجی را روی فرم نشان می‌دهد', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: LoginPage())),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('ورود'));
    await tester.tap(find.text('ورود'));
    await tester.pumpAndSettle();
    expect(find.text('ایمیل معتبر وارد کنید.'), findsOneWidget);
    expect(find.text('رمز عبور را وارد کنید.'), findsOneWidget);
  });
}
