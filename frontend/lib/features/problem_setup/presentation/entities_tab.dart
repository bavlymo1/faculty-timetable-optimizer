import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_state.dart';
import '../../../core/widgets/section_card.dart';
import '../cubit/problem_setup_cubit.dart';
import '../models/problem_models.dart';

class EntitiesTab extends StatelessWidget {
  const EntitiesTab({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ProblemSetupCubit>();
    final problem = context.watch<ProblemSetupCubit>().state.problem;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildCoursesSection(context, cubit, problem.courses),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final lecturersCard = _buildLecturersSection(
              context,
              cubit,
              problem.lecturers,
            );
            final roomsCard = _buildClassroomsSection(
              context,
              cubit,
              problem.rooms,
            );
            if (constraints.maxWidth >= 960) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 7, child: lecturersCard),
                  const SizedBox(width: 24),
                  Expanded(flex: 5, child: roomsCard),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [lecturersCard, const SizedBox(height: 16), roomsCard],
            );
          },
        ),
      ],
    );
  }

  Widget _buildCoursesSection(
    BuildContext context,
    ProblemSetupCubit cubit,
    List<Course> courses,
  ) {
    return SectionCard(
      title: 'Courses',
      subtitle: 'Academic courses with unique identifiers and departments.',
      trailing: FilledButton.icon(
        style: AppTheme.compactPrimaryButtonStyle,
        onPressed: () => _openCourseDialog(context, cubit, courses),
        icon: const Icon(Icons.add, size: 16),
        label: const Text('Add Course'),
      ),
      child: courses.isEmpty
          ? EmptyStatePanel(
              icon: Icons.menu_book_outlined,
              title: 'No courses defined',
              description: 'Add at least one course so lecturers and student groups can reference it.',
              action: OutlinedButton.icon(
                style: AppTheme.compactOutlinedButtonStyle,
                onPressed: () => _openCourseDialog(context, cubit, courses),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add Course'),
              ),
            )
          : _EntityTable(
              columns: const <String>['Code', 'Course Name', 'Department'],
              rows: [
                for (final course in courses)
                  _EntityRowData(
                    id: course.id,
                    cells: <String>[course.name, course.department],
                    editTooltip: 'Edit course ${course.id}',
                    deleteTooltip: 'Delete course ${course.id}',
                    onEdit: () => _openCourseDialog(
                      context,
                      cubit,
                      courses,
                      existing: course,
                    ),
                    onDelete: () => cubit.deleteCourse(course.id),
                  ),
              ],
            ),
    );
  }

  Widget _buildLecturersSection(
    BuildContext context,
    ProblemSetupCubit cubit,
    List<Lecturer> lecturers,
  ) {
    return SectionCard(
      title: 'Lecturers',
      subtitle: 'Teaching staff assigned hours in the requirements matrix.',
      trailing: FilledButton.icon(
        style: AppTheme.compactPrimaryButtonStyle,
        onPressed: () => _openLecturerDialog(context, cubit, lecturers),
        icon: const Icon(Icons.add, size: 16),
        label: const Text('Add Lecturer'),
      ),
      child: lecturers.isEmpty
          ? EmptyStatePanel(
              icon: Icons.person_outline,
              title: 'No lecturers defined',
              description:
                  'Add at least one lecturer to assign course teaching hours.',
              action: OutlinedButton.icon(
                style: AppTheme.compactOutlinedButtonStyle,
                onPressed: () => _openLecturerDialog(context, cubit, lecturers),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add Lecturer'),
              ),
            )
          : _EntityTable(
              columns: const <String>['ID', 'Lecturer Name', 'Department'],
              rows: [
                for (final lecturer in lecturers)
                  _EntityRowData(
                    id: lecturer.id,
                    cells: <String>[lecturer.name, lecturer.department],
                    editTooltip: 'Edit lecturer ${lecturer.id}',
                    deleteTooltip: 'Delete lecturer ${lecturer.id}',
                    onEdit: () => _openLecturerDialog(
                      context,
                      cubit,
                      lecturers,
                      existing: lecturer,
                    ),
                    onDelete: () => cubit.deleteLecturer(lecturer.id),
                  ),
              ],
            ),
    );
  }

  Widget _buildClassroomsSection(
    BuildContext context,
    ProblemSetupCubit cubit,
    List<Classroom> rooms,
  ) {
    return SectionCard(
      title: 'Classrooms',
      subtitle: 'Available rooms where 1-hour teaching sessions are scheduled.',
      trailing: FilledButton.icon(
        style: AppTheme.compactPrimaryButtonStyle,
        onPressed: () => _openClassroomDialog(context, cubit, rooms),
        icon: const Icon(Icons.add, size: 16),
        label: const Text('Add Classroom'),
      ),
      child: rooms.isEmpty
          ? EmptyStatePanel(
              icon: Icons.meeting_room_outlined,
              title: 'No classrooms defined',
              description:
                  'Add at least one classroom for scheduling weekly sessions.',
              action: OutlinedButton.icon(
                style: AppTheme.compactOutlinedButtonStyle,
                onPressed: () => _openClassroomDialog(context, cubit, rooms),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add Classroom'),
              ),
            )
          : _EntityTable(
              columns: const <String>['Room ID', 'Room Name'],
              rows: [
                for (final room in rooms)
                  _EntityRowData(
                    id: room.id,
                    cells: <String>[room.name],
                    editTooltip: 'Edit classroom ${room.id}',
                    deleteTooltip: 'Delete classroom ${room.id}',
                    onEdit: () => _openClassroomDialog(
                      context,
                      cubit,
                      rooms,
                      existing: room,
                    ),
                    onDelete: () => cubit.deleteClassroom(room.id),
                  ),
              ],
            ),
    );
  }

  Future<void> _openCourseDialog(
    BuildContext context,
    ProblemSetupCubit cubit,
    List<Course> courses, {
    Course? existing,
  }) async {
    final existingIds = courses
        .map((c) => c.id)
        .where((id) => id != existing?.id)
        .toSet();
    await showDialog<void>(
      context: context,
      builder: (_) => _EntityEditorDialog(
        title: existing == null ? 'Add Course' : 'Edit Course',
        entityLabel: 'Course',
        showDepartment: true,
        existingIds: existingIds,
        initialId: existing?.id ?? '',
        initialName: existing?.name ?? '',
        initialDepartment: existing?.department ?? '',
        onSubmit: (id, name, department) {
          final course = Course(id: id, name: name, department: department);
          return existing == null
              ? cubit.addCourse(course)
              : cubit.updateCourse(existing.id, course);
        },
      ),
    );
  }

  Future<void> _openLecturerDialog(
    BuildContext context,
    ProblemSetupCubit cubit,
    List<Lecturer> lecturers, {
    Lecturer? existing,
  }) async {
    final existingIds = lecturers
        .map((l) => l.id)
        .where((id) => id != existing?.id)
        .toSet();
    await showDialog<void>(
      context: context,
      builder: (_) => _EntityEditorDialog(
        title: existing == null ? 'Add Lecturer' : 'Edit Lecturer',
        entityLabel: 'Lecturer',
        showDepartment: true,
        existingIds: existingIds,
        initialId: existing?.id ?? '',
        initialName: existing?.name ?? '',
        initialDepartment: existing?.department ?? '',
        onSubmit: (id, name, department) {
          final lecturer = Lecturer(id: id, name: name, department: department);
          return existing == null
              ? cubit.addLecturer(lecturer)
              : cubit.updateLecturer(existing.id, lecturer);
        },
      ),
    );
  }

  Future<void> _openClassroomDialog(
    BuildContext context,
    ProblemSetupCubit cubit,
    List<Classroom> rooms, {
    Classroom? existing,
  }) async {
    final existingIds = rooms
        .map((r) => r.id)
        .where((id) => id != existing?.id)
        .toSet();
    await showDialog<void>(
      context: context,
      builder: (_) => _EntityEditorDialog(
        title: existing == null ? 'Add Classroom' : 'Edit Classroom',
        entityLabel: 'Classroom',
        showDepartment: false,
        existingIds: existingIds,
        initialId: existing?.id ?? '',
        initialName: existing?.name ?? '',
        initialDepartment: '',
        onSubmit: (id, name, _) {
          final room = Classroom(id: id, name: name);
          return existing == null
              ? cubit.addClassroom(room)
              : cubit.updateClassroom(existing.id, room);
        },
      ),
    );
  }
}

class _EntityRowData {
  const _EntityRowData({
    required this.id,
    required this.cells,
    required this.editTooltip,
    required this.deleteTooltip,
    required this.onEdit,
    required this.onDelete,
  });

  final String id;
  final List<String> cells;
  final String editTooltip;
  final String deleteTooltip;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
}

class _EntityTable extends StatelessWidget {
  const _EntityTable({required this.columns, required this.rows});

  final List<String> columns;
  final List<_EntityRowData> rows;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasDepartment = columns.length > 2;

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: AppColors.surfaceVariant,
              borderRadius: BorderRadius.vertical(top: Radius.circular(5)),
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 112,
                  child: Text(columns[0], style: textTheme.labelMedium),
                ),
                Expanded(
                  flex: 2,
                  child: Text(columns[1], style: textTheme.labelMedium),
                ),
                if (hasDepartment)
                  Expanded(
                    child: Text(columns[2], style: textTheme.labelMedium),
                  ),
                SizedBox(
                  width: 72,
                  child: Text(
                    'Actions',
                    textAlign: TextAlign.right,
                    style: textTheme.labelMedium,
                  ),
                ),
              ],
            ),
          ),
          for (var i = 0; i < rows.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                border: i == rows.length - 1
                    ? null
                    : const Border(bottom: BorderSide(color: AppColors.border)),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 112,
                    child: Tooltip(
                      message: rows[i].id,
                      child: Text(
                        rows[i].id,
                        style: AppTheme.monoMedium.copyWith(
                          color: AppColors.primary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Tooltip(
                      message: rows[i].cells[0],
                      child: Text(
                        rows[i].cells[0],
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (hasDepartment)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Tooltip(
                          message: rows[i].cells[1],
                          child: Text(
                            rows[i].cells[1],
                            style: textTheme.bodySmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  SizedBox(
                    width: 72,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        IconButton(
                          tooltip: rows[i].editTooltip,
                          onPressed: rows[i].onEdit,
                          style: AppTheme.compactIconButtonStyle,
                          icon: const Icon(Icons.edit_outlined, size: 18),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: rows[i].deleteTooltip,
                          onPressed: rows[i].onDelete,
                          style: AppTheme.compactIconButtonStyle,
                          icon: const Icon(Icons.delete_outline, size: 18),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _EntityEditorDialog extends StatefulWidget {
  const _EntityEditorDialog({
    required this.title,
    required this.entityLabel,
    required this.showDepartment,
    required this.existingIds,
    required this.initialId,
    required this.initialName,
    required this.initialDepartment,
    required this.onSubmit,
  });

  final String title;
  final String entityLabel;
  final bool showDepartment;
  final Set<String> existingIds;
  final String initialId;
  final String initialName;
  final String initialDepartment;
  final bool Function(String id, String name, String department) onSubmit;

  @override
  State<_EntityEditorDialog> createState() => _EntityEditorDialogState();
}

class _EntityEditorDialogState extends State<_EntityEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _idController = TextEditingController(
    text: widget.initialId,
  );
  late final TextEditingController _nameController = TextEditingController(
    text: widget.initialName,
  );
  late final TextEditingController _departmentController =
      TextEditingController(text: widget.initialDepartment);

  @override
  void dispose() {
    _idController.dispose();
    _nameController.dispose();
    _departmentController.dispose();
    super.dispose();
  }

  void _handleSave() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final ok = widget.onSubmit(
      _idController.text.trim(),
      _nameController.text.trim(),
      _departmentController.text.trim(),
    );
    if (ok && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _idController,
                  decoration: InputDecoration(
                    labelText: '${widget.entityLabel} ID',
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
                  decoration: InputDecoration(
                    labelText: '${widget.entityLabel} Name',
                    hintText: 'Enter display name',
                  ),
                  validator: (value) {
                    if ((value?.trim() ?? '').isEmpty) {
                      return '${widget.entityLabel} name is required.';
                    }
                    return null;
                  },
                ),
                if (widget.showDepartment) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _departmentController,
                    decoration: const InputDecoration(
                      labelText: 'Department',
                      hintText: 'e.g. CS, SE, IS',
                    ),
                    validator: (value) {
                      if ((value?.trim() ?? '').isEmpty) {
                        return 'Department is required.';
                      }
                      return null;
                    },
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
