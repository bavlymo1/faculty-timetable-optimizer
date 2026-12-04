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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildGroupsSection(context, cubit, problem),
        const SizedBox(height: 16),
        _buildElectivesSection(
          context,
          cubit,
          problem,
          firstSelection,
          secondSelection,
        ),
      ],
    );
  }

  Widget _buildGroupsSection(
    BuildContext context,
    ProblemSetupCubit cubit,
    Problem problem,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final courseNames = <String, String>{
      for (final c in problem.courses) c.id: c.name,
    };

    return SectionCard(
      title: 'Student Groups',
      subtitle:
          'Define student cohorts and select each group\'s mandatory courses.',
      trailing: FilledButton.icon(
        onPressed: () => _openGroupDialog(context, cubit, problem),
        icon: const Icon(Icons.add, size: 18),
        label: const Text('Add Group'),
      ),
      child: problem.studentGroups.isEmpty
          ? EmptyStatePanel(
              icon: Icons.groups_outlined,
              title: 'No student groups defined',
              description: 'Add student groups to prevent mandatory course timetable overlaps.',
              action: OutlinedButton.icon(
                onPressed: () => _openGroupDialog(context, cubit, problem),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Group'),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < problem.studentGroups.length; i++) ...[
                  _GroupRow(
                    group: problem.studentGroups[i],
                    courseNames: courseNames,
                    textTheme: textTheme,
                    onEdit: () => _openGroupDialog(
                      context,
                      cubit,
                      problem,
                      existing: problem.studentGroups[i],
                    ),
                    onDelete: () =>
                        cubit.deleteStudentGroup(problem.studentGroups[i].id),
                  ),
                  if (i < problem.studentGroups.length - 1)
                    const SizedBox(height: 10),
                ],
              ],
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
    final courseMap = <String, Course>{
      for (final c in problem.courses) c.id: c,
    };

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
      title: 'Elective Pairs',
      subtitle: 'Pairs of elective courses that should avoid simultaneous scheduling.',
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
                final stacked = constraints.maxWidth < 680;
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
                  icon: const Icon(Icons.add_link, size: 18),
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: firstField),
                    const SizedBox(width: 12),
                    Expanded(child: secondField),
                    const SizedBox(width: 12),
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
            const EmptyStatePanel(
              icon: Icons.compare_arrows,
              title: 'No elective pairs defined',
              description: 'Elective pairs are optional. Add one above when two electives should not overlap.',
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final pair in problem.electivePairs)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceVariant,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          courseMap[pair.first] != null
                              ? '${pair.first} (${courseMap[pair.first]!.name})'
                              : pair.first,
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.onSurface,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Icon(
                            Icons.swap_horiz,
                            size: 16,
                            color: AppColors.secondary,
                          ),
                        ),
                        Text(
                          courseMap[pair.second] != null
                              ? '${pair.second} (${courseMap[pair.second]!.name})'
                              : pair.second,
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.onSurface,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip:
                              'Remove elective pair ${pair.first} and ${pair.second}',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => cubit.removeElectivePair(pair),
                          icon: const Icon(
                            Icons.close,
                            size: 16,
                            color: AppColors.error,
                          ),
                        ),
                      ],
                    ),
                  ),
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

class _GroupRow extends StatelessWidget {
  const _GroupRow({
    required this.group,
    required this.courseNames,
    required this.textTheme,
    required this.onEdit,
    required this.onDelete,
  });

  final StudentGroup group;
  final Map<String, String> courseNames;
  final TextTheme textTheme;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusBadge(
                      label: group.id,
                      tone: StatusTone.primary,
                      showDot: false,
                    ),
                    Text(group.name, style: textTheme.titleSmall),
                  ],
                ),
                const SizedBox(height: 10),
                if (group.mandatoryCourseIds.isEmpty)
                  Text(
                    'No mandatory courses selected.',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.error,
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final cId in group.mandatoryCourseIds)
                        StatusBadge(
                          label: courseNames[cId] != null
                              ? '$cId · ${courseNames[cId]}'
                              : cId,
                          tone: courseNames.containsKey(cId)
                              ? StatusTone.accent
                              : StatusTone.error,
                          showDot: false,
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Edit group ${group.id}',
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 18),
          ),
          IconButton(
            tooltip: 'Delete group ${group.id}',
            onPressed: onDelete,
            icon: const Icon(
              Icons.delete_outline,
              size: 18,
              color: AppColors.error,
            ),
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
                          label: Text('${course.id} · ${course.name}'),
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
