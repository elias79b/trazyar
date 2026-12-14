import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';

final accountantIncomeReceivablesProvider =
    FutureProvider.family<AccountantIncomeReceivablesData, String>((
      ref,
      periodId,
    ) async {
      return AccountantIncomeReceivablesRepository.fetch(periodId);
    });

typedef ReceivablePeriodTotals =
    ({double opening, double claims, double collections, double closing});

class AccountantIncomeReceivablesData {
  const AccountantIncomeReceivablesData({
    required this.period,
    required this.receivables,
    required this.totals,
  });

  final AccountantIncomeReceivablePeriod period;
  final List<AccountantIncomeReceivable> receivables;
  final ReceivablePeriodTotals totals;
}

ReceivablePeriodTotals receivablePeriodTotals(
  Iterable<Map<String, dynamic>> history, {
  required int year,
  required int month,
}) {
  final target = year * 12 + month;
  final byPeriod = <int, List<Map<String, dynamic>>>{};
  for (final row in history) {
    final period = row['income_receivable_fiscal_periods'];
    if (period is! Map) continue;
    final month = _toInt(period['month']);
    final index = _toInt(period['year']) * 12 + month;
    if (month < 1 || month > 12 || index > target) continue;
    byPeriod.putIfAbsent(index, () => []).add(row);
  }
  final periods = {...byPeriod.keys, target}.toList()..sort();
  var closing = 0;
  var hasHistory = false;
  for (final index in periods) {
    final entries = byPeriod[index] ?? const [];
    var claims = 0;
    var receipts = 0;
    var manual = 0;
    var carried = 0;
    for (final row in entries) {
      final amount = accountingCents(_toDouble(row['amount']));
      receipts += accountingCents(_toDouble(row['received_documents_amount']));
      if (row['is_manual_opening_balance'] == true) {
        manual += amount;
      } else if (row['carried_from_id'] != null) {
        carried += amount;
      } else {
        claims += amount;
      }
    }
    // ماندهٔ دستی مبنای آغاز است و انتقال سال قبل دوباره به مانده اضافه نمی‌شود.
    final opening = manual > 0 ? manual : (hasHistory ? closing : carried);
    closing = opening + claims - receipts;
    if (index == target) {
      return (
        opening: opening / 100,
        claims: claims / 100,
        collections: receipts / 100,
        closing: closing / 100,
      );
    }
    hasHistory = true;
  }
  throw StateError('دورهٔ دریافتنی معتبر نیست.');
}

class AccountantIncomeReceivablePeriod {
  final String id;
  final String fiscalYearId;
  final String companyId;
  final int year;
  final int month;
  final String title;
  final String status;

  const AccountantIncomeReceivablePeriod({
    required this.id,
    required this.fiscalYearId,
    required this.companyId,
    required this.year,
    required this.month,
    required this.title,
    required this.status,
  });

  bool get isOpen => status == 'open';

  bool get isLocked => !isOpen;

  String get statusTitle {
    switch (status) {
      case 'open':
        return 'باز';

      case 'submitted_to_company_admin':
        return 'ارسال‌شده به مدیرعامل';

      case 'submitted_to_consultant':
        return 'در انتظار تأیید مشاور';

      case 'approved':
        return 'تأیید نهایی شده';

      case 'closed':
        return 'بسته';

      default:
        return status;
    }
  }

  String get monthName {
    const months = [
      'فروردین',
      'اردیبهشت',
      'خرداد',
      'تیر',
      'مرداد',
      'شهریور',
      'مهر',
      'آبان',
      'آذر',
      'دی',
      'بهمن',
      'اسفند',
    ];

    if (month < 1 || month > 12) {
      return 'ماه';
    }

    return months[month - 1];
  }

  String get displayTitle {
    if (title.trim().isNotEmpty) {
      return title;
    }

    return monthName;
  }
}

class AccountantIncomeReceivable {
  final String id;
  final String companyId;
  final String fiscalPeriodId;
  final String title;
  final double amount;
  final double receivedDocumentsAmount;
  final bool isCarried;
  final bool isManualOpeningBalance;
  final String? description;
  final String? createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const AccountantIncomeReceivable({
    required this.id,
    required this.companyId,
    required this.fiscalPeriodId,
    required this.title,
    required this.amount,
    required this.receivedDocumentsAmount,
    this.isCarried = false,
    this.isManualOpeningBalance = false,
    required this.description,
    required this.createdBy,
    required this.createdAt,
    required this.updatedAt,
  });

  String get titleWithOrigin {
    if (isManualOpeningBalance) return '$title · ماندهٔ اول دوره (ثبت دستی)';
    if (isCarried) return '$title · ماندهٔ سال قبل';
    return title;
  }

  double get remainingAmount {
    final remaining = amount - receivedDocumentsAmount;

    if (remaining < 0) {
      return 0;
    }

    return remaining;
  }

  bool get isFullyReceived => remainingAmount <= 0;
  bool get isCollection => amount == 0 && receivedDocumentsAmount > 0;

  bool get hasReceivedDocuments => receivedDocumentsAmount > 0;
}

class AccountantIncomeReceivablesRepository {
  AccountantIncomeReceivablesRepository._();

  static final SupabaseClient _supabase = Supabase.instance.client;

  static Future<AccountantIncomeReceivablesData> fetch(String periodId) async {
    if (periodId.trim().isEmpty) {
      throw Exception('شناسه ماه مطالبات مشخص نیست.');
    }

    final periodResponse =
        await _supabase
            .from('income_receivable_fiscal_periods')
            .select(
              'id, '
              'fiscal_year_id, '
              'company_id, '
              'year, '
              'month, '
              'title, '
              'status',
            )
            .eq('id', periodId)
            .maybeSingle();

    if (periodResponse == null) {
      throw Exception('ماه مطالبات پیدا نشد.');
    }

    final period = AccountantIncomeReceivablePeriod(
      id: periodResponse['id']?.toString() ?? periodId,
      fiscalYearId: periodResponse['fiscal_year_id']?.toString() ?? '',
      companyId: periodResponse['company_id']?.toString() ?? '',
      year: _toInt(periodResponse['year']),
      month: _toInt(periodResponse['month']),
      title: periodResponse['title']?.toString() ?? '',
      status: periodResponse['status']?.toString() ?? 'open',
    );

    if (period.companyId.isEmpty) {
      throw Exception('شرکت ماه مطالبات مشخص نیست.');
    }

    final history = <Map<String, dynamic>>[];
    const pageSize = 100;
    for (var start = 0; ; start += pageSize) {
      final page = await _supabase
          .from('income_receivables')
          .select(
            'id,company_id,fiscal_period_id,title,amount,received_documents_amount,'
            'carried_from_id,is_manual_opening_balance,description,created_by,created_at,updated_at,'
            'income_receivable_fiscal_periods!inner(year,month)',
          )
          .eq('company_id', period.companyId)
          .order('id')
          .range(start, start + pageSize - 1);
      history.addAll(page);
      if (page.length < pageSize) break;
    }
    final response =
        history.where((row) => row['fiscal_period_id'] == periodId).toList()
          ..sort(
            (a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'),
          );
    final receivables = <AccountantIncomeReceivable>[];
    for (final row in response) {
      receivables.add(
        AccountantIncomeReceivable(
          id: row['id']?.toString() ?? '',
          companyId: row['company_id']?.toString() ?? period.companyId,
          fiscalPeriodId: row['fiscal_period_id']?.toString() ?? periodId,
          title: row['title']?.toString() ?? '',
          amount: _toDouble(row['amount']),
          isCarried: row['carried_from_id'] != null,
          isManualOpeningBalance: row['is_manual_opening_balance'] == true,
          receivedDocumentsAmount: _toDouble(row['received_documents_amount']),
          description: row['description']?.toString(),
          createdBy: row['created_by']?.toString(),
          createdAt: _toDateTime(row['created_at']),
          updatedAt: _toDateTime(row['updated_at']),
        ),
      );
    }

    return AccountantIncomeReceivablesData(
      period: period,
      receivables: receivables,
      totals: receivablePeriodTotals(
        history,
        year: period.year,
        month: period.month,
      ),
    );
  }

  static Future<void> saveCollection({
    required String periodId,
    required double amount,
    String? id,
  }) async {
    if (!amount.isFinite || amount <= 0) {
      throw Exception('مبلغ وصولی باید بیشتر از صفر باشد.');
    }
    final period = await _getPeriod(periodId);
    if (period['status'] != 'open') {
      throw Exception('ثبت وصولی فقط در دورهٔ باز امکان‌پذیر است.');
    }
    if (id == null) {
      await _supabase.from('income_receivables').insert({
        'company_id': period['company_id'],
        'fiscal_period_id': periodId,
        'title': 'وصولی',
        'amount': 0,
        'received_documents_amount': amount,
        'created_by': _supabase.auth.currentUser?.id,
      });
    } else {
      final updated =
          await _supabase
              .from('income_receivables')
              .update({
                'received_documents_amount': amount,
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              })
              .eq('id', id)
              .eq('fiscal_period_id', periodId)
              .eq('amount', 0)
              .select('id')
              .maybeSingle();
      if (updated == null) throw Exception('ویرایش وصولی انجام نشد.');
    }
  }

  static Future<void> create({
    required String periodId,
    required String title,
    required double amount,
    required double receivedDocumentsAmount,
    String? description,
  }) async {
    await _ensureEditable(periodId);

    final normalizedTitle = title.trim();

    if (normalizedTitle.isEmpty) {
      throw Exception('عنوان مطالبه را وارد کنید.');
    }

    if (amount <= 0) {
      throw Exception('مبلغ مطالبه باید بیشتر از صفر باشد.');
    }

    if (receivedDocumentsAmount < 0) {
      throw Exception('مبلغ وصولی نمی‌تواند منفی باشد.');
    }

    if (receivedDocumentsAmount > amount) {
      throw Exception('مبلغ وصولی نمی‌تواند بیشتر از مبلغ مطالبه باشد.');
    }

    final period = await _getPeriod(periodId);
    final user = _supabase.auth.currentUser;

    await _supabase.from('income_receivables').insert({
      'company_id': period['company_id'],
      'fiscal_period_id': periodId,
      'title': normalizedTitle,
      'amount': amount,
      'received_documents_amount': receivedDocumentsAmount,
      'description': _nullableText(description),
      'created_by': user?.id,
    });
  }

  static Future<void> update({
    required String id,
    required String periodId,
    required String title,
    required double amount,
    required double receivedDocumentsAmount,
    String? description,
  }) async {
    await _ensureEditable(periodId);

    final normalizedTitle = title.trim();

    if (normalizedTitle.isEmpty) {
      throw Exception('عنوان مطالبه را وارد کنید.');
    }

    if (amount <= 0) {
      throw Exception('مبلغ مطالبه باید بیشتر از صفر باشد.');
    }

    if (receivedDocumentsAmount < 0) {
      throw Exception('مبلغ وصولی نمی‌تواند منفی باشد.');
    }

    if (receivedDocumentsAmount > amount) {
      throw Exception('مبلغ وصولی نمی‌تواند بیشتر از مبلغ مطالبه باشد.');
    }

    await _supabase
        .from('income_receivables')
        .update({
          'title': normalizedTitle,
          'amount': amount,
          'received_documents_amount': receivedDocumentsAmount,
          'description': _nullableText(description),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id)
        .eq('fiscal_period_id', periodId);
  }

  static Future<void> delete({
    required String id,
    required String periodId,
  }) async {
    await _ensureEditable(periodId);

    await _supabase
        .from('income_receivables')
        .delete()
        .eq('id', id)
        .eq('fiscal_period_id', periodId);
  }

  static Future<void> processPeriodWorkflow({
    required String periodId,
    required String action,
    String? note,
  }) async {
    if (periodId.trim().isEmpty) {
      throw Exception('شناسه ماه مطالبات مشخص نیست.');
    }

    await _supabase.rpc(
      'process_income_receivable_fiscal_period',
      params: {
        'p_period_id': periodId,
        'p_action': action,
        'p_note': _nullableText(note),
      },
    );
  }

  static Future<Map<String, dynamic>> _getPeriod(String periodId) async {
    final result =
        await _supabase
            .from('income_receivable_fiscal_periods')
            .select(
              'id, '
              'fiscal_year_id, '
              'company_id, '
              'year, '
              'month, '
              'title, '
              'status',
            )
            .eq('id', periodId)
            .maybeSingle();

    if (result == null) {
      throw Exception('ماه مطالبات پیدا نشد.');
    }

    return Map<String, dynamic>.from(result);
  }

  static Future<void> _ensureEditable(String periodId) async {
    final period = await _getPeriod(periodId);
    final status = period['status']?.toString() ?? '';

    if (status != 'open') {
      throw Exception(
        'این ماه مطالبات در وضعیت «${_statusTitle(status)}» قرار دارد و امکان ویرایش مطالبات وجود ندارد.',
      );
    }
  }

  static String _statusTitle(String status) {
    switch (status) {
      case 'open':
        return 'باز';

      case 'submitted_to_company_admin':
        return 'ارسال‌شده به مدیرعامل';

      case 'submitted_to_consultant':
        return 'در انتظار تأیید مشاور';

      case 'approved':
        return 'تأیید نهایی شده';

      case 'closed':
        return 'بسته';

      default:
        return status;
    }
  }

  static String? _nullableText(String? value) {
    final text = value?.trim();

    if (text == null || text.isEmpty) {
      return null;
    }

    return text;
  }

  static DateTime? _toDateTime(dynamic value) {
    if (value == null) {
      return null;
    }

    return DateTime.tryParse(value.toString());
  }
}

int _toInt(Object? value) => int.tryParse('$value') ?? 0;
double _toDouble(Object? value) {
  final amount = double.tryParse('$value');
  return amount != null && amount.isFinite ? amount : 0;
}
