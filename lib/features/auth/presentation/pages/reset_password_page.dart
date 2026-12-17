import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/buttons/app_button.dart';
import '../../../../core/widgets/inputs/app_text_field.dart';
import '../../data/auth_gateway.dart';
import '../../domain/auth_failure.dart';
import '../../domain/auth_validators.dart';
import '../providers/password_recovery_provider.dart';
import '../widgets/auth_step_scaffold.dart';
import '../../../../core/theme/app_icons.dart';

/// Set a new password (FT-015). Opened by the reset link from the email:
/// [PasswordRecoveryNotifier] checks the link and the router keeps the
/// parent here until they're done. Nothing about the link reaches this
/// screen; it only sees whether the link was good.
///
/// On save every session is signed out, and the parent signs in again with
/// the new password.
class ResetPasswordPage extends ConsumerStatefulWidget {
  const ResetPasswordPage({super.key});

  @override
  ConsumerState<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends ConsumerState<ResetPasswordPage> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  bool _saving = false;
  final Map<AuthField, String> _errors = {};

  /// Bumped on every save so the same error shakes the field again.
  int _attempt = 0;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    final errors = <AuthField, String>{
      if (AuthValidators.newPassword(_password.text) case final e?)
        AuthField.password: e,
      if (AuthValidators.confirmPassword(_confirm.text, _password.text)
          case final e?)
        AuthField.confirmPassword: e,
    };
    setState(() {
      _attempt++;
      _errors
        ..clear()
        ..addAll(errors);
    });
    if (errors.isNotEmpty) return;

    setState(() => _saving = true);
    try {
      await ref
          .read(authGatewayProvider)
          .updatePassword(password: _password.text);
      // Lets the password manager update its saved entry.
      TextInput.finishAutofillContext();
      if (!mounted) return;
      ref.read(passwordRecoveryProvider.notifier).finish();
      context.go('${AppRoutes.signIn}?reset=done');
    } on AuthFailure catch (f) {
      debugPrint('Password update failed: ${f.code}');
      if (!mounted) return;
      if (f == AuthFailure.resetLinkExpired) {
        ref.read(passwordRecoveryProvider.notifier).expired();
        return;
      }
      setState(() {
        _attempt++;
        _errors[f.field] = f.message;
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _cancel() async {
    await ref.read(authGatewayProvider).cancelPasswordReset();
    if (!mounted) return;
    ref.read(passwordRecoveryProvider.notifier).finish();
    context.go(AppRoutes.signIn);
  }

  void _requestNewLink() {
    ref.read(passwordRecoveryProvider.notifier).finish();
    context.go(AppRoutes.forgotPassword);
  }

  void _backToSignIn() {
    ref.read(passwordRecoveryProvider.notifier).finish();
    context.go(AppRoutes.signIn);
  }

  void _clearError(AuthField field) {
    if (_errors.containsKey(field) || _errors.containsKey(AuthField.form)) {
      setState(() {
        _errors.remove(field);
        _errors.remove(AuthField.form);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final recovery = ref.watch(passwordRecoveryProvider);
    return switch (recovery) {
      PasswordRecovery.checking => _checking(),
      PasswordRecovery.ready => _form(),
      PasswordRecovery.failed || PasswordRecovery.none => _expired(),
    };
  }

  Widget _checking() {
    return const AuthStepScaffold(
      icon: AppIcons.lockKey,
      title: 'Checking your link',
      body: Text('One moment…'),
      below: [
        SizedBox(height: AppSpacing.space6),
        Center(child: CircularProgressIndicator()),
      ],
    );
  }

  Widget _form() {
    return AuthStepScaffold(
      icon: AppIcons.lockKey,
      title: 'Set a new password',
      body: const Text(
        'Choose a new password for your account. You’ll sign in with it '
        'next, on this phone and any other.',
      ),
      card: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTextField(
              key: const ValueKey('reset-password'),
              controller: _password,
              hint: 'New password',
              helperText:
                  'At least ${AuthValidators.minPasswordLength} characters',
              prefixIcon: AppIcons.lock,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.next,
              errorText: _errors[AuthField.password],
              onChanged: (_) => _clearError(AuthField.password),
              shakeTrigger: _attempt,
            ),
            const SizedBox(height: AppSpacing.space2 + 2),
            AppTextField(
              key: const ValueKey('reset-confirm'),
              controller: _confirm,
              hint: 'Confirm new password',
              prefixIcon: AppIcons.lock,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.done,
              errorText: _errors[AuthField.confirmPassword],
              onChanged: (_) => _clearError(AuthField.confirmPassword),
              shakeTrigger: _attempt,
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: AppSpacing.space3),
            if (_errors[AuthField.form] case final message?) ...[
              AuthFormMessage(message),
              const SizedBox(height: AppSpacing.space3),
            ],
            AppButton.primary(
              label: 'Save new password',
              isLoading: _saving,
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
      ),
      footer: AppButton.tertiary(
        label: 'Back to sign in',
        onPressed: _saving ? null : _cancel,
      ),
    );
  }

  /// A-08, with the way out: a new link, or sign in after all.
  Widget _expired() {
    return AuthStepScaffold(
      icon: AppIcons.linkBreak,
      title: 'Link expired',
      body: Text(
        '${AuthFailure.resetLinkExpired.message} Reset links work once, '
        'and only on the phone you asked for them on.',
      ),
      below: [
        const SizedBox(height: AppSpacing.space6),
        AppButton.primary(
          label: 'Request a new link',
          onPressed: _requestNewLink,
        ),
      ],
      footer: AppButton.tertiary(
        label: 'Back to sign in',
        onPressed: _backToSignIn,
      ),
    );
  }
}
