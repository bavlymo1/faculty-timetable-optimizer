import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_state.dart';
import '../../../core/widgets/section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../cubit/problem_setup_cubit.dart';
import '../models/problem_models.dart';

class GroupsElectivesTab extends StatefulWidget {
  const GroupsElectivesTab({super.key});

  @override
  State<GroupsElectivesTab> createState() => _GroupsElectivesTabState();
}

class _GroupsElectivesTabState extends State<GroupsElectivesTab> {
  String? _firstCourseId;
  String? _secondCourseId;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ProblemSetupCubit>();
    final problem = context.watch<ProblemSetupCubit>().state.problem;
    final courseIds = problem.courses.map((c) => c.id).toList();

    final firstSelection =
        (_firstCourseId != null && courseIds.contains(_firstCourseId))
        ? _firstCourseId
        : (courseIds.isNotEmpty ? courseIds.first : null);
    final secondSelection =
        (_secondCourseId != null && courseIds.contains(_secondCourseId))
        ? _secondCourseId
        : (courseIds.length > 1 ? courseIds[1] : firstSelection);

    return LayoutBuilder(
      builder: (context, constraints) {
        final groupsCard = _buildGroupsSection(context, cubit, problem);
        final electivesCard = _buildElectivesSection(
          context,
          cubit,
          problem,
          firstSelection,
          secondSelection,
        );

        if (constraints.maxWidth >= 920) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: groupsCard),
              const SizedBox(width: 24),
              Expanded(child: electivesCard),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [groupsCard, const SizedBox(height: 16), electivesCard],
        );
      },
    );
  }

  Widget _buildGroupsSection(
    BuildContext context,
    ProblemSetupCubit cubit,
    Problem problem,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final knownCourseIds = problem.courses.map((c) => c.id).toSet();

    return SectionCard(
      title: 'Student Groups & Mandatory Courses',
      subtitle:
          'Create, edit, or remove student cohorts and their required courses.',
      trailing: FilledButton.icon(
        style: AppTheme.compactPrimaryButtonStyle,
        onPressed: () => _openGroupDialog(context, cubit, problem),
        icon: const Icon(Icons.add, size: 16),
        label: const Text('Add Group'),
      ),
      child: problem.studentGroups.isEmpty
          ? EmptyStatePanel(
              icon: Icons.groups_outlined,
              title: 'No student groups defined',
              description: 'Add student groups to prevent mandatory course timetable overlaps.',
              action: OutlinedButton.icon(
                style: AppTheme.compactOutlinedButtonStyle,
                onPressed: () => _openGroupDialog(context, cubit, problem),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add Group'),
              ),
            )
          : Container(
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: const BoxDecoration(
                      color: AppColors.surfaceVariant,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(5),
                      ),
                      border: Border(
                        bottom: BorderSide(color: AppColors.border),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: Text('Group', style: textTheme.labelMedium),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text(
                            'Mandatory Courses',
                            style: textTheme.labelMedium,
                          ),
                        ),
                        SizedBox(
                          width: 68,
                          child: Text(
                            'Actions',
                            textAlign: TextAlign.right,
                            style: textTheme.labelMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (var i = 0; i < problem.studentGroups.length; i++) ...[
                    _GroupTableRow(
                      group: problem.studentGroups[i],
                      knownCourseIds: knownCourseIds,
                      isLast: i == problem.studentGroups.length - 1,
                      onEdit: () => _openGroupDialog(
                        context,
                        cubit,
                        problem,
                        existing: problem.studentGroups[i],
                      ),
                      onDelete: () =>
                          cubit.deleteStudentGroup(problem.studentGroups[i].id),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildElectivesSection(
    BuildContext context,
    ProblemSetupCubit cubit,
    Problem problem,
    String? firstSelection,
    String? secondSelection,
  ) {
    final textTheme = Theme.of(context).textTheme;

    final canPickPair = problem.courses.length >= 2;
    final isSelfPair =
        firstSelection != null && firstSelection == secondSelection;
    final alreadyExists =
        firstSelection != null &&
        secondSelection != null &&
        !isSelfPair &&
        problem.electivePairs.any(
          (p) =>
              (p.first == firstSelection && p.second == secondSelection) ||
              (p.first == secondSelection && p.second == firstSelection),
        );

    return SectionCard(
      title: 'Non-Overlapping Elective Pairs',
      subtitle: 'Soft constraint (weight 5) — pairs of elective courses that should ideally not overlap.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!canPickPair)
            const FeedbackBanner(
              message: 'Add at least two courses in the Entities tab to configure elective pairs.',
              tone: StatusTone.neutral,
            )
          else ...[
            LayoutBuilder(
              builder: (context, constraints) {
                final stacked = constraints.maxWidth < 520;
                final firstField = DropdownButtonFormField<String>(
                  initialValue: firstSelection,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'First Course'),
                  items: [
                    for (final course in problem.courses)
                      DropdownMenuItem(
                        value: course.id,
                        child: Text(
                          '${course.id} — ${course.name}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) => setState(() => _firstCourseId = value),
                );
                final secondField = DropdownButtonFormField<String>(
                  initialValue: secondSelection,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Second Course'),
                  items: [
                    for (final course in problem.courses)
                      DropdownMenuItem(
                        value: course.id,
                        child: Text(
                          '${course.id} — ${course.name}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) => setState(() => _secondCourseId = value),
                );
                final addButton = FilledButton.icon(
                  style: AppTheme.compactPrimaryButtonStyle,
                  onPressed:
                      firstSelection != null &&
                          secondSelection != null &&
                          !isSelfPair &&
                          !alreadyExists
                      ? () => cubit.addElectivePair(
                          firstSelection,
                          secondSelection,
                        )
                      : null,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add Pair'),
                );

                if (stacked) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      firstField,
                      const SizedBox(height: 10),
                      secondField,
                      const SizedBox(height: 10),
                      addButton,
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: firstField),
                    const SizedBox(width: 8),
                    Expanded(child: secondField),
                    const SizedBox(width: 8),
                    addButton,
                  ],
                );
              },
            ),
            if (isSelfPair || alreadyExists) ...[
              const SizedBox(height: 10),
              FeedbackBanner(
                message: isSelfPair
                    ? 'Select two distinct courses to form an elective pair.'
                    : 'Elective pair ($firstSelection, $secondSelection) is already configured.',
                tone: StatusTone.warning,
              ),
            ],
          ],
          const SizedBox(height: 16),
          if (problem.electivePairs.isEmpty)
            EmptyStatePanel(
              icon: Icons.compare_arrows,
              title: 'No elective pairs defined',
              description: canPickPair
                  ? 'Elective pairs are optional. Add one above when two electives should not overlap.'
                  : 'Elective pairs are optional. Add at least two courses first to configure non-overlapping pairs.',
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < problem.electivePairs.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _ElectivePairRow(
                    pair: problem.electivePairs[i],
                    textTheme: textTheme,
                    onDelete: () =>
                        cubit.removeElectivePair(problem.electivePairs[i]),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _openGroupDialog(
    BuildContext context,
    ProblemSetupCubit cubit,
    Problem problem, {
    StudentGroup? existing,
  }) async {
    final existingIds = problem.studentGroups
        .map((g) => g.id)
        .where((id) => id != existing?.id)
        .toSet();
    await showDialog<void>(
      context: context,
      builder: (_) => _StudentGroupDialog(
        courses: problem.courses,
        existingIds: existingIds,
        existing: existing,
        onSubmit: (group) => existing == null
            ? cubit.addStudentGroup(group)
            : cubit.updateStudentGroup(existing.id, group),
      ),
    );
  }
}

class _GroupTableRow extends StatelessWidget {
  const _GroupTableRow({
    required this.group,
    required this.knownCourseIds,
    required this.isLast,
    required this.onEdit,
    required this.onDelete,
  });

  final StudentGroup group;
  final Set<String> knownCourseIds;
  final bool isLast;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasUnknown = group.mandatoryCourseIds.any(
      (id) => !knownCourseIds.contains(id),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  group.name,
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  group.id,
                  style: AppTheme.monoSmall.copyWith(color: AppColors.muted),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: group.mandatoryCourseIds.isEmpty
                ? Text(
                    'No mandatory courses selected.',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.error,
                    ),
                  )
                : Text(
                    group.mandatoryCourseIds.join(', '),
                    style: AppTheme.monoSmall.copyWith(
                      color: hasUnknown ? AppColors.error : AppColors.primary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
          ),
          SizedBox(
            width: 68,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Edit group ${group.id}',
                  onPressed: onEdit,
                  style: AppTheme.compactIconButtonStyle,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Delete group ${group.id}',
                  onPressed: onDelete,
                  style: AppTheme.compactIconButtonStyle,
                  icon: const Icon(Icons.delete_outline, size: 18),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ElectivePairRow extends StatelessWidget {
  const _ElectivePairRow({
    required this.pair,
    required this.textTheme,
    required this.onDelete,
  });

  final ElectivePair pair;
  final TextTheme textTheme;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${pair.first} ↔ ${pair.second}',
              style: AppTheme.monoMedium,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.warningContainer,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'Avoid overlap',
              style: textTheme.labelMedium?.copyWith(
                color: AppColors.onWarningContainer,
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Remove elective pair ${pair.first} and ${pair.second}',
            onPressed: onDelete,
            style: AppTheme.compactIconButtonStyle,
            icon: const Icon(Icons.delete_outline, size: 18),
          ),
        ],
      ),
    );
  }
}

class _StudentGroupDialog extends StatefulWidget {
  const _StudentGroupDialog({
    required this.courses,
    required this.existingIds,
    required this.existing,
    required this.onSubmit,
  });

  final List<Course> courses;
  final Set<String> existingIds;
  final StudentGroup? existing;
  final bool Function(StudentGroup group) onSubmit;

  @override
  State<_StudentGroupDialog> createState() => _StudentGroupDialogState();
}

class _StudentGroupDialogState extends State<_StudentGroupDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _idController = TextEditingController(
    text: widget.existing?.id ?? '',
  );
  late final TextEditingController _nameController = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late final Set<String> _selectedCourseIds = Set<String>.from(
    widget.existing?.mandatoryCourseIds ?? const <String>[],
  );
  String? _coursesError;

  @override
  void dispose() {
    _idController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _handleSave() {
    final formValid = _formKey.currentState?.validate() ?? false;
    if (_selectedCourseIds.isEmpty) {
      setState(() {
        _coursesError = 'Select at least one mandatory course.';
      });
      return;
    }
    if (!formValid) return;

    final orderedSelected = <String>[
      for (final c in widget.courses)
        if (_selectedCourseIds.contains(c.id)) c.id,
    ];
    final group = StudentGroup(
      id: _idController.text.trim(),
      name: _nameController.text.trim(),
      mandatoryCourseIds: orderedSelected,
    );
    if (widget.onSubmit(group) && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Add Student Group' : 'Edit Student Group',
      ),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _idController,
                  decoration: const InputDecoration(
                    labelText: 'Group ID',
                    hintText: 'Letters, numbers, _ or - (1-64 chars)',
                  ),
                  style: AppTheme.monoMedium,
                  validator: (value) {
                    final trimmed = value?.trim() ?? '';
                    if (!ProblemValidator.idPattern.hasMatch(trimmed)) {
                      return 'Use 1-64 characters: letters, digits, _ or -.';
                    }
                    if (widget.existingIds.contains(trimmed)) {
                      return 'ID "$trimmed" is already in use.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Group Name',
                    hintText: 'e.g. Year 2 - Section A',
                  ),
                  validator: (value) {
                    if ((value?.trim() ?? '').isEmpty) {
                      return 'Group name is required.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                Text('Mandatory Courses', style: textTheme.titleSmall),
                const SizedBox(height: 8),
                if (widget.courses.isEmpty)
                  const FeedbackBanner(
                    message: 'Add courses in the Entities tab before assigning mandatory courses.',
                    tone: StatusTone.warning,
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final course in widget.courses)
                        FilterChip(
                          label: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 400),
                            child: Text(
                              '${course.id} · ${course.name}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          selected: _selectedCourseIds.contains(course.id),
                          onSelected: (selected) {
                            setState(() {
                              if (selected) {
                                _selectedCourseIds.add(course.id);
                                _coursesError = null;
                              } else {
                                _selectedCourseIds.remove(course.id);
                              }
                            });
                          },
                        ),
                    ],
                  ),
                if (_coursesError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _coursesError!,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _handleSave, child: const Text('Save')),
      ],
    );
  }
}
