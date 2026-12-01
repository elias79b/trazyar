import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../application/settings_provider.dart';

class CompanySettingsCard extends ConsumerStatefulWidget {
  const CompanySettingsCard({super.key});

  @override
  ConsumerState<CompanySettingsCard> createState() =>
      _CompanySettingsCardState();
}

class _CompanySettingsCardState extends ConsumerState<CompanySettingsCard> {
  final _form = GlobalKey<FormState>();
  final _fields = {
    for (final field in _labels.keys) field: TextEditingController(),
  };
  String? _companyId;
  String? _imageUrl;
  var _busy = false;

  static const _labels = {
    'name': 'نام شرکت',
    'phone': 'تلفن',
    'email': 'ایمیل',
    'website': 'وب‌سایت',
    'address': 'نشانی',
  };

  @override
  void dispose() {
    for (final input in _fields.values) {
      input.dispose();
    }
    super.dispose();
  }

  void _select(Map<String, dynamic> company) {
    setState(() {
      _companyId = company['id'] as String;
      _imageUrl = company['logo_url'] as String?;
      for (final entry in _fields.entries) {
        entry.value.text = company[entry.key]?.toString() ?? '';
      }
    });
  }

  Future<void> _execute(Future<void> Function() action, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      ref.invalidate(companyInfoProvider);
      _message(success);
    } on FormatException catch (error) {
      if (mounted) _message(error.message);
    } catch (_) {
      if (mounted) _message('ذخیره انجام نشد. دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logo() async {
    final companyId = _companyId;
    if (companyId == null || _busy) return;
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );
      if (!mounted || image == null || _companyId != companyId) return;
      await _execute(() async {
        final url = await ref
            .read(settingsRepositoryProvider)
            .uploadCompanyLogo(companyId, image);
        if (mounted) setState(() => _imageUrl = url);
      }, 'لوگوی شرکت ذخیره شد.');
    } catch (_) {
      if (mounted) _message('باز کردن فایل لوگو انجام نشد.');
    }
  }

  Future<void> _save() async {
    final companyId = _companyId;
    if (companyId == null || !_form.currentState!.validate()) return;
    String value(String field) => _fields[field]!.text.trim();
    await _execute(
      () => ref
          .read(settingsRepositoryProvider)
          .updateCompany(
            companyId: companyId,
            name: value('name'),
            phone: value('phone'),
            email: value('email'),
            website: value('website'),
            address: value('address'),
          ),
      'اطلاعات شرکت ذخیره شد.',
    );
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: ref
          .watch(companyInfoProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error:
                (_, _) => TextButton(
                  onPressed: () => ref.invalidate(companyInfoProvider),
                  child: const Text('دریافت دوبارهٔ شرکت‌ها'),
                ),
            data:
                (companies) => Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'اطلاعات شرکت',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value:
                            companies.any(
                                  (company) => company['id'] == _companyId,
                                )
                                ? _companyId
                                : null,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'شرکت'),
                        items: [
                          for (final company in companies)
                            DropdownMenuItem(
                              value: company['id'] as String,
                              child: Text(
                                company['name'] as String,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged:
                            companies.isEmpty || _busy
                                ? null
                                : (id) {
                                  _select(
                                    companies.firstWhere(
                                      (company) => company['id'] == id,
                                    ),
                                  );
                                },
                      ),
                      if (companies.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: 12),
                          child: Text('شرکتی برای تنظیم وجود ندارد.'),
                        ),
                      if (_companyId != null) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (_imageUrl != null)
                              Image.network(
                                _imageUrl!,
                                height: 45,
                                width: 76,
                                fit: BoxFit.contain,
                                errorBuilder:
                                    (_, _, _) =>
                                        const Icon(Icons.business_outlined),
                              ),
                            OutlinedButton.icon(
                              onPressed: _busy ? null : _logo,
                              icon: const Icon(Icons.image_outlined),
                              label: const Text('تغییر لوگو'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        for (final field in _labels.entries)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: TextFormField(
                              controller: _fields[field.key],
                              enabled: !_busy,
                              decoration: InputDecoration(
                                labelText: field.value,
                              ),
                              validator:
                                  field.key == 'name'
                                      ? (text) =>
                                          (text ?? '').trim().isEmpty
                                              ? 'نام شرکت را وارد کنید.'
                                              : null
                                      : null,
                            ),
                          ),
                        FilledButton(
                          onPressed: _busy ? null : _save,
                          child: const Text('ذخیرهٔ شرکت'),
                        ),
                      ],
                    ],
                  ),
                ),
          ),
    ),
  );
}
