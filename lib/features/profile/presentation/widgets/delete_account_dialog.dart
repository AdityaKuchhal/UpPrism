import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/buttons/app_button.dart';
import '../../../../core/widgets/inputs/app_text_field.dart';
import '../../../auth/data/auth_gateway.dart';
import '../../../auth/domain/auth_failure.dart';
import '../../data/account_repository.dart';

/// Opened by holding Delete account (FT-055). Says what goes and what
/// stays (Security and Access 7.1); the only control besides Cancel is
/// the password field, which checks itself: a pause in typing (or Return)
/// signs in again with what's there, and the right password starts a
/// short countdown, then the deletion. Google and Apple accounts confirm
/// with their provider as soon as it opens. Cancel works until the
/// countdown ends. Pops true once the account is gone; the caller signs
/// out.
class DeleteAccountDialog extends ConsumerStatefulWidget {
  /// The child's name, when there is one, for the wording.
  final String? childName;

  const DeleteAccountDialog({super.key, this.childName});

  /// Typing pause before the password is checked.
  static const checkDelay = Duration(milliseconds: 800);

  /// Seconds between the right password and the deletion, so a password
  /// manager filling the field can still be cancelled.
  static const countdownSeconds = 3;

  @override
  ConsumerState<DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

enum _Stage { entering, checking, countdown, deleting }

class _DeleteAccountDialogState extends ConsumerState<DeleteAccountDialog> {
  final _password = TextEditingController();
  Timer? _debounce;
  Timer? _ticker;
  _Stage _stage = _Stage.entering;
  int _left = DeleteAccountDialog.countdownSeconds;
  String? _error;

  /// The text last sent to be checked, so a stale answer is ignored.
  String? _checked;

  static const _failed =
      "Couldn't delete your account, so nothing was removed. Check your "
      'connection and try again.';

  String get _provider =>
      ref.read(authGatewayProvider).currentUserProvider ?? 'email';

  bool get _usesPassword => _provider == 'email';

  String get _providerName => _provider == 'apple' ? 'Apple' : 'Google';

  @override
  void initState() {
    super.initState();
    if (!_usesPassword) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _confirmProvider());
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ticker?.cancel();
    _password.dispose();
    super.dispose();
  }

  void _changed(String text) {
    _debounce?.cancel();
    if (_error != null) setState(() => _error = null);
    if (text.isEmpty) return;
    _debounce = Timer(DeleteAccountDialog.checkDelay, () => _check(text));
  }

  void _submitted(String text) {
    _debounce?.cancel();
    if (text.isNotEmpty) _check(text);
  }

  Future<void> _check(String text) async {
    if (_stage != _Stage.entering || text == _checked) return;
    final email = ref.read(authGatewayProvider).currentUserEmail;
    if (email == null) {
      setState(() => _error = _failed);
      return;
    }
    _checked = text;
    setState(() => _stage = _Stage.checking);
    try {
      await ref.read(authGatewayProvider).signIn(email: email, password: text);
      if (!mounted) return;
      _startCountdown();
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _Stage.entering;
        // Only speak for what's still in the field.
        if (_password.text != text) return;
        _error = e.code == AuthFailure.wrongCredentials.code
            ? "That's not your password."
            : e.code == AuthFailure.tooManyRequests.code
            ? e.message
            : _failed;
      });
      // They kept typing while it checked: check the newer text too.
      if (_password.text != text && _password.text.isNotEmpty) {
        _changed(_password.text);
      }
    } catch (e) {
      debugPrint('Checking the password failed: ${e.runtimeType}');
      if (!mounted) return;
      setState(() {
        _stage = _Stage.entering;
        _error = _failed;
      });
    }
  }

  Future<void> _confirmProvider() async {
    final gateway = ref.read(authGatewayProvider);
    setState(() => _stage = _Stage.checking);
    try {
      final outcome = _provider == 'apple'
          ? await gateway.signInWithApple()
          : await gateway.signInWithGoogle();
      if (!mounted) return;
      if (outcome == ProviderOutcome.cancelled) {
        setState(() {
          _stage = _Stage.entering;
          _error =
              'Not confirmed, so nothing was removed. Cancel and hold '
              'again to try again.';
        });
        return;
      }
      _startCountdown();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _Stage.entering;
        _error = _failed;
      });
    }
  }

  void _startCountdown() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _stage = _Stage.countdown;
      _left = DeleteAccountDialog.countdownSeconds;
      _error = null;
    });
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (_left > 1) {
        setState(() => _left--);
      } else {
        t.cancel();
        _delete();
      }
    });
  }

  Future<void> _delete() async {
    setState(() => _stage = _Stage.deleting);
    try {
      await ref.read(accountRepositoryProvider).deleteAccount();
      if (mounted) Navigator.of(context).pop(true);
    } on ReauthRequired {
      if (!mounted) return;
      _reset("Please confirm it's you again.");
    } catch (e) {
      debugPrint('Deleting the account failed: ${e.runtimeType}');
      if (!mounted) return;
      _reset(_failed);
    }
  }

  void _reset(String error) {
    setState(() {
      _stage = _Stage.entering;
      _checked = null;
      _error = error;
    });
  }

  void _cancel() {
    _debounce?.cancel();
    _ticker?.cancel();
    Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final body = AppTypography.typeBody.copyWith(color: scheme.textSecondary);
    final danger = scheme.isDark ? AppColors.errorDark : AppColors.error;
    final name = widget.childName;

    final String? status = switch (_stage) {
      _Stage.checking => _usesPassword ? 'Checking…' : null,
      _Stage.countdown => 'Deleting in $_left…',
      _Stage.deleting => 'Deleting your account…',
      _Stage.entering => _error,
    };
    final statusColor = _stage == _Stage.checking
        ? scheme.textSecondary
        : danger;

    return PopScope(
      canPop: _stage != _Stage.deleting,
      child: Dialog(
        backgroundColor: scheme.surface,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.xlRadius),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.space6),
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
                  label: 'Enter your password to delete your account',
                  controller: _password,
                  obscureText: true,
                  enabled:
                      _stage == _Stage.entering || _stage == _Stage.checking,
                  autofillHints: const [AutofillHints.password],
                  textInputAction: TextInputAction.done,
                  onChanged: _changed,
                  onSubmitted: _submitted,
                )
              else if (_stage == _Stage.checking)
                Text("Confirm with $_providerName to delete it.", style: body),
              Semantics(
                liveRegion: true,
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 160),
                  alignment: Alignment.topCenter,
                  child: status == null
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            status,
                            key: const ValueKey('delete-account-status'),
                            style: AppTypography.typeCaption.copyWith(
                              color: statusColor,
                              fontWeight: _stage == _Stage.countdown
                                  ? FontWeight.w700
                                  : null,
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 20),
              AppButton.secondary(
                key: const ValueKey('delete-account-cancel'),
                label: 'Cancel',
                onPressed: _stage == _Stage.deleting ? null : _cancel,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
