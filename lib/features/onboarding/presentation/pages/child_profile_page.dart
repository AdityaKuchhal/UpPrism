import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/monitoring/analytics_event.dart';
import '../../../../core/monitoring/analytics_service.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/router/route_guards.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/buttons/app_button.dart';
import '../../../../core/widgets/chips/app_chip.dart';
import '../../../../core/widgets/inputs/app_text_field.dart';
import '../../../auth/data/auth_gateway.dart';
import '../../../auth/presentation/widgets/auth_step_scaffold.dart';
import '../../data/child_repository.dart';
import '../../domain/models/child_model.dart';
import '../providers/onboarding_provider.dart';

typedef DatePicker = Future<DateTime?> Function(
  BuildContext context,
  DateTime? current,
);

/// "About your child" (FT-018, Frontend Spec v3 Child profile): name or
/// nickname, date of birth with a live age confirmation, optional gender,
/// relationship. Saves through one trusted call that also makes this
/// parent the owner, then goes on to the check-in.
class ChildProfilePage extends ConsumerStatefulWidget {
  /// Test seam for the platform date picker.
  final DatePicker? pickDate;

  const ChildProfilePage({super.key, this.pickDate});

  @override
  ConsumerState<ChildProfilePage> createState() => _ChildProfilePageState();
}

class _ChildProfilePageState extends ConsumerState<ChildProfilePage> {
  static const _required = 'This field is required.';
  static const _invalidDob = 'Enter a valid date of birth.';
  static const _unsupportedAge =
      'This version currently supports children ages 1 to 5.';
  static const _saveFailed =
      'We couldn\'t save this yet. Check your connection and try again.';

  // One id per form: a second tap or a retry creates nothing new (C-05).
  final _childId = const Uuid().v4();
  final _name = TextEditingController();
  DateTime? _dob;
  ChildGender? _gender;
  CaregiverRelationship? _relationship;

  bool _submitted = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  ChildAge? get _age => _dob == null ? null : ChildAge.of(_dob!, DateTime.now());

  String? get _nameError =>
      _submitted && _name.text.trim().isEmpty ? _required : null;

  String? get _dobError {
    if (_dob == null) return _submitted ? _required : null;
    final age = _age;
    if (age == null) return _invalidDob;
    if (!age.isSupported) return _unsupportedAge;
    return null;
  }

  String? get _relationshipError =>
      _submitted && _relationship == null ? _required : null;

  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      _dob != null &&
      (_age?.isSupported ?? false) &&
      _relationship != null;

  Future<void> _chooseDob() async {
    final picked = await (widget.pickDate ?? _platformPicker)(context, _dob);
    if (picked != null && mounted) setState(() => _dob = picked);
  }

  static Future<DateTime?> _platformPicker(
    BuildContext context,
    DateTime? current,
  ) {
    final now = DateTime.now();
    return showDatePicker(
      context: context,
      initialDate: current ?? DateTime(now.year - 2, now.month, now.day),
      // A little past the supported range so an older child gets the
      // supported-ages message rather than a date they can't pick.
      firstDate: DateTime(now.year - 8),
      lastDate: now,
      helpText: 'Date of birth',
    );
  }

  Future<void> _continue() async {
    if (_saving) return;
    setState(() {
      _submitted = true;
      _error = null;
    });
    if (!_valid) return;

    final userId = ref.read(authGatewayProvider).currentUserId;
    if (userId == null) return;

    final child = NewChild(
      id: _childId,
      preferredName: _name.text.trim(),
      dateOfBirth: _dob!,
      gender: _gender,
      relationship: _relationship!,
    );

    setState(() => _saving = true);
    try {
      final id = await ref.read(childRepositoryProvider).create(child);
      final now = DateTime.now();
      final age = _age!;
      ref.read(childNotifierProvider.notifier).setChild(
            ChildModel(
              id: id,
              parentId: userId,
              name: child.preferredName,
              dateOfBirth: child.dateOfBirth,
              gender: _gender?.label ?? '',
              ageGroup: '${age.years}-${age.years + 1}',
              relationship: _relationship!.label,
              createdAt: now,
              updatedAt: now,
            ),
          );
      ref.read(onboardingCompleteCacheProvider.notifier).invalidate(userId);
      ref.read(analyticsServiceProvider).capture(const ChildProfileCreated());
      if (mounted) context.go(AppRoutes.onboardingAssessment);
    } catch (e) {
      // Ids only in logs; never the child's name or date of birth.
      debugPrint('Saving child profile failed: ${e.runtimeType}');
      if (mounted) setState(() => _error = _saveFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final age = _age;
    final name = _name.text.trim();

    return AuthStepScaffold(
      icon: Icons.face_outlined,
      title: 'About your child',
      body: const Text(
        'We use their age to choose questions and activities that fit.',
      ),
      card: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            key: const ValueKey('child-name'),
            label: 'Name or nickname',
            hint: 'What do you call them?',
            helperText: 'Only you will see this',
            errorText: _nameError,
            controller: _name,
            prefixIcon: Icons.sentiment_satisfied_alt_outlined,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            enabled: !_saving,
          ),
          const SizedBox(height: AppSpacing.space4),
          _FieldLabel('Date of birth'),
          _DobField(
            text: _dob == null ? null : DateFormat.yMMMd().format(_dob!),
            hasError: _dobError != null,
            onTap: _saving ? null : _chooseDob,
          ),
          if (_dobError != null)
            _Note(text: _dobError!, isError: true)
          else if (age != null)
            _Note(
              key: const ValueKey('child-age'),
              text: '${name.isEmpty ? 'Your child' : name} is ${age.label}. '
                  'Questions will match this age.',
            ),
          const SizedBox(height: AppSpacing.space4),
          _FieldLabel('Gender (optional)'),
          Wrap(
            spacing: AppSpacing.space2,
            runSpacing: AppSpacing.space2,
            children: [
              for (final g in ChildGender.values)
                AppFilterChip(
                  label: g.label,
                  selected: _gender == g,
                  onChanged: _saving
                      ? null
                      : (on) => setState(() => _gender = on ? g : null),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.space4),
          _FieldLabel('I am the child’s'),
          Wrap(
            spacing: AppSpacing.space2,
            runSpacing: AppSpacing.space2,
            children: [
              for (final r in CaregiverRelationship.values)
                AppFilterChip(
                  label: r.label,
                  selected: _relationship == r,
                  onChanged: _saving
                      ? null
                      : (_) => setState(() => _relationship = r),
                ),
            ],
          ),
          if (_relationshipError != null)
            _Note(text: _relationshipError!, isError: true),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.space3),
            AuthFormMessage(_error!),
          ],
          const SizedBox(height: AppSpacing.space5),
          AppButton.primary(
            label: 'Continue',
            isLoading: _saving,
            onPressed: _saving ? null : _continue,
          ),
        ],
      ),
      below: [
        Text(
          'This is a starting point for activities, not a diagnosis.',
          textAlign: TextAlign.center,
          style: AppTypography.typeCaption.copyWith(color: scheme.textMuted),
        ),
      ],
    );
  }
}

class _FieldLabel extends ConsumerWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.space2),
      child: Text(
        text,
        style: AppTypography.typeLabel.copyWith(
          color: scheme.textSecondary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _DobField extends ConsumerWidget {
  final String? text;
  final bool hasError;
  final VoidCallback? onTap;

  const _DobField({required this.text, required this.hasError, this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    return Semantics(
      button: true,
      label: 'Date of birth',
      value: text,
      child: InkWell(
        key: const ValueKey('child-dob'),
        borderRadius: AppRadius.mdRadius,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.space4,
            vertical: AppSpacing.space4,
          ),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: AppRadius.mdRadius,
            border: Border.all(
              color: hasError
                  ? AppColors.statusFor(AppColors.error, isDark: scheme.isDark)
                  : scheme.border,
              width: hasError ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.calendar_today_outlined,
                  size: 20, color: scheme.textMuted),
              const SizedBox(width: AppSpacing.space3),
              Expanded(
                child: Text(
                  text ?? 'Select date of birth',
                  style: AppTypography.typeBody.copyWith(
                    color: text == null ? scheme.textMuted : scheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The age confirmation chip, or an inline error under a field.
class _Note extends ConsumerWidget {
  final String text;
  final bool isError;

  const _Note({super.key, required this.text, this.isError = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final color = isError
        ? AppColors.statusFor(AppColors.error, isDark: scheme.isDark)
        : scheme.primary;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.space2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.check_circle_outline,
            size: 18,
            color: color,
          ),
          const SizedBox(width: AppSpacing.space2),
          Expanded(
            child: Text(
              text,
              style: AppTypography.typeCaption.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
