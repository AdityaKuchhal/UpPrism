import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/monitoring/analytics_event.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/buttons/app_button.dart';
import '../../../../core/widgets/buttons/app_icon_button.dart';
import '../../../../core/widgets/cards/raised_surface.dart';
import '../../../../core/widgets/inputs/code_input.dart';
import '../../data/auth_gateway.dart';
import '../../domain/auth_failure.dart';
import '../auth_handoff.dart';
import '../widgets/auth_layout.dart';

/// Verify email (FT-011, deck 2-6): the parent types the 6-digit code from
/// the sign-up email. Wrong/expired codes show A-03 under the boxes; after
/// [maxAttempts] misses the boxes lock for [lockDuration].
class EmailVerificationPage extends ConsumerStatefulWidget {
  final String email;

  /// Send a fresh code as soon as the screen opens. Used when an unverified
  /// parent tries to sign in (A-02) and has no code in hand.
  final bool sendOnOpen;

  const EmailVerificationPage({
    super.key,
    required this.email,
    this.sendOnOpen = false,
  });

  static const maxAttempts = 5;
  static const lockDuration = Duration(seconds: 60);
  static const resendCooldown = Duration(seconds: 60);

  @override
  ConsumerState<EmailVerificationPage> createState() =>
      _EmailVerificationPageState();
}

class _EmailVerificationPageState extends ConsumerState<EmailVerificationPage> {
  final _code = TextEditingController();
  final _focus = FocusNode();

  bool _verifying = false;
  bool _resending = false;
  AuthFailure? _failure;
  String? _notice;
  int _failedAttempts = 0;

  // Seconds left on each countdown; a one-second ticker runs while either
  // is above zero.
  Timer? _ticker;
  int _resendIn = 0;
  int _lockedFor = 0;

  @override
  void initState() {
    super.initState();
    _code.addListener(_onCodeEdited);
    if (widget.sendOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _resend());
    } else {
      // A code was just sent by Create account.
      _startResendCooldown();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _code.removeListener(_onCodeEdited);
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  // ── Timers ─────────────────────────────────────────────────────────────────

  void _startResendCooldown() {
    _resendIn = EmailVerificationPage.resendCooldown.inSeconds;
    _ensureTicker();
  }

  void _lock() {
    _lockedFor = EmailVerificationPage.lockDuration.inSeconds;
    _ensureTicker();
  }

  void _ensureTicker() {
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (_resendIn > 0) _resendIn--;
        if (_lockedFor > 0) {
          _lockedFor--;
          if (_lockedFor == 0) {
            _failedAttempts = 0;
            _failure = null;
          }
        }
      });
      if (_resendIn == 0 && _lockedFor == 0) {
        _ticker?.cancel();
        _ticker = null;
      }
    });
  }

  bool get _locked => _lockedFor > 0;

  // ── Actions ────────────────────────────────────────────────────────────────

  String _lastCode = '';

  void _onCodeEdited() {
    // Selection changes fire this too; only a text change counts.
    if (_code.text == _lastCode) return;
    _lastCode = _code.text;
    // Typing again clears the old error so the boxes go back to normal.
    setState(() {
      if (_failure != null && _failure != AuthFailure.tooManyCodeAttempts) {
        _failure = null;
      }
    });
  }

  Future<void> _verify() async {
    final code = _code.text;
    if (_verifying || _locked || code.length != CodeInput.length) return;
    setState(() {
      _verifying = true;
      _failure = null;
      _notice = null;
    });

    try {
      await ref
          .read(authGatewayProvider)
          .verifySignupCode(email: widget.email, code: code);
      if (!mounted) return;
      await completeAuthHandoff(
        context,
        ref,
        event: const SignupCompleted(method: 'email'),
      );
    } on AuthFailure catch (f) {
      if (!mounted) return;
      _onVerifyFailed(f);
    }
  }

  void _onVerifyFailed(AuthFailure f) {
    var failure = f;
    if (f.code == 'A-03') {
      _failedAttempts++;
      if (_failedAttempts >= EmailVerificationPage.maxAttempts) {
        failure = AuthFailure.tooManyCodeAttempts;
        _lock();
      }
    } else if (f == AuthFailure.tooManyRequests) {
      // The server's own limiter: same lock as ours.
      failure = AuthFailure.tooManyCodeAttempts;
      _lock();
    }

    setState(() {
      _verifying = false;
      _failure = failure;
    });

    // Select the digits so typing the next try replaces them.
    _code.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _code.text.length,
    );
    if (!_locked) _focus.requestFocus();
  }

  Future<void> _resend() async {
    if (_resending || _resendIn > 0) return;
    setState(() {
      _resending = true;
      _notice = null;
      if (_failure?.field == AuthField.form) _failure = null;
    });
    try {
      await ref.read(authGatewayProvider).resendSignupCode(email: widget.email);
      if (!mounted) return;
      _code.clear();
      setState(() {
        _resending = false;
        _notice = 'We sent a new code. Check your inbox.';
        if (_failure == AuthFailure.wrongOrExpiredCode) _failure = null;
      });
      _startResendCooldown();
    } on AuthFailure catch (f) {
      if (!mounted) return;
      setState(() {
        _resending = false;
        _failure = f.field == AuthField.code
            ? f
            : AuthFailure(f.code, f.message, field: AuthField.form);
      });
      // Rate-limited: don't let them hammer it.
      if (f.code == AuthFailure.tooManyRequests.code) _startResendCooldown();
    }
  }

  void _useDifferentEmail() => context.go(AppRoutes.signUp);

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.signUp);
    }
  }

  // ── UI ─────────────────────────────────────────────────────────────────────

  String _mmss(Duration d) {
    final s = d.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final errorColor = AppColors.statusFor(
      AppColors.error,
      isDark: scheme.isDark,
    );
    final resendIn = _resendIn > 0 ? Duration(seconds: _resendIn) : null;
    final lockIn = _lockedFor > 0 ? Duration(seconds: _lockedFor) : null;
    final canVerify =
        _code.text.length == CodeInput.length && !_locked && !_verifying;
    final email = widget.email.trim();

    return Scaffold(
      backgroundColor: scheme.background,
      body: AuthBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.space6,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: AppSpacing.space2),
                      // A Row, not Align: AppIconButton centres itself in
                      // whatever width it's given.
                      Row(
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: scheme.border),
                            ),
                            child: AppIconButton(
                              icon: Icons.arrow_back_rounded,
                              semanticLabel: 'Back',
                              shape: AppIconButtonShape.circular,
                              background: scheme.surface,
                              onPressed: _back,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.space6),
                      Center(
                        child: SizedBox(
                          width: 64,
                          height: 64,
                          child: RaisedSurface(
                            borderRadius: const BorderRadius.all(
                              Radius.circular(20),
                            ),
                            child: Center(
                              child: Icon(
                                Icons.mail_outline_rounded,
                                size: 30,
                                color: scheme.onPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.space6),
                      Semantics(
                        header: true,
                        child: Text(
                          'Verify your email',
                          textAlign: TextAlign.center,
                          style: AppTypography.typeTitle.copyWith(
                            color: scheme.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.space2),
                      Text.rich(
                        TextSpan(
                          text: 'Enter the 6-digit code we sent to ',
                          children: [
                            TextSpan(
                              text: email.isEmpty ? 'your email' : email,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: scheme.textPrimary,
                              ),
                            ),
                            const TextSpan(text: '.'),
                          ],
                        ),
                        textAlign: TextAlign.center,
                        style: AppTypography.typeBody.copyWith(
                          color: scheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.space6),
                      AuthCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            CodeInput(
                              controller: _code,
                              focusNode: _focus,
                              hasError: _failure?.field == AuthField.code,
                              enabled: !_locked && !_verifying,
                              onCompleted: (_) => _verify(),
                            ),
                            if (_failure != null) ...[
                              const SizedBox(height: AppSpacing.space3),
                              Semantics(
                                liveRegion: true,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Icon(
                                        Icons.error_outline_rounded,
                                        size: 16,
                                        color: errorColor,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.space2),
                                    Expanded(
                                      child: Text(
                                        lockIn != null
                                            ? '${_failure!.message} (${_mmss(lockIn)})'
                                            : _failure!.message,
                                        style: AppTypography.typeCaption
                                            .copyWith(color: errorColor),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ] else if (_notice != null) ...[
                              const SizedBox(height: AppSpacing.space3),
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  _notice!,
                                  textAlign: TextAlign.center,
                                  style: AppTypography.typeCaption.copyWith(
                                    color: scheme.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: AppSpacing.space5),
                            AppButton.primary(
                              label: 'Verify',
                              isLoading: _verifying,
                              onPressed: canVerify ? _verify : null,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.space5),
                      _ResendLine(
                        remaining: resendIn,
                        sending: _resending,
                        format: _mmss,
                        onResend: _resend,
                      ),
                      const Spacer(),
                      const SizedBox(height: AppSpacing.space6),
                      Center(
                        child: AppButton.tertiary(
                          label: 'Use a different email',
                          onPressed: _useDifferentEmail,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.space4),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Didn't get it? Resend in 0:42" → "Didn't get it? Resend code".
class _ResendLine extends ConsumerWidget {
  final Duration? remaining;
  final bool sending;
  final String Function(Duration) format;
  final VoidCallback onResend;

  const _ResendLine({
    required this.remaining,
    required this.sending,
    required this.format,
    required this.onResend,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final style = AppTypography.typeBody.copyWith(color: scheme.textSecondary);
    final waiting = remaining != null;

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Didn’t get it? ', style: style),
        if (waiting)
          Text(
            'Resend in ${format(remaining!)}',
            style: style
                .merge(AppTypography.tabular)
                .copyWith(color: scheme.textMuted, fontWeight: FontWeight.w600),
          )
        else
          Semantics(
            button: true,
            child: InkWell(
              onTap: sending ? null : onResend,
              borderRadius: AppRadius.smRadius,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    sending ? 'Sending…' : 'Resend code',
                    style: style.copyWith(
                      color: scheme.primaryStrong,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
