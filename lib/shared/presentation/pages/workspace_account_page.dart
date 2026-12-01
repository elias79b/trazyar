import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/application/workspace_providers.dart';
import '../widgets/workspace_navigation.dart';
import '../widgets/workspace_shell.dart';

class WorkspaceAccountPage extends ConsumerWidget {
  const WorkspaceAccountPage({
    super.key,
    required this.location,
    required this.title,
    required this.child,
  });
  final String location;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(workspaceAccountProvider);
    return account.when(
      loading:
          () =>
              const Scaffold(body: Center(child: CircularProgressIndicator())),
      error:
          (_, _) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => ref.invalidate(workspaceAccountProvider),
                child: const Text('دریافت دوبارهٔ حساب کاربری'),
              ),
            ),
          ),
      data: (account) {
        final navigation =
            account == null ? null : WorkspaceNavigation.forRole(account.role);
        if (navigation == null)
          return Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => context.go('/login'),
                child: const Text('بازگشت به ورود'),
              ),
            ),
          );
        return WorkspaceShell(
          navigation: navigation,
          location: location,
          title: title,
          body: child,
        );
      },
    );
  }
}

class AccountSettingsPage extends ConsumerWidget {
  const AccountSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(workspaceAccountProvider).valueOrNull;
    return WorkspaceAccountPage(
      location: '/account',
      title: 'حساب کاربری',
      child:
          account == null
              ? const SizedBox.shrink()
              : _AccountForm(key: ValueKey(account.id), account: account),
    );
  }
}

class _AccountForm extends ConsumerStatefulWidget {
  const _AccountForm({super.key, required this.account});
  final WorkspaceAccount account;

  @override
  ConsumerState<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends ConsumerState<_AccountForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.account.name);
  late final _mobile = TextEditingController(text: widget.account.mobile);
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _mobile.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(workspaceClientProvider)
          .rpc<void>(
            'update_my_workspace_profile',
            params: {
              'p_full_name': _name.text.trim(),
              'p_mobile': _mobile.text.trim(),
            },
          );
      if (!mounted) return;
      ref.invalidate(workspaceAccountProvider);
      _message('پروفایل ذخیره شد.');
    } catch (_) {
      if (mounted) _message('ذخیرهٔ پروفایل انجام نشد.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String value) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(value)));

  Future<void> _updateBadge(bool enabled) async {
    try {
      await ref
          .read(workspaceClientProvider)
          .from('workspace_preferences')
          .upsert({
            'user_id': widget.account.id,
            'show_notification_badge': enabled,
          });
      if (mounted) ref.invalidate(workspacePreferencesProvider);
    } catch (_) {
      if (mounted) _message('ذخیرهٔ تنظیم اعلان انجام نشد.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final preferences = ref.watch(workspacePreferencesProvider);
    final role =
        WorkspaceNavigation.forRole(widget.account.role)?.label ??
        widget.account.role;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'پروفایل',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            role,
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          const SizedBox(height: 20),
                          TextFormField(
                            controller: _name,
                            maxLength: 100,
                            decoration: const InputDecoration(
                              labelText: 'نام و نام خانوادگی',
                            ),
                            validator:
                                (value) =>
                                    (value ?? '').trim().isEmpty
                                        ? 'نام را وارد کنید.'
                                        : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _mobile,
                            maxLength: 30,
                            textDirection: TextDirection.ltr,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'شماره تماس',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            key: ValueKey(widget.account.email),
                            initialValue: widget.account.email,
                            readOnly: true,
                            textDirection: TextDirection.ltr,
                            decoration: const InputDecoration(
                              labelText: 'ایمیل ورود',
                            ),
                          ),
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            onPressed: _saving ? null : _save,
                            icon: const Icon(Icons.save_outlined),
                            label: Text(
                              _saving ? 'در حال ذخیره' : 'ذخیرهٔ پروفایل',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Column(
                    children: [
                      SwitchListTile(
                        title: const Text('نمایش شمارندهٔ اعلان‌ها'),
                        value: preferences.valueOrNull?.showBadge ?? true,
                        onChanged: preferences.hasValue ? _updateBadge : null,
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.lock_outline),
                        title: const Text('تغییر رمز عبور'),
                        onTap:
                            () => showDialog<void>(
                              context: context,
                              builder:
                                  (context) => _PasswordDialog(
                                    client: ref.read(workspaceClientProvider),
                                  ),
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.client});
  final SupabaseClient client;
  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_password.text.length < 8 || _password.text != _confirmation.text) {
      setState(
        () =>
            _error =
                'رمز باید دست‌کم ۸ نویسه داشته باشد و با تکرار آن یکسان باشد.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.client.auth.updateUser(
        UserAttributes(password: _password.text),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('رمز عبور تغییر کرد.')));
      Navigator.of(context).pop();
    } on AuthException {
      if (mounted)
        setState(
          () => _error = 'تغییر رمز انجام نشد. یک بار دوباره وارد حساب شوید.',
        );
    } catch (_) {
      if (mounted) setState(() => _error = 'تغییر رمز انجام نشد.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('تغییر رمز عبور'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _password,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'رمز جدید'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _confirmation,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'تکرار رمز جدید'),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('انصراف'),
      ),
      FilledButton(
        onPressed: _saving ? null : _submit,
        child: const Text('ذخیره'),
      ),
    ],
  );
}
