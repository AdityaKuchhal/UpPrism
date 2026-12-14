import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/widgets/buttons/app_button.dart';
import '../../../../core/widgets/inputs/app_text_field.dart';
import '../../data/child_repository.dart';

/// Confirms deleting a child (FT-054). Says what goes and what stays
/// (Security and Access 7.1), asks for the child's name, then deletes on
/// the server. Pops true once the child is gone.
class DeleteChildSheet extends ConsumerStatefulWidget {
  final String childId;
  final String name;

  const DeleteChildSheet({
    super.key,
    required this.childId,
    required this.name,
  });

  @override
  ConsumerState<DeleteChildSheet> createState() => _DeleteChildSheetState();
}

class _DeleteChildSheetState extends ConsumerState<DeleteChildSheet> {
  final _typed = TextEditingController();
  bool _deleting = false;
  bool _failed = false;

  bool get _matches =>
      _typed.text.trim().toLowerCase() == widget.name.trim().toLowerCase();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    setState(() {
      _deleting = true;
      _failed = false;
    });
    try {
      await ref.read(childRepositoryProvider).delete(widget.childId);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      // Ids and types only in logs, never the child's details.
      debugPrint('Deleting the child failed: ${e.runtimeType}');
      if (mounted) {
        setState(() {
          _deleting = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ref.watch(activeColorSchemeProvider);
    final name = widget.name;
    final body = AppTypography.typeBody.copyWith(color: scheme.textSecondary);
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
                  "Delete $name's profile?",
                  style: AppTypography.typeSection.copyWith(
                    color: scheme.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                "This removes $name's profile, every questionnaire with its "
                'answers and results, focus areas, the activity plan and '
                "practice history. It can't be undone.",
                style: body,
              ),
              const SizedBox(height: 10),
              Text(
                "We keep a record that you gave consent, without $name's "
                'details. Backups clear within 30 days.',
                style: body,
              ),
              const SizedBox(height: 20),
              AppTextField(
                key: const ValueKey('delete-child-confirm'),
                label: 'Type $name to confirm',
                controller: _typed,
                enabled: !_deleting,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
              ),
              if (_failed) ...[
                const SizedBox(height: 10),
                Text(
                  "Couldn't delete the profile. Check your connection and "
                  'try again.',
                  style: AppTypography.typeCaption.copyWith(
                    color: AppColors.error,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              AppButton.destructive(
                key: const ValueKey('delete-child-go'),
                label: 'Delete profile',
                isLoading: _deleting,
                onPressed: _matches && !_deleting ? _delete : null,
              ),
              const SizedBox(height: 8),
              AppButton.tertiary(
                label: 'Cancel',
                expand: true,
                onPressed: _deleting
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
