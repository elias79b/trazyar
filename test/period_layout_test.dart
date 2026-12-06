import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarazyar/shared/presentation/widgets/finance_period_chart.dart';
import 'package:tarazyar/shared/presentation/widgets/period_cards_layout.dart';

void main() {
  test('محور داده‌های مثبت از صفر است و زیان واقعی را حفظ می‌کند', () {
    final positive = FinanceChartRange.of([12.50, 37.25, 45, double.nan]);
    expect(positive.minimum, 0);
    expect(positive.maximum, greaterThanOrEqualTo(45));
    expect(positive.interval, greaterThan(0));

    final mixed = FinanceChartRange.of([-1250.25, 400, 0]);
    expect(mixed.minimum, lessThanOrEqualTo(-1250.25));
    expect(mixed.maximum, greaterThanOrEqualTo(400));

    final zero = FinanceChartRange.of([0, double.infinity]);
    expect(zero.minimum, 0);
    expect(zero.maximum, greaterThan(0));
  });

  testWidgets('کارت‌ها در موبایل و با متن بزرگ فضای کافی دارند', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: PeriodCardsLayout(
                itemCount: 2,
                itemBuilder:
                    (_, index) => Card(
                      key: ValueKey(index),
                      child: Column(
                        children: [
                          Text(
                            'دورهٔ مالی ${index + 1} در انتظار تأیید مدیرعامل',
                          ),
                          const Text('آماده‌سازی و ارسال برای بررسی مشاور'),
                        ],
                      ),
                    ),
              ),
            ),
          ),
        ),
      ),
    );
    final first = tester.getRect(find.byKey(const ValueKey(0)));
    final second = tester.getRect(find.byKey(const ValueKey(1)));
    expect(second.top, greaterThan(first.bottom));
    expect(first.width, greaterThan(300));
    expect(tester.takeException(), isNull);
  });
}
