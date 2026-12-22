import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/api.dart';
import '../../core/session.dart';
import '../../ui/fields.dart';
import '../../ui/icons.dart';
import '../../ui/widgets.dart';

// ───────────────────────────── Splash ─────────────────────────────

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Stack(
        children: [
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppLogo(height: 110),
                const SizedBox(height: 10),
                Text(
                  'YOUR TALENT, OUR CONNECTION',
                  style: AppText.label.copyWith(color: AppColors.textSecondary, fontWeight: FontWeight.w500, letterSpacing: 0.2),
                ),
              ],
            ),
          ),
          const Positioned(
            left: 0,
            right: 0,
            bottom: 56,
            child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))),
          ),
        ],
      ),
    ),
  );
}

/// Shared layout for the auth sub-screens: back button + title bar, then the content.
class _AuthScaffold extends StatelessWidget {
  const _AuthScaffold({required this.title, required this.children, this.onBack});
  final String title;
  final List<Widget> children;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          PageTopBar(title: title, onBack: onBack ?? () => context.canPop() ? context.pop() : context.go('/login')),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: children),
          ),
        ],
      ),
    ),
  );
}

Widget _lead(String text) => Text(text, style: AppText.bodyLarge.copyWith(color: AppColors.textSecondary));

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.errorBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: const Color(0xFFF8C9CB)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(AppIcons.danger, size: 20, color: AppColors.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: AppText.body.copyWith(color: AppColors.errorFg)),
          ),
        ],
      ),
    ),
  );
}

// ───────────────────────────── Login ─────────────────────────────

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _id = TextEditingController();
  final _pw = TextEditingController();
  bool _remember = true;
  bool _busy = false;
  String? _idError, _pwError, _banner;

  @override
  void dispose() {
    _id.dispose();
    _pw.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _idError = _id.text.trim().isEmpty ? 'Enter your email or username' : null;
      _pwError = _pw.text.isEmpty ? 'Enter your password' : null;
      _banner = null;
    });
    if (_idError != null || _pwError != null) return;
    setState(() => _busy = true);
    try {
      await ref.read(sessionProvider.notifier).login(identifier: _id.text, password: _pw.text, remember: _remember);
      // The router moves on by itself once the session changes.
    } on ApiException catch (e) {
      final f = e.fieldErrors;
      setState(() {
        _idError = f['identifier'];
        _pwError = f['password'];
        _banner = f.isEmpty ? e.message : null;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: AutofillGroup(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 40, 20, 32),
            children: [
              const Align(alignment: Alignment.centerLeft, child: AppLogo(height: 36, horizontal: true)),
              const SizedBox(height: 14),
              Text('Welcome back', style: AppText.h1.copyWith(fontSize: 26)),
              const SizedBox(height: 6),
              _lead('Log in with the employee account provided by your agency.'),
              const SizedBox(height: 24),
              if (_banner != null) ...[_ErrorBanner(_banner!), const SizedBox(height: 16)],
              AppTextField(
                label: 'Email or username',
                controller: _id,
                icon: AppIcons.mail,
                hint: 'name@agency.com',
                error: _idError,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.username, AutofillHints.email],
              ),
              const SizedBox(height: 16),
              AppTextField(
                label: 'Password',
                controller: _pw,
                icon: AppIcons.lock,
                hint: 'Your password',
                error: _pwError,
                password: true,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                autofillHints: const [AutofillHints.password],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => setState(() => _remember = !_remember),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: _remember,
                          onChanged: (v) => setState(() => _remember = v ?? false),
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        ),
                        Text('Remember me', style: AppText.body),
                        const SizedBox(width: 6),
                      ],
                    ),
                  ),
                  const Spacer(),
                  TextLink('Forgot password?', onTap: () => context.push('/forgot-password')),
                ],
              ),
              const SizedBox(height: 24),
              AppButton(label: 'Log In', loading: _busy, onPressed: _submit),
              const SizedBox(height: 18),
              Text(
                'Accounts are provided by your agency administrator. There is no public sign-up.',
                textAlign: TextAlign.center,
                style: AppText.bodySmall.copyWith(color: AppColors.textTertiary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────────── Forgot password ─────────────────────────────

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _email = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final email = _email.text.trim();
    if (!RegExp(r'^\S+@\S+\.\S+$').hasMatch(email)) {
      setState(() => _error = email.isEmpty ? 'Enter your email address' : 'Enter a valid email address');
      return;
    }
    setState(() => (_busy = true, _error = null));
    try {
      final r = await ref.read(apiProvider).post<Map<String, dynamic>>('/auth/forgot-password', {'email': email});
      if (!mounted) return;
      context.push('/verify-code', extra: {'email': email, 'resendAfter': r['resendAfterSeconds'] ?? 60});
    } on ApiException catch (e) {
      setState(() => _error = e.fieldErrors['email'] ?? e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AuthScaffold(
    title: 'Forgot Password',
    children: [
      _lead('Enter the email linked to your employee account. We’ll send a 6-digit code so you can reset your password.'),
      const SizedBox(height: 24),
      AppTextField(
        label: 'Email address',
        controller: _email,
        icon: AppIcons.mail,
        hint: 'name@agency.com',
        error: _error,
        autofocus: true,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.send,
        onSubmitted: (_) => _send(),
        autofillHints: const [AutofillHints.email],
      ),
      const SizedBox(height: 24),
      AppButton(label: 'Send Reset Code', loading: _busy, onPressed: _send),
      const SizedBox(height: 16),
      Text('Didn’t get the email? Check your spam folder or contact your agency administrator.', style: AppText.bodySmall.copyWith(color: AppColors.textTertiary)),
    ],
  );
}

// ───────────────────────────── Verify code ─────────────────────────────

class VerifyCodeScreen extends ConsumerStatefulWidget {
  const VerifyCodeScreen({super.key, required this.email, this.resendAfter = 60});
  final String email;
  final int resendAfter;
  @override
  ConsumerState<VerifyCodeScreen> createState() => _VerifyCodeScreenState();
}

class _VerifyCodeScreenState extends ConsumerState<VerifyCodeScreen> {
  String _code = '';
  bool _busy = false;
  String? _error;
  bool _expired = false;
  late int _left = widget.resendAfter;
  Timer? _timer;
  int _otpKey = 0;

  @override
  void initState() {
    super.initState();
    _tick();
  }

  void _tick() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_left <= 0) return t.cancel();
      setState(() => _left--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _masked {
    final at = widget.email.indexOf('@');
    if (at < 1) return widget.email;
    return '${widget.email[0]}•••${widget.email.substring(at)}';
  }

  Future<void> _verify() async {
    if (_code.length < 6) return setState(() => _error = 'Enter the 6-digit code');
    setState(() => (_busy = true, _error = null));
    try {
      final r = await ref.read(apiProvider).post<Map<String, dynamic>>('/auth/verify-otp', {'email': widget.email, 'code': _code});
      if (!mounted) return;
      context.pushReplacement('/reset-password', extra: r['resetToken']);
    } on ApiException catch (e) {
      setState(() {
        _expired = e.code == 'OTP_EXPIRED';
        final left = e.details is Map ? (e.details as Map)['attemptsLeft'] : null;
        _error = e.code == 'OTP_INVALID' && left != null ? '${e.message} $left attempt${left == 1 ? '' : 's'} left.' : e.message;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    try {
      final r = await ref.read(apiProvider).post<Map<String, dynamic>>('/auth/forgot-password', {'email': widget.email});
      setState(() {
        _left = (r['resendAfterSeconds'] as num?)?.toInt() ?? 60;
        _error = null;
        _expired = false;
        _code = '';
        _otpKey++;
      });
      _tick();
      if (mounted) showToast(context, 'A new code is on its way');
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mm = (_left ~/ 60).toString().padLeft(2, '0');
    final ss = (_left % 60).toString().padLeft(2, '0');
    return _AuthScaffold(
      title: 'Verify Code',
      children: [
        _lead('Enter the 6-digit code we sent to $_masked.'),
        const SizedBox(height: 24),
        OtpInput(key: ValueKey(_otpKey), error: _error != null, onChanged: (v) => setState(() => _code = v), onCompleted: (_) => _verify()),
        if (_error != null) ...[
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(AppIcons.info, size: 16, color: AppColors.error),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  _error!,
                  style: AppText.bodySmall.copyWith(color: AppColors.errorFg),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 18),
        Center(
          child: _left > 0
              ? Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'Resend code in  ',
                        style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                      ),
                      TextSpan(
                        text: '$mm:$ss',
                        style: AppText.label.copyWith(color: AppColors.primaryDark),
                      ),
                    ],
                  ),
                )
              : TextLink('Resend code', onTap: _resend),
        ),
        const SizedBox(height: 24),
        if (_expired) AppButton(label: 'Request a New Code', onPressed: _left > 0 ? null : _resend) else AppButton(label: 'Verify Code', loading: _busy, onPressed: _verify),
      ],
    );
  }
}

// ───────────────────────────── New password (reset + first login + profile) ─────────────────────────────

final passwordPolicyProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  try {
    return await ref.read(apiProvider).get<Map<String, dynamic>>('/auth/password-policy');
  } catch (_) {
    return {'minLength': 8, 'requireNumber': true, 'requireUpperLower': true};
  }
});

/// Live checklist of the password rules (from the server's policy).
class PasswordRules extends ConsumerWidget {
  const PasswordRules({super.key, required this.password});
  final String password;

  static List<(String, bool)> check(Map<String, dynamic> p, String pw) => [
    ('At least ${p['minLength'] ?? 8} characters', pw.length >= ((p['minLength'] as num?) ?? 8)),
    if (p['requireUpperLower'] == true) ('Upper and lowercase letters', RegExp(r'[a-z]').hasMatch(pw) && RegExp(r'[A-Z]').hasMatch(pw)),
    if (p['requireNumber'] == true) ('At least one number', RegExp(r'\d').hasMatch(pw)),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policy = ref.watch(passwordPolicyProvider).value ?? const {'minLength': 8};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('PASSWORD REQUIREMENTS', style: AppText.overline.copyWith(color: AppColors.textSecondary)),
        const SizedBox(height: 10),
        for (final (label, ok) in check(policy, password))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Icon(ok ? AppIcons.tickCircle : AppIcons.closeCircle, size: 18, color: ok ? AppColors.success : AppColors.textTertiary),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: AppText.body.copyWith(color: ok ? AppColors.ink : AppColors.textSecondary),
                  semanticsLabel: '$label: ${ok ? 'met' : 'not met'}',
                ),
              ],
            ),
          ),
      ],
    );
  }
}

enum PasswordMode { reset, firstLogin, change }

class NewPasswordScreen extends ConsumerStatefulWidget {
  const NewPasswordScreen({super.key, required this.mode, this.resetToken});
  final PasswordMode mode;
  final String? resetToken;
  @override
  ConsumerState<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends ConsumerState<NewPasswordScreen> {
  final _current = TextEditingController();
  final _pw = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  Map<String, String> _errors = {};
  String? _banner;

  @override
  void dispose() {
    _current.dispose();
    _pw.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _needsCurrent => widget.mode != PasswordMode.reset;

  Future<void> _submit() async {
    final policy = ref.read(passwordPolicyProvider).value ?? const {'minLength': 8};
    final errors = <String, String>{};
    if (_needsCurrent && _current.text.isEmpty) {
      errors['currentPassword'] = widget.mode == PasswordMode.firstLogin ? 'Enter the temporary password you received' : 'Enter your current password';
    }
    if (PasswordRules.check(policy, _pw.text).any((r) => !r.$2)) errors['newPassword'] = 'The password doesn’t meet the requirements below';
    if (_confirm.text != _pw.text) errors['confirmPassword'] = 'Passwords don’t match';
    setState(() => (_errors = errors, _banner = null));
    if (errors.isNotEmpty) return;
    setState(() => _busy = true);
    try {
      if (widget.mode == PasswordMode.reset) {
        await ref.read(apiProvider).post('/auth/reset-password', {'resetToken': widget.resetToken, 'newPassword': _pw.text, 'confirmPassword': _confirm.text});
        if (mounted) context.go('/password-updated');
      } else {
        await ref.read(sessionProvider.notifier).changePassword(current: _current.text, next: _pw.text, confirm: _confirm.text);
        if (!mounted) return;
        if (widget.mode == PasswordMode.change) {
          showToast(context, 'Password updated');
          context.pop();
        }
        // First login: the router opens the app once mustChangePassword turns false.
      }
    } on ApiException catch (e) {
      setState(() {
        _errors = e.fieldErrors;
        _banner = _errors.isEmpty ? e.message : null;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (title, lead, cta) = switch (widget.mode) {
      PasswordMode.reset => ('Reset Password', 'Create a new password for your employee account.', 'Reset Password'),
      PasswordMode.firstLogin => ('Set Your Password', 'You signed in with a temporary password. Choose your own password to continue.', 'Save and Continue'),
      PasswordMode.change => ('Change Password', 'Use a password you don’t use anywhere else.', 'Update Password'),
    };
    return _AuthScaffold(
      title: title,
      onBack: widget.mode == PasswordMode.firstLogin ? () => ref.read(sessionProvider.notifier).logout() : null,
      children: [
        _lead(lead),
        const SizedBox(height: 24),
        if (_banner != null) ...[_ErrorBanner(_banner!), const SizedBox(height: 16)],
        if (_needsCurrent) ...[
          AppTextField(
            label: widget.mode == PasswordMode.firstLogin ? 'Temporary password' : 'Current password',
            controller: _current,
            icon: AppIcons.lock,
            password: true,
            error: _errors['currentPassword'],
            autofillHints: const [AutofillHints.password],
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 16),
        ],
        AppTextField(
          label: 'New password',
          controller: _pw,
          icon: AppIcons.key,
          password: true,
          error: _errors['newPassword'],
          onChanged: (_) => setState(() {}),
          autofillHints: const [AutofillHints.newPassword],
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 16),
        AppTextField(
          label: 'Confirm new password',
          controller: _confirm,
          icon: AppIcons.key,
          password: true,
          error: _errors['confirmPassword'],
          autofillHints: const [AutofillHints.newPassword],
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 20),
        PasswordRules(password: _pw.text),
        const SizedBox(height: 20),
        AppButton(label: cta, loading: _busy, onPressed: _submit),
        if (widget.mode == PasswordMode.firstLogin) ...[const SizedBox(height: 8), Center(child: TextLink('Log out', onTap: () => ref.read(sessionProvider.notifier).logout()))],
      ],
    );
  }
}

class PasswordUpdatedScreen extends StatelessWidget {
  const PasswordUpdatedScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 96,
                height: 96,
                decoration: const BoxDecoration(color: AppColors.successBg, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(color: AppColors.success, shape: BoxShape.circle),
                  child: const Icon(AppIcons.tickCircle, color: Colors.white, size: 32),
                ),
              ),
              const SizedBox(height: 20),
              Text('Password reset', style: AppText.h2),
              const SizedBox(height: 8),
              Text(
                'Your password has been updated. Log in with your new password.',
                textAlign: TextAlign.center,
                style: AppText.body.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 28),
              AppButton(label: 'Back to Login', onPressed: () => context.go('/login')),
            ],
          ),
        ),
      ),
    ),
  );
}
