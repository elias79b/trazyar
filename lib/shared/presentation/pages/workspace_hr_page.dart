import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shamsi_date/shamsi_date.dart';

import 'package:tarazyar/accountant/payroll/application/accountant_payroll_employees_provider.dart';
import '../../application/workspace_providers.dart';
import '../widgets/workspace_navigation.dart';
import '../widgets/workspace_shell.dart';

final _hrCompany = FutureProvider.autoDispose<({String id, String name})?>((
  ref,
) async {
  ref.watch(workspaceAuthProvider);
  final data = await ref
      .watch(workspaceClientProvider)
      .rpc<Map<String, dynamic>?>('get_my_hr_company');
  if (data == null) return null;
  return (id: data['id'] as String, name: data['name'] as String);
});

class HrCompanyPage extends ConsumerWidget {
  const HrCompanyPage({
    super.key,
    required this.path,
    required this.title,
    required this.page,
  });

  final String path;
  final String title;
  final Widget Function(String companyId) page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final company = ref.watch(_hrCompany);
    final assigned = company.valueOrNull;
    if (!company.isLoading && assigned != null) return page(assigned.id);
    return WorkspaceShell(
      navigation: WorkspaceNavigation.hr,
      location: path,
      title: title,
      body: Center(
        child:
            company.isLoading
                ? const CircularProgressIndicator()
                : company.hasError
                ? TextButton(
                  onPressed: () => ref.invalidate(_hrCompany),
                  child: const Text('بارگذاری دوباره شرکت'),
                )
                : const Text(
                  'شرکت فعالی برای حساب منابع انسانی تخصیص داده نشده است.',
                ),
      ),
    );
  }
}

class WorkspaceHrPage extends ConsumerWidget {
  const WorkspaceHrPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => HrCompanyPage(
    path: '/hr',
    title: 'منابع انسانی',
    page:
        (_) => WorkspaceShell(
          navigation: WorkspaceNavigation.hr,
          location: '/hr',
          title: 'منابع انسانی',
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                ref.watch(_hrCompany).valueOrNull?.name ?? '',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),
              for (final section in WorkspaceNavigation.hr.links.skip(1))
                Card(
                  child: ListTile(
                    leading: Icon(section.icon),
                    title: Text(section.label),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => context.go(section.path),
                  ),
                ),
            ],
          ),
        ),
  );
}

typedef _AttendanceKey = ({String company, String date});

final _attendanceProvider = FutureProvider.autoDispose
    .family<Map<String, _Attendance>, _AttendanceKey>((ref, key) async {
      final rows = await ref
          .watch(workspaceClientProvider)
          .from('employee_attendance')
          .select('employee_id,start_minute,end_minute,ends_next_day,note')
          .eq('company_id', key.company)
          .eq('work_date', key.date);
      return {
        for (final row in rows)
          row['employee_id'] as String: _Attendance(
            start: row['start_minute'] as int,
            end: row['end_minute'] as int?,
            nextDay: row['ends_next_day'] == true,
            note: row['note'] as String?,
          ),
      };
    });

class WorkspaceAttendancePage extends ConsumerStatefulWidget {
  const WorkspaceAttendancePage({super.key, required this.companyId});

  final String companyId;

  @override
  ConsumerState<WorkspaceAttendancePage> createState() =>
      _WorkspaceAttendancePageState();
}

class _WorkspaceAttendancePageState
    extends ConsumerState<WorkspaceAttendancePage> {
  Jalali _day = Jalali.now();
  String _search = '';

  _AttendanceKey get _query => (
    company: widget.companyId,
    date: _day.toDateTime().toIso8601String().substring(0, 10),
  );

  String get _dateLabel =>
      '${_day.formatter.yyyy}/${_day.formatter.mm}/${_day.formatter.dd}';

  Future<void> _selectDay() async {
    final selected = await showDialog<Jalali>(
      context: context,
      builder: (context) => _AttendanceDateDialog(value: _dateLabel),
    );
    if (selected == null || !mounted) return;
    setState(() => _day = selected);
  }

  Future<void> _record(
    AccountantPayrollEmployee employee,
    _Attendance? previous,
  ) async {
    final key = _query;
    final entry = await showDialog<_Attendance>(
      context: context,
      builder:
          (context) => _AttendanceEditor(
            employee: employee.fullName,
            previous: previous,
          ),
    );
    if (entry == null || !mounted) return;
    final client = ref.read(workspaceClientProvider);
    final actor = client.auth.currentUser?.id;
    if (actor == null) return;
    try {
      await client.from('employee_attendance').upsert({
        'company_id': key.company,
        'employee_id': employee.id,
        'work_date': key.date,
        'start_minute': entry.start,
        'end_minute': entry.end,
        'ends_next_day': entry.nextDay,
        'note': entry.note,
        'recorded_by': actor,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'employee_id,work_date');
      if (!mounted) return;
      ref.invalidate(_attendanceProvider(key));
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تردد ذخیره شد.')));
    } on Exception {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('ذخیرهٔ تردد انجام نشد.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final employees = ref.watch(
      accountantPayrollEmployeesProvider(widget.companyId),
    );
    final attendance = ref.watch(_attendanceProvider(_query));
    final error = employees.hasError || attendance.hasError;
    final visible =
        employees.valueOrNull
            ?.where(
              (employee) =>
                  (employee.isActive ||
                      (attendance.valueOrNull?.containsKey(employee.id) ??
                          false)) &&
                  (employee.fullName.contains(_search) ||
                      employee.personnelCode.contains(_search)),
            )
            .toList();
    return WorkspaceShell(
      navigation: WorkspaceNavigation.hr,
      location: '/hr/attendance',
      title: 'ورود و خروج کارکنان',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _selectDay,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(_dateLabel),
              ),
              IconButton(
                tooltip: 'روز قبل',
                onPressed: () => setState(() => _day = _day.addDays(-1)),
                icon: const Icon(Icons.chevron_right),
              ),
              IconButton(
                tooltip: 'روز بعد',
                onPressed: () => setState(() => _day = _day.addDays(1)),
                icon: const Icon(Icons.chevron_left),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (value) => setState(() => _search = value.trim()),
            decoration: const InputDecoration(
              labelText: 'نام یا کد پرسنلی',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 16),
          if (error)
            TextButton(
              onPressed: () {
                ref.invalidate(
                  accountantPayrollEmployeesProvider(widget.companyId),
                );
                ref.invalidate(_attendanceProvider(_query));
              },
              child: const Text('بارگذاری دوباره تردد'),
            )
          else if (attendance.isLoading || visible == null)
            const LinearProgressIndicator()
          else if (visible.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text('کارمندی برای نمایش در این روز پیدا نشد.'),
            )
          else
            for (final employee in visible)
              _attendanceTile(employee, attendance.valueOrNull?[employee.id]),
        ],
      ),
    );
  }

  Widget _attendanceTile(
    AccountantPayrollEmployee employee,
    _Attendance? record,
  ) => Card(
    child: ListTile(
      title: Text(employee.fullName),
      subtitle: Text(
        record == null
            ? 'کد ${employee.personnelCode} · تردد ثبت نشده'
            : 'ورود ${_time(record.start)} · خروج ${_time(record.end)}${record.nextDay ? ' روز بعد' : ''}',
      ),
      trailing: const Icon(Icons.edit_calendar_outlined),
      onTap: () => _record(employee, record),
    ),
  );
}

class _Attendance {
  const _Attendance({
    required this.start,
    this.end,
    this.nextDay = false,
    this.note,
  });
  final int start;
  final int? end;
  final bool nextDay;
  final String? note;
}

String _time(int? minutes) =>
    minutes == null
        ? '—'
        : '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

String _latinDigits(String raw) => raw.replaceAllMapped(
  RegExp('[۰-۹٠-٩]'),
  (match) => (match[0]!.codeUnitAt(0) % 16).toString(),
);

class _AttendanceDateDialog extends StatefulWidget {
  const _AttendanceDateDialog({required this.value});
  final String value;

  @override
  State<_AttendanceDateDialog> createState() => _AttendanceDateDialogState();
}

class _AttendanceDateDialogState extends State<_AttendanceDateDialog> {
  late final _date = TextEditingController(text: widget.value);
  String? _error;

  @override
  void dispose() {
    _date.dispose();
    super.dispose();
  }

  void _save() {
    final pieces = _latinDigits(_date.text.trim()).split('/');
    try {
      final values = pieces.map(int.parse).toList();
      if (values.length == 3 && values.first >= 1300 && values.first <= 1600) {
        Navigator.pop(context, Jalali(values[0], values[1], values[2]));
        return;
      }
    } on Exception {
      // خطای تاریخ را کنار ورودی نشان می‌دهیم.
    }
    setState(() => _error = 'تاریخ شمسی معتبر وارد کنید.');
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('تاریخ تردد'),
    content: TextField(
      controller: _date,
      autofocus: true,
      textDirection: TextDirection.ltr,
      decoration: InputDecoration(labelText: 'سال/ماه/روز', errorText: _error),
      onSubmitted: (_) => _save(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('انصراف'),
      ),
      FilledButton(onPressed: _save, child: const Text('نمایش روز')),
    ],
  );
}

class _AttendanceEditor extends StatefulWidget {
  const _AttendanceEditor({required this.employee, this.previous});
  final String employee;
  final _Attendance? previous;

  @override
  State<_AttendanceEditor> createState() => _AttendanceEditorState();
}

class _AttendanceEditorState extends State<_AttendanceEditor> {
  late final _start = TextEditingController(
    text: widget.previous == null ? '' : _time(widget.previous!.start),
  );
  late final _end = TextEditingController(
    text: widget.previous?.end == null ? '' : _time(widget.previous!.end),
  );
  late final _note = TextEditingController(text: widget.previous?.note ?? '');
  late bool _nextDay = widget.previous?.nextDay ?? false;
  String? _error;

  @override
  void dispose() {
    _start.dispose();
    _end.dispose();
    _note.dispose();
    super.dispose();
  }

  int? _minutes(String input) {
    final match = RegExp(
      r'^(\d{1,2}):(\d{2})$',
    ).firstMatch(_latinDigits(input.trim()));
    if (match == null) return null;
    final hour = int.parse(match[1]!);
    final minute = int.parse(match[2]!);
    if (hour < 24 && minute < 60) return hour * 60 + minute;
    return null;
  }

  void _save() {
    final start = _minutes(_start.text);
    final end = _minutes(_end.text);
    if (start == null ||
        (end == null && (_end.text.trim().isNotEmpty || _nextDay)) ||
        (end != null && (_nextDay ? end >= start : end <= start))) {
      setState(() => _error = 'ساعت ورود، ساعت خروج و روز خروج را بررسی کنید.');
      return;
    }
    final note = _note.text.trim();
    Navigator.pop(
      context,
      _Attendance(
        start: start,
        end: end,
        nextDay: _nextDay,
        note: note.isEmpty ? null : note,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.employee),
    content: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _start,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              labelText: 'ساعت ورود',
              hintText: '08:00',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _end,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              labelText: 'ساعت خروج',
              hintText: '16:00',
            ),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('خروج در روز بعد'),
            value: _nextDay,
            onChanged: (value) => setState(() => _nextDay = value ?? false),
          ),
          TextField(
            controller: _note,
            maxLength: 250,
            decoration: const InputDecoration(labelText: 'یادداشت'),
          ),
          if (_error case final message?)
            Text(
              message,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('انصراف'),
      ),
      FilledButton(onPressed: _save, child: const Text('ذخیره تردد')),
    ],
  );
}
