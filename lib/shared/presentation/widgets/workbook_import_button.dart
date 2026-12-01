import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../application/workbook_picker.dart';
import '../../domain/workbook_import.dart';
import '../../domain/workbook_table.dart';

class WorkbookImportButton extends StatefulWidget {
  const WorkbookImportButton({
    super.key,
    required this.headers,
    required this.instructions,
    required this.validate,
    required this.describe,
    required this.save,
    this.onSaved,
    this.confirmLabel = 'ثبت ردیف‌ها',
    this.successLabel,
  });

  final List<String> headers;
  final String instructions;
  final Future<WorkbookImport> Function(WorkbookTable table) validate;
  final String Function(ImportValues row) describe;
  final Future<void> Function(List<ImportValues> rows) save;
  final VoidCallback? onSaved;
  final String confirmLabel;
  final String Function(int count)? successLabel;

  @override
  State<WorkbookImportButton> createState() => _WorkbookImportButtonState();
}

class _WorkbookImportButtonState extends State<WorkbookImportButton> {
  bool _busy = false;

  Future<void> _showTemplate() async {
    await showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('قالب ورود اکسل'),
            content: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'عنوان‌ها را در ردیف اول شیت اول بگذارید و فایل را با پسوند xlsx ذخیره کنید. سقف هر فایل ۲۰۰ ردیف و ۲ مگابایت است.',
                  ),
                  const SizedBox(height: 12),
                  Text(widget.instructions),
                  const SizedBox(height: 12),
                  SelectableText(widget.headers.join('، ')),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: widget.headers.join('\t')),
                  );
                  if (!context.mounted) return;
                  Navigator.pop(context);
                  _message('عنوان ستون‌ها برای چسباندن در اکسل کپی شد.');
                },
                child: const Text('کپی عنوان‌ها'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('بستن'),
              ),
            ],
          ),
    );
  }

  Future<void> _import() async {
    setState(() => _busy = true);
    try {
      final bytes = await pickWorkbook();
      if (!mounted || bytes == null) return;
      final parsed = await widget.validate(WorkbookTable.read(bytes));
      if (!mounted) return;
      final canSave = parsed.errors.isEmpty && parsed.values.isNotEmpty;
      final accepted = await showDialog<bool>(
        context: context,
        builder:
            (context) => AlertDialog(
              title: Text(
                canSave ? 'بازبینی ورود اکسل' : 'فایل نیاز به اصلاح دارد',
              ),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (canSave) ...[
                        Text('آمادهٔ ثبت ${parsed.values.length} ردیف'),
                        const SizedBox(height: 8),
                        Text(widget.instructions),
                        const SizedBox(height: 8),
                        for (final row in parsed.values.take(5))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(widget.describe(row)),
                          ),
                      ] else ...[
                        for (final error in parsed.errors.take(20))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(error),
                          ),
                        if (parsed.errors.length > 20)
                          Text('و ${parsed.errors.length - 20} ایراد دیگر'),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(canSave ? 'انصراف' : 'بستن'),
                ),
                if (canSave)
                  FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(widget.confirmLabel),
                  ),
              ],
            ),
      );
      if (!mounted || accepted != true) return;
      await widget.save(parsed.values);
      if (!mounted) return;
      _message(
        widget.successLabel?.call(parsed.values.length) ??
            '${parsed.values.length} ردیف ثبت شد.',
      );
      widget.onSaved?.call();
    } on FormatException catch (error) {
      if (mounted) _message(error.message);
    } on PostgrestException catch (error) {
      if (!mounted) return;
      final message = switch (error.code) {
        '23505' => 'یک کد پرسنلی یا کد ملی قبلاً در این شرکت ثبت شده است.',
        '42501' => 'دسترسی ثبت این فایل را ندارید یا دوره دیگر باز نیست.',
        '22023' || '23503' =>
          'اطلاعات دوره یا سرفصل تغییر کرده است. صفحه را تازه‌سازی کنید.',
        _ => 'ثبت فایل ناموفق بود. دوباره تلاش کنید.',
      };
      _message(message);
    } on Exception {
      if (mounted) _message('ورود فایل ناموفق بود. دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb && defaultTargetPlatform != TargetPlatform.android) {
      return const SizedBox.shrink();
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        OutlinedButton.icon(
          onPressed: _busy ? null : _import,
          icon:
              _busy
                  ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                  : const Icon(Icons.upload_file_outlined),
          label: const Text('ورود از اکسل'),
        ),
        TextButton(
          onPressed: _busy ? null : _showTemplate,
          child: const Text('قالب ستون‌ها'),
        ),
      ],
    );
  }
}
