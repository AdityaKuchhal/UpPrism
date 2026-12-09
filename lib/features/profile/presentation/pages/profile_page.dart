import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/monitoring/analytics_event.dart';
import '../../../../core/monitoring/analytics_service.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../onboarding/data/child_repository.dart';
import '../../../onboarding/domain/models/child_model.dart';
import '../../../onboarding/presentation/providers/onboarding_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

// Bottom-nav tab (see lib/core/router/app_shell.dart) — no back button.
// Sign-out below doesn't need an explicit navigation call: route_guards.dart
// redirects to /sign-in the instant authProvider flips to unauthenticated.
class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final child = ref.watch(childNotifierProvider);
    return Scaffold(
      backgroundColor: scheme.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppConstants.defaultPadding),
          child: Column(
            children: [
              // Child card (FT-020). The rest of this screen is rebuilt to
              // the V2 deck in FT-053.
              Semantics(
                header: true,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Profile',
                    style: AppTypography.typeDisplay.copyWith(
                      color: scheme.textPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.space4),
              if (child != null) _ChildCard(child: child),

              const SizedBox(height: 24),

              // Profile Options
              Expanded(
                child: ListView(
                  children: [
                    _buildProfileOption(
                      context,
                      'Assessment History',
                      Icons.history,
                      () {},
                    ),
                    _buildProfileOption(
                      context,
                      'Settings',
                      Icons.settings,
                      () {},
                    ),
                    _buildProfileOption(
                      context,
                      'Help & Support',
                      Icons.help_outline,
                      () {},
                    ),
                    _buildProfileOption(
                      context,
                      'Privacy Policy',
                      Icons.privacy_tip,
                      () {},
                    ),
                    _buildProfileOption(
                      context,
                      'Terms of Service',
                      Icons.description,
                      () {},
                    ),
                    const SizedBox(height: 24),
                    _buildProfileOption(
                      context,
                      'Sign Out',
                      Icons.logout,
                      () {
                        // Fired synchronously before the async signOut()
                        // call, not after — route_guards.dart redirects to
                        // /sign-in the instant authProvider flips
                        // unauthenticated, which can tear this widget down
                        // before an awaited post-signOut callback runs.
                        ref.read(analyticsServiceProvider).capture(const SignoutCompleted());
                        ref.read(analyticsServiceProvider).reset();
                        ref.read(authProvider.notifier).signOut();
                      },
                      isDestructive: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileOption(
    BuildContext context,
    String title,
    IconData icon,
    VoidCallback onTap, {
    bool isDestructive = false,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.border,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
        leading: Icon(
          icon,
          color: isDestructive ? AppColors.error : AppColors.primary,
        ),
        title: Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: isDestructive ? AppColors.error : AppColors.textPrimary,
                fontWeight: FontWeight.w500,
              ),
        ),
        trailing: Icon(
          Icons.arrow_forward_ios,
          size: 16,
          color: AppColors.textSecondary,
        ),
        onTap: onTap,
      ),
      ),
    );
  }
}

/// Avatar, name, age and Edit, as on the V2 deck Profile tab.
class _ChildCard extends ConsumerWidget {
  final ChildModel child;
  const _ChildCard({required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final age = ChildAge.of(child.dateOfBirth, DateTime.now());
    final initial =
        child.name.isEmpty ? '?' : child.name.characters.first.toUpperCase();
    return Row(
      children: [
        ExcludeSemantics(
          child: Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            padding: const EdgeInsets.all(AppSpacing.space3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [scheme.primary, scheme.primaryStrong],
              ),
            ),
            child: FittedBox(
              child: Text(
                initial,
                style: AppTypography.typeTitle.copyWith(
                  color: scheme.onPrimary,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.space4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                child.name,
                style: AppTypography.typeTitle.copyWith(
                  color: scheme.textPrimary,
                ),
              ),
              if (age != null)
                Text(
                  age.label,
                  style: AppTypography.typeBody.copyWith(
                    color: scheme.textSecondary,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.space2),
        Semantics(
          button: true,
          label: 'Edit ${child.name}',
          excludeSemantics: true,
          child: Material(
            color: scheme.surface,
            shape: const StadiumBorder(),
            child: InkWell(
              key: const ValueKey('edit-child'),
              customBorder: const StadiumBorder(),
              onTap: () => context.push(AppRoutes.editChild),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.space5,
                  ),
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      'Edit',
                      style: AppTypography.typeButton.copyWith(
                        color: scheme.primary,
                      ),
                    ),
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
