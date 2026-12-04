import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum PriorYearBalanceType { receivable, payable }

class PriorYearBalanceButton extends StatefulWidget {
  const PriorYearBalanceButton({
    super.key,
    required this.type,
    required this.periodId,
    required this.onTransferred,
  });

  final PriorYearBalanceType type;
  final String periodId;
  final VoidCallback onTransferred;

  @override
  State<PriorYearBalanceButton> createState() => _PriorYearBalanceButtonState();
}

class _PriorYearBalanceButtonState extends State<PriorYearBalanceButton> {
  bool _busy = false;

  Future<void> _transfer() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('انتقال ماندهٔ سال قبل'),
            content: const Text(
              'مانده‌های تسویه‌نشدهٔ دورهٔ تأییدشدهٔ اسفند سال قبل به این فروردین اضافه می‌شوند. هر سند فقط یک بار منتقل می‌شود.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('انصراف'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('انتقال مانده'),
              ),
            ],
          ),
    );
    if (!mounted || confirmed != true || _busy) return;

    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final count = await Supabase.instance.client.rpc<int>(
        'carry_prior_year_open_balances',
        params: {'p_module': widget.type.name, 'p_period_id': widget.periodId},
      );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            count > 0
                ? '$count سند با ماندهٔ سال قبل منتقل شد.'
                : 'ماندهٔ جدیدی برای انتقال وجود ندارد.',
          ),
        ),
      );
      if (count > 0) widget.onTransferred();
    } on PostgrestException catch (error) {
      if (mounted)
        messenger.showSnackBar(SnackBar(content: Text(error.message)));
    } on Exception {
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('انتقال مانده انجام نشد. دوباره تلاش کنید.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: _busy ? null : _transfer,
    icon: const Icon(Icons.move_down_outlined),
    label: Text(_busy ? 'در حال انتقال' : 'انتقال ماندهٔ سال قبل'),
  );
}
