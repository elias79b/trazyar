import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/authentication/application/auth_service.dart';
import 'package:tarazyar/core/constants/brand.dart';
import 'package:tarazyar/shared/presentation/widgets/brand_logo.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hidden = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final auth = ref.read(authServiceProvider);
      await auth.signInWithPassword(
        email: _email.text,
        password: _password.text,
      );
      final role = await auth.fetchCurrentUserRole();
      if (role == null) {
        await auth.signOut();
        if (mounted)
          setState(
            () =>
                _error =
                    'حساب هنوز فعال نیست. از لینک دعوت استفاده کنید یا با مالک سامانه تماس بگیرید.',
          );
        return;
      }
      TextInput.finishAutofillContext();
      if (mounted) context.go(AuthService.routeForRole(role));
    } on AuthException catch (error) {
      if (mounted) {
        setState(
          () =>
              _error = switch (error.code) {
                'invalid_credentials' =>
                  'ایمیل یا رمز عبور را دوباره بررسی کنید.',
                'email_not_confirmed' =>
                  'برای فعال‌کردن حساب، لینک دعوت را از ایمیل باز کنید.',
                'over_request_rate_limit' =>
                  'تعداد تلاش‌ها زیاد است. کمی بعد دوباره امتحان کنید.',
                _ =>
                  'ورود انجام نشد. اتصال اینترنت را بررسی کنید و دوباره تلاش کنید.',
              },
        );
      }
    } on Exception {
      if (mounted)
        setState(
          () => _error = 'دریافت اطلاعات حساب انجام نشد. دوباره تلاش کنید.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Brand.canvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, size) {
            final wide = size.maxWidth >= 900;
            final edge = size.maxWidth >= 560 ? 32.0 : 16.0;
            return SingleChildScrollView(
              padding: EdgeInsets.all(edge),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight:
                      (size.maxHeight - 2 * edge)
                          .clamp(0, double.infinity)
                          .toDouble(),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 1040 : 500),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: Brand.line),
                        borderRadius: BorderRadius.circular(26),
                        boxShadow: [
                          BoxShadow(
                            color: Brand.navy.withValues(alpha: .08),
                            blurRadius: 40,
                            offset: const Offset(0, 14),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child:
                          wide
                              ? Row(
                                children: [
                                  const Expanded(child: _LoginIntro()),
                                  Expanded(
                                    child: _formContent(
                                      context,
                                      showLogo: true,
                                    ),
                                  ),
                                ],
                              )
                              : Column(
                                children: [
                                  const _LoginIntro(compact: true),
                                  _formContent(context, showLogo: false),
                                ],
                              ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _formContent(BuildContext context, {required bool showLogo}) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.all(showLogo ? 40 : 24),
      child: AutofillGroup(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showLogo) ...[
                const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: BrandLogo(width: 128),
                ),
                const SizedBox(height: 22),
              ],
              Text(
                'ورود به ترازیار',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'با ایمیل کاری و رمز عبور وارد حساب شوید.',
                style: theme.textTheme.bodyMedium?.copyWith(color: Brand.slate),
              ),
              const SizedBox(height: 24),
              TextFormField(
                enabled: !_busy,
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                textInputAction: TextInputAction.next,
                autofillHints: const [
                  AutofillHints.username,
                  AutofillHints.email,
                ],
                decoration: const InputDecoration(
                  labelText: 'ایمیل',
                  prefixIcon: Icon(Icons.alternate_email),
                ),
                validator:
                    (value) =>
                        RegExp(
                              r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                            ).hasMatch(value?.trim() ?? '')
                            ? null
                            : 'ایمیل معتبر وارد کنید.',
              ),
              const SizedBox(height: 14),
              TextFormField(
                enabled: !_busy,
                controller: _password,
                obscureText: _hidden,
                textDirection: TextDirection.ltr,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                onFieldSubmitted: (_) => _submit(),
                validator:
                    (value) =>
                        (value ?? '').isEmpty ? 'رمز عبور را وارد کنید.' : null,
                decoration: InputDecoration(
                  labelText: 'رمز عبور',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: _hidden ? 'نمایش رمز عبور' : 'پنهان‌کردن رمز عبور',
                    onPressed: () => setState(() => _hidden = !_hidden),
                    icon: Icon(
                      _hidden
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
              if (_error case final message?) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      message,
                      style: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _busy ? null : _submit,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                icon:
                    _busy
                        ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : const Icon(Icons.arrow_back_rounded),
                label: Text(_busy ? 'در حال ورود' : 'ورود'),
              ),
              const SizedBox(height: 22),
              const Divider(height: 1),
              const SizedBox(height: 14),
              Text(
                'برای اولین ورود، لینک دعوت را از ایمیل باز کنید.',
                style: theme.textTheme.bodySmall?.copyWith(color: Brand.slate),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoginIntro extends StatelessWidget {
  const _LoginIntro({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? 24 : 40),
      constraints: BoxConstraints(minHeight: compact ? 128 : 520),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Brand.ink, Brand.navy, Brand.slate],
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: BrandLogo(width: compact ? 104 : 138),
          ),
          SizedBox(height: compact ? 14 : 32),
          Text(
            'محیط مالی و مدیریتی شرکت',
            style: TextStyle(
              color: Colors.white,
              fontSize: compact ? 16 : 29,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (!compact) ...[
            const SizedBox(height: 22),
            const Text(
              'دوره‌های مالی، گردش تأیید و گزارش‌های شرکت را در ترازیار پیگیری کنید.',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 15,
                height: 1.8,
              ),
            ),
            const SizedBox(height: 32),
            const Divider(color: Colors.white24),
            const SizedBox(height: 14),
            const Row(
              children: [
                Icon(Icons.business_outlined, color: Colors.white70, size: 20),
                SizedBox(width: 16),
                Icon(
                  Icons.fact_check_outlined,
                  color: Colors.white70,
                  size: 20,
                ),
                SizedBox(width: 16),
                Icon(Icons.insights_outlined, color: Colors.white70, size: 20),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
