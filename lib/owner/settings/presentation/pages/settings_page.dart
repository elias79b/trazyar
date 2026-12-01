import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tarazyar/owner/dashboard/presentation/widgets/owner_scaffold.dart';

import '../../application/settings_provider.dart';
import '../widgets/backup_settings_card.dart';
import '../widgets/company_settings_card.dart';
import '../widgets/general_settings_card.dart';
import '../widgets/notification_settings_card.dart';
import '../widgets/system_info_card.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => OwnerScaffold(
    currentRoute: '/owner/settings',
    title: 'تنظیمات سامانه',
    body: LayoutBuilder(
      builder: (context, size) {
        final width =
            size.maxWidth >= 740 ? (size.maxWidth - 16) / 2 : size.maxWidth;
        final cards = [
          Card(
            child: ListTile(
              leading: const Icon(Icons.manage_accounts_outlined),
              title: const Text('پروفایل و امنیت حساب'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => context.go('/account'),
            ),
          ),
          const CompanySettingsCard(),
          const GeneralSettingsCard(),
          const NotificationSettingsCard(),
          const BackupSettingsCard(),
          const SystemInfoCard(),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'تنظیمات سامانه',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                TextButton.icon(
                  onPressed: () {
                    ref.invalidate(settingsProvider);
                    ref.invalidate(companyInfoProvider);
                    ref.invalidate(systemInfoProvider);
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('به‌روزرسانی'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final card in cards) SizedBox(width: width, child: card),
              ],
            ),
          ],
        );
      },
    ),
  );
}
