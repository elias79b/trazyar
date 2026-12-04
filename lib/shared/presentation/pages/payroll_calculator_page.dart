import 'package:tarazyar/shared/presentation/widgets/rial_input.dart';
import 'package:flutter/material.dart';
import 'package:tarazyar/shared/domain/payroll_reference.dart';
import 'workspace_account_page.dart';

class PayrollCalculatorPage extends StatefulWidget {
  const PayrollCalculatorPage({super.key});
  @override
  State<PayrollCalculatorPage> createState() => _PayrollCalculatorPageState();
}

enum _PayrollSheet {
  monthly('حقوق و مزایای ماهانه'),
  annual('مزایای پایان سال'),
  settlement('حکم و پایان خدمت');

  const _PayrollSheet(this.label);
  final String label;
}

class _PayrollCalculatorPageState extends State<PayrollCalculatorPage> {
  final _form = GlobalKey<FormState>();
  final _inputs = <String, TextEditingController>{};
  var _sheet = _PayrollSheet.monthly;
  var _married = false;
  var _descriptions = false;
  List<ReferenceAmount> _results = const [];

  TextEditingController _input(String key, String initial) =>
      _inputs.putIfAbsent(key, () => _moneyInputs.contains(key)
          ? RialEditingController(text: initial)
          : TextEditingController(text: initial));

  @override
  void dispose() {
    for (final input in _inputs.values) {
      input.dispose();
    }
    super.dispose();
  }

  static const _moneyInputs = {'wage', 'seniority', 'benefits', 'marriage', 'housing', 'settlementHousing', 'food'};

  static num? _parse(String text) {
    var value = text
        .trim()
        .replaceAll(RegExp(r'[,٬\s]'), '')
        .replaceAll('٫', '.');
    for (var i = 0; i < 10; i++) {
      value = value
          .replaceAll('۰۱۲۳۴۵۶۷۸۹'[i], '$i')
          .replaceAll('٠١٢٣٤٥٦٧٨٩'[i], '$i');
    }
    final result = num.tryParse(value);
    return result != null && result.isFinite ? result : null;
  }

  void _calculate() {
    if (!_form.currentState!.validate()) return;
    num read(String key) => _parse(_inputs[key]?.text ?? '') ?? 0;
    final dailyWage = read('wage');
    final seniority = read('seniority');
    final children = read('children').toInt();
    final workDays = read('yearWorkDays').toInt();
    final jobBenefits = read('benefits');
    final leave = read('leave');
    final marriage = read('marriage');
    final housing = read(
      _sheet == _PayrollSheet.settlement ? 'settlementHousing' : 'housing',
    );
    final food = read('food');
    setState(() {
      _results = switch (_sheet) {
        _PayrollSheet.monthly => PayrollReference.monthly(
          dailyWage: dailyWage,
          dailySeniority: seniority,
          workDays: read('monthWorkDays').toInt(),
          overtimeHours: read('overtime'),
          nightHours: read('night'),
          fridayHours: read('friday'),
          children: children,
          missionDays: read('mission').toInt(),
          married: _married,
          monthDays: _descriptions ? read('monthDays').toInt() : 31,
          useDescriptions: _descriptions,
        ),
        _PayrollSheet.annual => PayrollReference.annual(
          dailyWage: dailyWage,
          dailySeniority: seniority,
          workDays: workDays,
          children: children,
          jobBenefits: jobBenefits,
          unusedLeave: leave,
          marriage: marriage,
          housing: housing,
          food: food,
          useDescriptions: _descriptions,
        ),
        _PayrollSheet.settlement => PayrollReference.settlement(
          dailyWage: dailyWage,
          dailySeniority: seniority,
          workDays: workDays,
          children: children,
          jobBenefits: jobBenefits,
          unusedLeave: leave,
          marriage: marriage,
          housing: housing,
          food: food,
        ),
      };
    });
  }

  @override
  Widget build(BuildContext context) => WorkspaceAccountPage(
    location: '/payroll-calculator',
    title: 'محاسبه طبق اکسل',
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1050),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'پیش‌نمایش حقوق و دستمزد',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                const Text(
                  'مبالغ به ریال و بر اساس فایل «حقوق و دستمزد نهایی» هستند. محاسبه در اطلاعات مالی ثبت نمی‌شود.',
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DropdownButtonFormField<_PayrollSheet>(
                            value: _sheet,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'تب مرجع',
                            ),
                            items: [
                              for (final sheet in _PayrollSheet.values)
                                DropdownMenuItem(
                                  value: sheet,
                                  child: Text(sheet.label),
                                ),
                            ],
                            onChanged:
                                (sheet) => setState(() {
                                  _sheet = sheet ?? _sheet;
                                  _descriptions = false;
                                  _results = const [];
                                }),
                          ),
                          if (_sheet != _PayrollSheet.settlement) ...[
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'محاسبه بر اساس توضیحات ردیف‌ها',
                              ),
                              subtitle: Text(
                                _sheet == _PayrollSheet.monthly
                                    ? 'فرمول سلول‌ها ماه را ۳۱ روز می‌گیرد و برای مأموریت به جمعه‌کاری ارجاع می‌دهد. شرط تأهل نیز در سلول لحاظ نشده است.'
                                    : 'پرانتزبندی سنوات و پایهٔ عیدی در سلول‌ها با توضیح ردیف‌ها تفاوت دارد.',
                              ),
                              value: _descriptions,
                              onChanged:
                                  (value) => setState(() {
                                    _descriptions = value;
                                    _results = const [];
                                  }),
                            ),
                          ],
                          const SizedBox(height: 16),
                          LayoutBuilder(
                            builder: (context, size) {
                              final columns =
                                  size.maxWidth >= 740
                                      ? 3
                                      : size.maxWidth >= 480
                                      ? 2
                                      : 1;
                              final width =
                                  (size.maxWidth - 12 * (columns - 1)) /
                                  columns;
                              Widget field(
                                String key,
                                String label, {
                                String initial = '0',
                                num min = 0,
                                num max = 1000000000000,
                                bool integer = false,
                              }) {
                                return SizedBox(
                                  width: width,
                                  child: TextFormField(
                                    key: ValueKey(key),
                                    controller: _input(key, initial),
                                    inputFormatters: _moneyInputs.contains(key)
                                        ? const [RialInputFormatter()]
                                        : null,
                                    textDirection: TextDirection.ltr,
                                    keyboardType:
                                        TextInputType.numberWithOptions(
                                          decimal: !integer,
                                        ),
                                    decoration: InputDecoration(
                                      labelText: label,
                                    ),
                                    onChanged: (_) {
                                      if (_results.isNotEmpty)
                                        setState(() => _results = const []);
                                    },
                                    validator: (value) {
                                      final n = _parse(value ?? '');
                                      if (n == null ||
                                          n < min ||
                                          n > max ||
                                          (integer && n != n.round())) {
                                        return 'مقدار معتبر وارد کنید.';
                                      }
                                      if (key == 'monthWorkDays' &&
                                          _descriptions &&
                                          n >
                                              (_parse(
                                                    _inputs['monthDays']
                                                            ?.text ??
                                                        '31',
                                                  ) ??
                                                  31)) {
                                        return 'بیشتر از روزهای ماه است.';
                                      }
                                      return null;
                                    },
                                  ),
                                );
                              }

                              return Wrap(
                                spacing: 12,
                                runSpacing: 12,
                                children: [
                                  field(
                                    'wage',
                                    'دستمزد روزانه',
                                    initial: '',
                                    min: 1,
                                  ),
                                  field('seniority', 'پایه سنوات روزانه'),
                                  field(
                                    'children',
                                    'تعداد فرزند',
                                    integer: true,
                                    max: 100,
                                  ),
                                  if (_sheet == _PayrollSheet.monthly) ...[
                                    field(
                                      'monthWorkDays',
                                      'روزهای کارکرد ماه',
                                      initial: '30',
                                      integer: true,
                                      max: 31,
                                    ),
                                    field(
                                      'overtime',
                                      'ساعت اضافه‌کاری',
                                      max: 190,
                                    ),
                                    field('night', 'ساعت شب‌کاری', max: 190),
                                    field('friday', 'ساعت جمعه‌کاری', max: 190),
                                    if (_descriptions) ...[
                                      field(
                                        'monthDays',
                                        'روزهای تقویمی ماه',
                                        initial: '31',
                                        integer: true,
                                        min: 29,
                                        max: 31,
                                      ),
                                      field(
                                        'mission',
                                        'روزهای مأموریت',
                                        integer: true,
                                        max: 31,
                                      ),
                                      SizedBox(
                                        width: width,
                                        child: SwitchListTile(
                                          title: const Text('متأهل'),
                                          value: _married,
                                          onChanged:
                                              (value) => setState(() {
                                                _married = value;
                                                _results = const [];
                                              }),
                                        ),
                                      ),
                                    ],
                                  ] else ...[
                                    field(
                                      'yearWorkDays',
                                      'روزهای کارکرد سال',
                                      initial: '365',
                                      integer: true,
                                      max: 365,
                                    ),
                                    field('benefits', 'مزایای به تبع شغل'),
                                    field(
                                      'leave',
                                      'روزهای مانده مرخصی',
                                      max: 9,
                                    ),
                                    field('marriage', 'حق تأهل', initial: '0'),
                                    field(
                                      _sheet == _PayrollSheet.settlement
                                          ? 'settlementHousing'
                                          : 'housing',
                                      'حق مسکن',
                                      initial:
                                          _sheet == _PayrollSheet.settlement
                                              ? '30000000'
                                              : '9000000',
                                    ),
                                    field('food', 'حق بن', initial: '22000000'),
                                  ],
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 16),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: FilledButton.icon(
                              onPressed: _calculate,
                              icon: const Icon(Icons.calculate_outlined),
                              label: const Text('محاسبه'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_results.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Card(
                    child: Column(
                      children: [
                        for (final (index, row) in _results.indexed) ...[
                          ListTile(
                            title: Text(row.label),
                            subtitle: Text(
                              row.cell,
                              textDirection: TextDirection.ltr,
                              textAlign: TextAlign.right,
                            ),
                            trailing: Text(
                              _amount(row.value),
                              textDirection: TextDirection.ltr,
                            ),
                          ),
                          if (index < _results.length - 1)
                            const Divider(height: 1),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );

  static String _amount(num value) => value
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'\.00$'), '')
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '٬');
}
