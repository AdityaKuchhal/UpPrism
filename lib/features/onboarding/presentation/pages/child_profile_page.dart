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
import '../../../../core/widgets/buttons/app_back_button.dart';
import '../../../../core/widgets/buttons/app_button.dart';
import '../../../../core/widgets/chips/app_chip.dart';
import '../../../../core/widgets/inputs/app_text_field.dart';
import '../../../../core/services/navigation_service.dart';
import '../../../../core/widgets/overlays/app_bottom_sheet.dart';
import '../../../assessment/data/assessment_repository.dart';
import '../../../assessment/data/questionnaire_draft_store.dart';
import '../../../assessment/presentation/widgets/assessment_intro_sheet.dart';
import '../../../auth/data/auth_gateway.dart';
import '../../../auth/presentation/widgets/auth_layout.dart';
import '../../../auth/presentation/widgets/auth_step_scaffold.dart';
import '../../data/child_repository.dart';
import '../../domain/models/child_model.dart';
import '../providers/onboarding_provider.dart';
import '../widgets/delete_child_sheet.dart';
import '../../../../core/theme/app_icons.dart';

typedef DatePicker = Future<DateTime?> Function(
  BuildContext context,
  DateTime? current,
);

/// "About your child" (FT-018, Frontend Spec v3 Child profile): name or
/// nickname, date of birth with a live age confirmation, optional gender,
/// relationship. Saves through one trusted call that also makes this
/// parent the owner, then goes on to the check-in.
///
/// With [editing] it is the Edit form from the Profile child card
/// (FT-020): prefilled from the active child, saves changes and goes back.
class ChildProfilePage extends ConsumerStatefulWidget {
  /// Test seam for the platform date picker.
  final DatePicker? pickDate;
  final bool editing;

  const ChildProfilePage({super.key, this.pickDate, this.editing = false});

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
  late final String _childId;
  final _name = TextEditingController();
  DateTime? _dob;
  ChildGender? _gender;
  CaregiverRelationship? _relationship;

  /// The child being edited; null when creating.
  ChildModel? _original;

  @override
  void initState() {
    super.initState();
    // Editing from Profile, or back from the check-in with the child
    // already saved: either way, fill the form and update on Continue.
    final child = ref.read(childNotifierProvider);
    _original = child;
    _childId = child?.id ?? const Uuid().v4();
    if (child != null) {
      _name.text = child.name;
      _dob = child.dateOfBirth;
      _gender = ChildGender.fromValue(child.gender);
      _relationship = CaregiverRelationship.fromValue(child.relationship);
    }
  }

  bool _submitted = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  ChildAge? get _age =>
      _dob == null ? null : ChildAge.of(_dob!, DateTime.now());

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
    // Drop the name field's focus first, or the picker hands it back on
    // close and the keyboard pops up again.
    FocusManager.instance.primaryFocus?.unfocus();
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

  /// Consent is already saved, so there is no earlier step to return to:
  /// Back leaves onboarding the same way "Not now" does on consent.
  Future<void> _back() async {
    if (widget.editing) {
      context.canPop() ? context.pop() : context.go(AppRoutes.profile);
      return;
    }
    await ref.read(authGatewayProvider).signOut();
    if (mounted) context.go(AppRoutes.signIn);
  }

  /// "Before you start" over the saved profile (FT-021). Not now keeps the
  /// parent on this screen.
  Future<void> _offerIntro(NewChild child) async {
    final choice = await showAssessmentIntroSheet(
      context,
      childName: child.preferredName,
      gender: child.gender,
    );
    if (!mounted) return;
    switch (choice) {
      case AssessmentIntroChoice.start:
        await AssessmentIntroSeen.set(child.id);
        await beginCheckIn(ref, child.id);
        if (mounted) context.go(AppRoutes.onboardingAssessment);
      case AssessmentIntroChoice.notNow:
      case null:
        // Stay here with the saved details; Continue offers it again.
        break;
    }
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
    final original = _original;
    if (original != null) {
      try {
        await ref.read(childRepositoryProvider).update(child);
        ref
            .read(childNotifierProvider.notifier)
            .setChild(
              original.copyWith(
                name: child.preferredName,
                dateOfBirth: child.dateOfBirth,
                gender: child.gender?.value ?? '',
                ageGroup: _age!.legacyAgeGroup,
                relationship: child.relationship.value,
                updatedAt: DateTime.now(),
              ),
            );
      } catch (e) {
        debugPrint('Saving child edits failed: ${e.runtimeType}');
        if (mounted) setState(() => _error = _saveFailed);
        return;
      } finally {
        if (mounted) setState(() => _saving = false);
      }
      if (!mounted) return;
      if (widget.editing) {
        context.canPop() ? context.pop() : context.go(AppRoutes.profile);
      } else {
        // Onboarding: the next step is still the check-in.
        await _offerIntro(child);
      }
      return;
    }
    var saved = false;
    try {
      final id = await ref.read(childRepositoryProvider).create(child);
      final now = DateTime.now();
      final age = _age!;
      final created = ChildModel(
        id: id,
        parentId: userId,
        name: child.preferredName,
        dateOfBirth: child.dateOfBirth,
        gender: _gender?.value ?? '',
        ageGroup: age.legacyAgeGroup,
        relationship: _relationship!.value,
        createdAt: now,
        updatedAt: now,
      );
      ref.read(childNotifierProvider.notifier).setChild(created);
      // A second Continue (after Not now) updates instead of creating.
      _original = created;
      ref.read(onboardingCompleteCacheProvider.notifier).invalidate(userId);
      ref.read(analyticsServiceProvider).capture(const ChildProfileCreated());
      saved = true;
    } catch (e) {
      // Ids only in logs; never the child's name or date of birth.
      debugPrint('Saving child profile failed: ${e.runtimeType}');
      if (mounted) setState(() => _error = _saveFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (saved && mounted) await _offerIntro(child);
  }

  /// FT-054: confirm, delete on the server, then forget the child on this
  /// device and go home. The guard sends a parent with no child left to
  /// create one.
  Future<void> _confirmDelete() async {
    final child = _original;
    if (child == null) return;
    final deleted = await showAppBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      builder: (_) => DeleteChildSheet(childId: child.id, name: child.name),
    );
    if (deleted != true || !mounted) return;
    await QuestionnaireDraftStore.clear(child.id);
    await ref
        .read(themeNotifierProvider.notifier)
        .setFamilyOverride(child.id, null);
    if (!mounted) return;
    ref.read(activeAssessmentProvider.notifier).state = null;
    ref.read(childNotifierProvider.notifier).clearChild();
    final userId = ref.read(authGatewayProvider).currentUserId;
    if (userId != null) {
      ref.read(onboardingCompleteCacheProvider.notifier).invalidate(userId);
    }
    await NavigationService.loadActiveChildIfAny(ref);
    if (mounted) context.go(AppRoutes.home);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final age = _age;
    final name = _name.text.trim();
    final error = AppColors.statusFor(AppColors.error, isDark: scheme.isDark);

    return Scaffold(
      backgroundColor: scheme.background,
      body: AuthBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.space6,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: AppSpacing.space2),
                      Row(
                        children: [
                          AppBackButton(onPressed: _saving ? null : _back),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.space5),
                      Row(
                        children: [
                          _InitialAvatar(name: name),
                          const SizedBox(width: AppSpacing.space4),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Semantics(
                                  header: true,
                                  child: Text(
                                    widget.editing
                                        ? 'Edit details'
                                        : 'About your child',
                                    style: AppTypography.typeTitle.copyWith(
                                      color: scheme.textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.editing
                                      ? 'Past check-ins stay as they were.'
                                      : 'So the questions match their age.',
                                  style: AppTypography.typeBody.copyWith(
                                    color: scheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.space6),
                      const _FieldLabel('Name or nickname'),
                      AppTextField(
                        key: const ValueKey('child-name'),
                        helperText: 'Only you will see this',
                        errorText: _nameError,
                        controller: _name,
                        textInputAction: TextInputAction.done,
                        onChanged: (_) => setState(() {}),
                        enabled: !_saving,
                      ),
                      const SizedBox(height: AppSpacing.space4),
                      const _FieldLabel('Date of birth'),
                      _DobField(
                        text: _dob == null
                            ? null
                            : DateFormat('d MMMM y').format(_dob!),
                        hasError: _dobError != null,
                        onTap: _saving ? null : _chooseDob,
                      ),
                      if (_dobError != null)
                        _InlineError(_dobError!, color: error)
                      else if (age != null)
                        _AgeConfirmation(
                          key: const ValueKey('child-age'),
                          name: name.isEmpty ? 'Your child' : name,
                          age: age.label,
                          possessive: switch (_gender) {
                            ChildGender.girl => 'Her',
                            ChildGender.boy => 'His',
                            _ => 'Their',
                          },
                        ),
                      const SizedBox(height: AppSpacing.space5),
                      const _FieldLabel('Gender', optional: true),
                      Wrap(
                        spacing: AppSpacing.space2,
                        // Chips keep 5pt of tap room above and below,
                        // which already spaces the rows.
                        runSpacing: 0,
                        children: [
                          for (final g in ChildGender.values)
                            AppFilterChip(
                              label: g.label,
                              selected: _gender == g,
                              onChanged: _saving
                                  ? null
                                  : (on) =>
                                        setState(() => _gender = on ? g : null),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.space5),
                      _FieldLabel(
                        'Your relationship to '
                        '${name.isEmpty ? 'your child' : name}',
                      ),
                      Wrap(
                        spacing: AppSpacing.space2,
                        // Chips keep 5pt of tap room above and below,
                        // which already spaces the rows.
                        runSpacing: 0,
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
                        _InlineError(_relationshipError!, color: error),
                      if (_error != null) ...[
                        const SizedBox(height: AppSpacing.space4),
                        AuthFormMessage(_error!),
                      ],
                      const SizedBox(height: AppSpacing.space6),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.space6,
                  AppSpacing.space2,
                  AppSpacing.space6,
                  AppSpacing.space4,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppButton.primary(
                      label: widget.editing ? 'Save changes' : 'Continue',
                      trailingIcon: widget.editing ? null : AppIcons.arrowRight,
                      isLoading: _saving,
                      onPressed: _saving ? null : _continue,
                    ),
                    if (widget.editing && _original != null) ...[
                      const SizedBox(height: AppSpacing.space2),
                      Semantics(
                        button: true,
                        label: "Delete ${_original!.name}'s profile",
                        excludeSemantics: true,
                        child: TextButton(
                          key: const ValueKey('delete-child'),
                          onPressed: _saving ? null : _confirmDelete,
                          style: TextButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            foregroundColor: AppColors.error,
                          ),
                          child: Text(
                            "Delete ${_original!.name}'s profile",
                            textAlign: TextAlign.center,
                            style: AppTypography.typeButton.copyWith(
                              color: AppColors.error,
                            ),
                          ),
                        ),
                      ),
                    ],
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

class _InitialAvatar extends ConsumerWidget {
  final String name;
  const _InitialAvatar({required this.name});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final initial = name.isEmpty ? null : name.characters.first.toUpperCase();
    return ExcludeSemantics(
      child: Container(
        width: 64,
        height: 64,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: scheme.primaryTint,
          border: Border.all(color: scheme.surface, width: 3),
          boxShadow: [
            BoxShadow(
              color: scheme.primary.withValues(alpha: 0.15),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: initial == null
            ? Icon(AppIcons.smiley, size: 30, color: scheme.primary)
            // Decorative and a fixed-size circle: keep the letter inside it
            // at any text size.
            : Padding(
                padding: const EdgeInsets.all(AppSpacing.space3),
                child: FittedBox(
                  child: Text(
                    initial,
                    style: AppTypography.typeTitle.copyWith(
                      color: scheme.primary,
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _FieldLabel extends ConsumerWidget {
  final String text;
  final bool optional;
  const _FieldLabel(this.text, {this.optional = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final style = AppTypography.typeLabel.copyWith(
      color: scheme.textPrimary,
      fontWeight: FontWeight.w600,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.space2),
      child: Text.rich(
        TextSpan(
          text: text,
          style: style,
          children: [
            if (optional)
              TextSpan(
                text: ' (optional)',
                style: style.copyWith(
                  color: scheme.textSecondary,
                  fontWeight: FontWeight.w400,
                ),
              ),
          ],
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
      child: Material(
        color: scheme.surface,
        borderRadius: AppRadius.mdRadius,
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
              borderRadius: AppRadius.mdRadius,
              border: Border.all(
                color: hasError
                    ? AppColors.statusFor(
                        AppColors.error,
                        isDark: scheme.isDark,
                      )
                    : scheme.hairline,
                width: hasError ? 2 : 1,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    text ?? 'Select date of birth',
                    style: AppTypography.typeBody.copyWith(
                      color: text == null
                          ? scheme.textMuted
                          : scheme.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.space3),
                Icon(
                  AppIcons.calendarBlank,
                  size: 22,
                  color: scheme.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Maya is **2 years, 8 months**. Her questions will match this age."
class _AgeConfirmation extends ConsumerWidget {
  final String name;
  final String age;
  final String possessive;

  const _AgeConfirmation({
    super.key,
    required this.name,
    required this.age,
    required this.possessive,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final style = AppTypography.typeLabel.copyWith(color: scheme.textPrimary);
    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.space2),
      padding: const EdgeInsets.all(AppSpacing.space4),
      decoration: BoxDecoration(
        color: scheme.primaryTint,
        borderRadius: AppRadius.mdRadius,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(AppIcons.check, size: 18, color: scheme.primary),
          ),
          const SizedBox(width: AppSpacing.space3),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: style,
                children: [
                  TextSpan(text: '$name is '),
                  TextSpan(
                    text: age,
                    style: style.copyWith(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(
                    text: '. $possessive questions will match this age.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  final String text;
  final Color color;
  const _InlineError(this.text, {required this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.space2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(AppIcons.warningCircle, size: 18, color: color),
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
