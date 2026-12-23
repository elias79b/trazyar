import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tarazyar/accountant/banking/application/accountant_banking_reports_provider.dart';
import 'package:tarazyar/accountant/banking/presentation/pages/accountant_banking_reports_page.dart';
import 'package:tarazyar/company_admin/dashboard/application/company_admin_company_provider.dart';
import 'package:tarazyar/company_admin/dashboard/presentation/widgets/company_admin_scaffold.dart';

final companyAdminBankingReportsProvider = FutureProvider.autoDispose((
  ref,
) async {
  final companyId = await ref.watch(companyAdminCompanyIdProvider.future);
  return AccountantBankingReportsRepository.load(
    companyId: companyId,
    finalizedOnly: true,
  );
});

class CompanyAdminBankingReportsPage extends ConsumerWidget {
  const CompanyAdminBankingReportsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => CompanyAdminScaffold(
    child: ref
        .watch(companyAdminBankingReportsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error:
              (error, stack) => Center(
                child: OutlinedButton.icon(
                  onPressed:
                      () => ref.invalidate(companyAdminBankingReportsProvider),
                  icon: const Icon(Icons.refresh),
                  label: const Text('تلاش مجدد برای دریافت گزارش'),
                ),
              ),
          data:
              (data) => BankingReportsView(
                data: data,
                defaultToLatestYear: true,
                onRefresh: () async {
                  ref.invalidate(companyAdminBankingReportsProvider);
                  await ref.read(companyAdminBankingReportsProvider.future);
                },
              ),
        ),
  );
}
