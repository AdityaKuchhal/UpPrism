import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/buttons/app_button.dart';
import '../../../auth/data/auth_gateway.dart';
import '../../../auth/domain/auth_failure.dart';
import '../../../auth/presentation/widgets/auth_step_scaffold.dart';
import '../../data/consent_repository.dart';

/// "Before we begin" (FT-017, Frontend Spec v3 Consent): three required
/// acknowledgements, one optional opt-in, then the child profile. Nothing
/// about the child exists until this is accepted; "Not now" signs out.
class ConsentPage extends ConsumerStatefulWidget {
  const ConsentPage({super.key});

  @override
  ConsumerState<ConsentPage> createState() => _ConsentPageState();
}

class _ConsentPageState extends ConsumerState<ConsentPage> {
  bool _notDiagnosis = false;
  bool _childInfo = false;
  bool _termsPrivacy = false;
  bool _summaries = false;

  bool _saving = false;
  String? _error;

  bool get _allRequired => _notDiagnosis && _childInfo && _termsPrivacy;

  Future<void> _agree() async {
    if (!_allRequired || _saving) return;
    final userId = ref.read(authGatewayProvider).currentUserId;
    if (userId == null) return _notNow();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(consentRepositoryProvider).accept(userId, {
        ...ConsentDocument.required,
        if (_summaries) ConsentDocument.aiProcessing,
      });
      if (mounted) context.go(AppRoutes.onboardingChildProfile);
    } catch (e) {
      debugPrint('Saving consent failed: ${e.runtimeType}');
      if (mounted) setState(() => _error = AuthFailure.network.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _notNow() async {
    await ref.read(authGatewayProvider).signOut();
    if (mounted) context.go(AppRoutes.signIn);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return AuthStepScaffold(
      icon: Icons.verified_user_outlined,
      title: 'Before we begin',
      body: const Text(
        'Please read and accept these before you tell us about your child.',
      ),
      card: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ConsentRow(
            key: const ValueKey('consent-not-diagnosis'),
            title: 'Support, not a diagnosis',
            body:
                'UpPrism suggests everyday activities to support your child. '
                'It doesn’t diagnose anything or replace your doctor, '
                'therapist or other professionals.',
            value: _notDiagnosis,
            onChanged: (v) => setState(() => _notDiagnosis = v),
          ),
          _ConsentRow(
            key: const ValueKey('consent-child-info'),
            title: 'Your child’s information',
            body:
                'We keep what you tell us about your child private and use '
                'it only to tailor activities. You can download or delete '
                'it at any time.',
            value: _childInfo,
            onChanged: (v) => setState(() => _childInfo = v),
          ),
          _ConsentRow(
            key: const ValueKey('consent-terms'),
            title: 'Terms and privacy',
            body: 'I agree to the Terms of Service and Privacy Policy.',
            value: _termsPrivacy,
            onChanged: (v) => setState(() => _termsPrivacy = v),
          ),
          Padding(
            padding: const EdgeInsets.only(
              top: AppSpacing.space4,
              bottom: AppSpacing.space1,
            ),
            child: Divider(height: 1, color: scheme.border),
          ),
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.space3),
            child: Text(
              'Optional',
              style: AppTypography.typeCaption.copyWith(
                color: scheme.textMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          _ConsentRow(
            key: const ValueKey('consent-summaries'),
            title: 'Plain-language summaries',
            body:
                'Let AI write a simple summary of your child’s results. '
                'Names and identifying details are removed first.',
            value: _summaries,
            onChanged: (v) => setState(() => _summaries = v),
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.space3),
            AuthFormMessage(_error!),
          ],
          const SizedBox(height: AppSpacing.space4),
          AppButton.primary(
            label: 'Agree and continue',
            isLoading: _saving,
            onPressed: _allRequired && !_saving ? _agree : null,
          ),
        ],
      ),
      footer: AppButton.tertiary(
        label: 'Not now',
        onPressed: _saving ? null : _notNow,
      ),
    );
  }
}

/// A checkbox with a bold title and a secondary description; the whole
/// row is the tap target.
class _ConsentRow extends ConsumerWidget {
  final String title;
  final String body;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ConsentRow({
    super.key,
    required this.title,
    required this.body,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return MergeSemantics(
      child: InkWell(
        borderRadius: AppRadius.smRadius,
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.space3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: Checkbox(
                  value: value,
                  onChanged: (v) => onChanged(v ?? false),
                  activeColor: scheme.primary,
                  side: BorderSide(color: scheme.border, width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadius.smRadius,
                  ),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              const SizedBox(width: AppSpacing.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.typeBody.copyWith(
                        color: scheme.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      body,
                      style: AppTypography.typeCaption.copyWith(
                        color: scheme.textSecondary,
                      ),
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
}
