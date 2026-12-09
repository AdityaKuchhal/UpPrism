import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/buttons/app_icon_button.dart';
import '../../../../core/widgets/cards/raised_surface.dart';
import 'auth_layout.dart';

/// The single-purpose auth screens after the main card (Forgot password,
/// Reset password): back button, icon tile, centred title and body, an
/// optional card, then anything below it. Same look as Verify email.
class AuthStepScaffold extends ConsumerWidget {
  final IconData icon;
  final String title;
  final Widget body;
  final Widget? card;
  final List<Widget> below;

  /// Pinned to the bottom when there's room.
  final Widget? footer;

  /// No back button when null.
  final VoidCallback? onBack;

  const AuthStepScaffold({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.card,
    this.below = const [],
    this.footer,
    this.onBack,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);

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
                      SizedBox(
                        height: 48,
                        child: onBack == null
                            ? null
                            : Row(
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
                                      onPressed: onBack,
                                    ),
                                  ),
                                ],
                              ),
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
                                icon,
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
                          title,
                          textAlign: TextAlign.center,
                          style: AppTypography.typeTitle.copyWith(
                            color: scheme.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.space2),
                      DefaultTextStyle.merge(
                        textAlign: TextAlign.center,
                        style: AppTypography.typeBody.copyWith(
                          color: scheme.textSecondary,
                        ),
                        child: body,
                      ),
                      if (card != null) ...[
                        const SizedBox(height: AppSpacing.space6),
                        AuthCard(child: card!),
                      ],
                      ...below,
                      const Spacer(),
                      if (footer != null) ...[
                        const SizedBox(height: AppSpacing.space6),
                        Center(child: footer),
                      ],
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

/// An inline error (or neutral note) under a form, read out when it
/// appears.
class AuthFormMessage extends ConsumerWidget {
  final String text;
  final bool isError;

  const AuthFormMessage(this.text, {super.key, this.isError = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final color = isError
        ? AppColors.statusFor(AppColors.error, isDark: scheme.isDark)
        : scheme.textSecondary;
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              isError
                  ? Icons.error_outline_rounded
                  : Icons.info_outline_rounded,
              size: 16,
              color: color,
            ),
          ),
          const SizedBox(width: AppSpacing.space2),
          Expanded(
            child: Text(
              text,
              textAlign: TextAlign.start,
              style: AppTypography.typeCaption.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
