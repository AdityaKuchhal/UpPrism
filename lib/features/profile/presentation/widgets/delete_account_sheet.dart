import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/buttons/app_button.dart';
import '../../../../core/widgets/inputs/app_text_field.dart';
import '../../../auth/data/auth_gateway.dart';
import '../../../auth/domain/auth_failure.dart';
import '../../data/account_repository.dart';

/// Confirms deleting the parent's account (FT-055). Says what goes and
/// what stays (Security and Access 7.1), has the parent prove it's them
/// (password, or Google/Apple again), then deletes on the server. Pops
/// true once the account is gone; the caller signs out.
class DeleteAccountSheet extends ConsumerStatefulWidget {
  /// The child's name, when there is one, for the wording.
  final String? childName;

  const DeleteAccountSheet({super.key, this.childName});

  @override
  ConsumerState<DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends ConsumerState<DeleteAccountSheet> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  static const _failed =
      "Couldn't delete your account, so nothing was removed. Check your "
      'connection and try again.';

  String get _provider =>
      ref.read(authGatewayProvider).currentUserProvider ?? 'email';

  bool get _usesPassword => _provider == 'email';

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final gateway = ref.read(authGatewayProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // A fresh sign-in first; the server checks it too.
      if (_usesPassword) {
        final email = gateway.currentUserEmail;
        if (email == null) throw AuthFailure.unknown;
        await gateway.signIn(email: email, password: _password.text);
      } else {
        final outcome = _provider == 'apple'
            ? await gateway.signInWithApple()
            : await gateway.signInWithGoogle();
        if (outcome == ProviderOutcome.cancelled) {
          if (mounted) setState(() => _busy = false);
          return;
        }
      }
      await ref.read(accountRepositoryProvider).deleteAccount();
      if (mounted) Navigator.of(context).pop(true);
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.code == AuthFailure.wrongCredentials.code
            ? "That password didn't work. Try again."
            : _failed;
      });
    } on ReauthRequired {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Please confirm it\'s you again, then delete.';
      });
    } catch (e) {
      debugPrint('Deleting the account failed: ${e.runtimeType}');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _failed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final body = AppTypography.typeBody.copyWith(color: scheme.textSecondary);
    final name = widget.childName;
    final providerName = _provider == 'apple' ? 'Apple' : 'Google';
    final canDelete = !_busy && (!_usesPassword || _password.text.isNotEmpty);
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          8,
          24,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Delete your account?',
                  style: AppTypography.typeSection.copyWith(
                    color: scheme.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                name == null
                    ? "This deletes your account and everything in it. It "
                          "can't be undone."
                    : "This deletes your account and $name's profile, with "
                          'every questionnaire, result, focus area, activity '
                          "plan and practice history. It can't be undone.",
                style: body,
              ),
              const SizedBox(height: 10),
              Text(
                'We keep a record that consent was given, without your '
                'details. Backups clear within 30 days.',
                style: body,
              ),
              const SizedBox(height: 20),
              if (_usesPassword)
                AppTextField(
                  key: const ValueKey('delete-account-password'),
                  label: 'Enter your password to confirm',
                  controller: _password,
                  obscureText: true,
                  enabled: !_busy,
                  autofillHints: const [AutofillHints.password],
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() {}),
                )
              else
                Text("You'll confirm with $providerName first.", style: body),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: AppTypography.typeCaption.copyWith(
                    color: AppColors.error,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              AppButton.destructive(
                key: const ValueKey('delete-account-go'),
                label: 'Delete account',
                isLoading: _busy,
                onPressed: canDelete ? _delete : null,
              ),
              const SizedBox(height: 8),
              AppButton.tertiary(
                label: 'Cancel',
                expand: true,
                onPressed: _busy
                    ? null
                    : () => Navigator.of(context).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
