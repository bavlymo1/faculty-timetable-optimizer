import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_state.dart';
import '../../../core/widgets/section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../cubit/problem_setup_cubit.dart';
import '../models/problem_models.dart';

class RequirementsMatrixTab extends StatefulWidget {
  const RequirementsMatrixTab({super.key});

  @override
  State<RequirementsMatrixTab> createState() => _RequirementsMatrixTabState();
}

class _RequirementsMatrixTabState extends State<RequirementsMatrixTab> {
  static const double _lecturerColumnWidth = 200;
  static const double _courseColumnWidth = 96;
  static const double _totalColumnWidth = 104;
  static const double _rowHeight = 52;

  final ScrollController _horizontalController = ScrollController();
  final ScrollController _verticalController = ScrollController();

  final Map<String, TextEditingController> _controllers =
      <String, TextEditingController>{};
  final Map<String, FocusNode> _focusNodes = <String, FocusNode>{};

  String? _lastEditedKey;
  int? _lastEditedVersion;
  int? _lastSyncedVersion;

  static String _cellKey(String lecturerId, String courseId) =>
      '$lecturerId\u0000$courseId';

  @override
  void dispose() {
    _horizontalController.dispose();
    _verticalController.dispose();
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    for (final node in _focusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _syncCellControllers(ProblemSetupState state) {
    final problem = state.problem;
    final activeKeys = <String>{};
    final versionChanged = _lastSyncedVersion != state.version;

    for (final lecturer in problem.lecturers) {
      for (final course in problem.courses) {
        final key = _cellKey(lecturer.id, course.id);
        activeKeys.add(key);

        final hours = problem.requirementsMatrix[lecturer.id]?[course.id] ?? 0;
        final expectedText = '$hours';

        final focusNode = _focusNodes.putIfAbsent(key, () {
          final node = FocusNode();
          node.addListener(() {
            if (!node.hasFocus && mounted) {
              final currentHours =
                  context
                      .read<ProblemSetupCubit>()
                      .state
                      .problem
                      .requirementsMatrix[lecturer.id]?[course.id] ??
                  0;
              final controller = _controllers[key];
              if (controller != null && controller.text != '$currentHours') {
                controller.text = '$currentHours';
              }
            }
          });
          return node;
        });

        final controller = _controllers.putIfAbsent(
          key,
          () => TextEditingController(text: expectedText),
        );

        final isJustEditedCell =
            key == _lastEditedKey && state.version == _lastEditedVersion;
        if (!isJustEditedCell && (versionChanged || !focusNode.hasFocus)) {
          if (controller.text != expectedText) {
            controller.value = TextEditingValue(
              text: expectedText,
              selection: TextSelection.collapsed(offset: expectedText.length),
            );
          }
        }
      }
    }

    final staleKeys = _controllers.keys
        .where((key) => !activeKeys.contains(key))
        .toList();
    for (final key in staleKeys) {
      _controllers.remove(key)?.dispose();
      _focusNodes.remove(key)?.dispose();
    }

    _lastSyncedVersion = state.version;
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ProblemSetupCubit>();
    final state = context.watch<ProblemSetupCubit>().state;
    final problem = state.problem;

    _syncCellControllers(state);

    return SectionCard(
      title: 'Teaching Requirements Matrix',
      subtitle:
          'Assign weekly 1-hour session counts for each lecturer and course.',
      trailing: StatusBadge(
        label: 'Total Sessions: ${problem.totalSessions}',
        tone: problem.totalSessions > 0
            ? StatusTone.primary
            : StatusTone.warning,
      ),
      child: problem.courses.isEmpty || problem.lecturers.isEmpty
          ? const EmptyStatePanel(
              icon: Icons.grid_on_outlined,
              title: 'Courses and lecturers required',
              description: 'Add at least one course and one lecturer in the Entities tab to edit teaching hours.',
            )
          : _buildMatrixTable(context, cubit, problem),
    );
  }

  Widget _buildMatrixTable(
    BuildContext context,
    ProblemSetupCubit cubit,
    Problem problem,
  ) {
    final courses = problem.courses;
    final lecturers = problem.lecturers;
    final tableWidth =
        _lecturerColumnWidth +
        (courses.length * _courseColumnWidth) +
        _totalColumnWidth;
    final bodyHeight = (lecturers.length * _rowHeight).clamp(104.0, 420.0);

    final columnTotals = <String, int>{
      for (final course in courses)
        course.id: lecturers.fold<int>(
          0,
          (sum, lecturer) =>
              sum + (problem.requirementsMatrix[lecturer.id]?[course.id] ?? 0),
        ),
    };

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Scrollbar(
        controller: _horizontalController,
        thumbVisibility: true,
        child: SingleChildScrollView(
          key: const ValueKey<String>('matrix-horizontal-scroll'),
          controller: _horizontalController,
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: tableWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeaderRow(context, courses),
                SizedBox(
                  height: bodyHeight,
                  child: Scrollbar(
                    controller: _verticalController,
                    thumbVisibility: lecturers.length > 8,
                    child: ListView.builder(
                      controller: _verticalController,
                      itemCount: lecturers.length,
                      itemExtent: _rowHeight,
                      itemBuilder: (context, index) => _buildLecturerRow(
                        context,
                        cubit,
                        problem,
                        lecturers[index],
                        courses,
                        isLast: index == lecturers.length - 1,
                      ),
                    ),
                  ),
                ),
                _buildTotalsRow(context, courses, columnTotals, problem),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderRow(BuildContext context, List<Course> courses) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      height: 48,
      decoration: const BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.vertical(top: Radius.circular(5)),
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Container(
            width: _lecturerColumnWidth,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.centerLeft,
            decoration: const BoxDecoration(
              border: Border(right: BorderSide(color: AppColors.border)),
            ),
            child: Text('Lecturer \\ Course', style: textTheme.labelMedium),
          ),
          for (final course in courses)
            Tooltip(
              message: '${course.id}: ${course.name} (${course.department})',
              child: Container(
                width: _courseColumnWidth,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  border: Border(right: BorderSide(color: AppColors.border)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      course.id,
                      style: AppTheme.monoSmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      course.name,
                      style: textTheme.labelSmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          Container(
            width: _totalColumnWidth,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            child: Text('Row Total', style: textTheme.labelMedium),
          ),
        ],
      ),
    );
  }

  Widget _buildLecturerRow(
    BuildContext context,
    ProblemSetupCubit cubit,
    Problem problem,
    Lecturer lecturer,
    List<Course> courses, {
    required bool isLast,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final rowValues = problem.requirementsMatrix[lecturer.id];
    final rowTotal = courses.fold<int>(
      0,
      (sum, c) => sum + (rowValues?[c.id] ?? 0),
    );

    return Container(
      height: _rowHeight,
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Container(
            width: _lecturerColumnWidth,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.centerLeft,
            decoration: const BoxDecoration(
              border: Border(right: BorderSide(color: AppColors.border)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  lecturer.id,
                  style: AppTheme.monoSmall,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  lecturer.name,
                  style: textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          for (final course in courses)
            Container(
              width: _courseColumnWidth,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: const BoxDecoration(
                border: Border(right: BorderSide(color: AppColors.border)),
              ),
              child: _buildCellField(cubit, lecturer.id, course.id),
            ),
          Container(
            width: _totalColumnWidth,
            alignment: Alignment.center,
            color: AppColors.surfaceVariant.withValues(alpha: 0.5),
            child: Text(
              '$rowTotal',
              style: AppTheme.monoMedium.copyWith(
                color: rowTotal > 0 ? AppColors.primary : AppColors.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCellField(
    ProblemSetupCubit cubit,
    String lecturerId,
    String courseId,
  ) {
    final key = _cellKey(lecturerId, courseId);
    final controller = _controllers[key]!;
    final focusNode = _focusNodes[key]!;

    return TextField(
      key: ValueKey<String>('matrix-cell-$lecturerId-$courseId'),
      controller: controller,
      focusNode: focusNode,
      textAlign: TextAlign.center,
      keyboardType: TextInputType.number,
      inputFormatters: <TextInputFormatter>[
        FilteringTextInputFormatter.digitsOnly,
      ],
      style: AppTheme.monoMedium,
      decoration: const InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      ),
      onChanged: (raw) {
        final trimmed = raw.trim();
        final parsed = trimmed.isEmpty ? 0 : int.tryParse(trimmed);
        if (parsed == null || parsed < 0) return;

        _lastEditedKey = key;
        cubit.setMatrixHours(lecturerId, courseId, parsed);
        _lastEditedVersion = cubit.state.version;
      },
    );
  }

  Widget _buildTotalsRow(
    BuildContext context,
    List<Course> courses,
    Map<String, int> columnTotals,
    Problem problem,
  ) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      height: 46,
      decoration: const BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(5)),
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Container(
            width: _lecturerColumnWidth,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.centerLeft,
            decoration: const BoxDecoration(
              border: Border(right: BorderSide(color: AppColors.border)),
            ),
            child: Text('Course Total', style: textTheme.labelMedium),
          ),
          for (final course in courses)
            Container(
              width: _courseColumnWidth,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                border: Border(right: BorderSide(color: AppColors.border)),
              ),
              child: Text(
                '${columnTotals[course.id] ?? 0}',
                style: AppTheme.monoMedium.copyWith(
                  color: (columnTotals[course.id] ?? 0) > 0
                      ? AppColors.onSurface
                      : AppColors.muted,
                ),
              ),
            ),
          Container(
            width: _totalColumnWidth,
            alignment: Alignment.center,
            color: AppColors.primaryContainer,
            child: Text(
              '${problem.totalSessions}',
              style: AppTheme.monoMedium.copyWith(
                color: AppColors.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
