import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_state.dart';
import '../../../core/widgets/section_card.dart';
import '../cubit/problem_setup_cubit.dart';
import '../models/problem_models.dart';

class RequirementsMatrixTab extends StatefulWidget {
  const RequirementsMatrixTab({super.key});

  @override
  State<RequirementsMatrixTab> createState() => _RequirementsMatrixTabState();
}

class _RequirementsMatrixTabState extends State<RequirementsMatrixTab> {
  static const double _lecturerColumnWidth = 224;
  static const double _courseColumnWidth = 112;
  static const double _totalColumnWidth = 112;
  static const double _rowHeight = 54;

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
    final textTheme = Theme.of(context).textTheme;
    final cubit = context.read<ProblemSetupCubit>();
    final state = context.watch<ProblemSetupCubit>().state;
    final problem = state.problem;

    _syncCellControllers(state);

    return SectionCard(
      title: 'Lecturer × Course Teaching Sessions',
      subtitle: 'Edit any cell (0 or greater). Nonzero assignments are highlighted; row and column totals update automatically.',
      trailing: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: AppColors.primaryContainer,
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.3),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text('Active assignment', style: textTheme.labelMedium),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: problem.totalSessions > 0
                  ? AppColors.primaryContainer
                  : AppColors.warningContainer,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'Total Sessions: ${problem.totalSessions}',
              style: AppTheme.monoSmall.copyWith(
                color: problem.totalSessions > 0
                    ? AppColors.onPrimaryContainer
                    : AppColors.onWarningContainer,
              ),
            ),
          ),
        ],
      ),
      child: problem.courses.isEmpty || problem.lecturers.isEmpty
          ? const EmptyStatePanel(
              icon: Icons.grid_on_outlined,
              title: 'Courses and lecturers required',
              description: 'Add at least one course and one lecturer in the Entities tab to edit teaching sessions.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildMatrixTable(context, cubit, problem),
                const SizedBox(height: 12),
                _buildMatrixFooterNote(context, problem),
              ],
            ),
    );
  }

  Widget _buildMatrixFooterNote(BuildContext context, Problem problem) {
    final textTheme = Theme.of(context).textTheme;
    final hasSessions = problem.totalSessions > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: hasSessions
            ? AppColors.successContainer.withValues(alpha: 0.65)
            : AppColors.warningContainer.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: (hasSessions ? AppColors.success : AppColors.warning)
              .withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Icon(
            hasSessions ? Icons.check_circle_outline : Icons.warning_amber,
            size: 18,
            color: hasSessions ? AppColors.success : AppColors.warning,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              hasSessions
                  ? '${problem.totalSessions} weekly sessions, ${problem.totalTeachingHours} teaching hours at ${problem.workingSchedule.effectiveSlotMinutes} min/session.'
                  : 'Assign at least 1 weekly teaching session to enable optimization.',
              style: textTheme.bodySmall?.copyWith(
                color: hasSessions
                    ? AppColors.onSuccessContainer
                    : AppColors.onWarningContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMatrixTable(
    BuildContext context,
    ProblemSetupCubit cubit,
    Problem problem,
  ) {
    final courses = problem.courses;
    final lecturers = problem.lecturers;
    final minTableWidth =
        _lecturerColumnWidth +
        (courses.length * _courseColumnWidth) +
        _totalColumnWidth;
    final bodyHeight = (lecturers.length * _rowHeight).clamp(108.0, 432.0);

    final columnTotals = <String, int>{
      for (final course in courses)
        course.id: lecturers.fold<int>(
          0,
          (sum, lecturer) =>
              sum + (problem.requirementsMatrix[lecturer.id]?[course.id] ?? 0),
        ),
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : minTableWidth;
        final tableWidth = availableWidth > minTableWidth
            ? availableWidth
            : minTableWidth;
        final courseColWidth = availableWidth > minTableWidth
            ? (tableWidth - _lecturerColumnWidth - _totalColumnWidth) /
                  courses.length
            : _courseColumnWidth;

        return Container(
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(6),
          ),
          clipBehavior: Clip.antiAlias,
          child: Scrollbar(
            controller: _horizontalController,
            thumbVisibility: tableWidth > availableWidth,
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
                    _buildHeaderRow(context, courses, courseColWidth),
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
                            courseColWidth,
                            isLast: index == lecturers.length - 1,
                          ),
                        ),
                      ),
                    ),
                    _buildTotalsRow(
                      context,
                      courses,
                      columnTotals,
                      problem,
                      courseColWidth,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeaderRow(
    BuildContext context,
    List<Course> courses,
    double courseColWidth,
  ) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      height: 52,
      decoration: const BoxDecoration(
        color: AppColors.surfaceVariant,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Container(
            width: _lecturerColumnWidth,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.centerLeft,
            child: Text('Lecturer', style: textTheme.labelMedium),
          ),
          for (final course in courses)
            Tooltip(
              message: '${course.id}: ${course.name} (${course.department})',
              child: Container(
                width: courseColWidth,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                alignment: Alignment.center,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      course.id,
                      style: AppTheme.monoMedium.copyWith(
                        color: AppColors.primary,
                      ),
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
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.centerRight,
            decoration: const BoxDecoration(
              border: Border(left: BorderSide(color: AppColors.border)),
            ),
            child: Text(
              'Row Total',
              style: textTheme.labelMedium?.copyWith(
                color: AppColors.onSurface,
              ),
            ),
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
    List<Course> courses,
    double courseColWidth, {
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
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.centerLeft,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  lecturer.name,
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${lecturer.id} · ${lecturer.department}',
                  style: textTheme.labelSmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          for (final course in courses) ...[
            Builder(
              builder: (context) {
                final hours = rowValues?[course.id] ?? 0;
                return Container(
                  width: courseColWidth,
                  color: hours > 0
                      ? AppColors.primaryContainer.withValues(alpha: 0.5)
                      : null,
                  alignment: Alignment.center,
                  child: SizedBox(
                    width: 64,
                    child: _buildCellField(
                      cubit,
                      lecturer.id,
                      course.id,
                      isActive: hours > 0,
                    ),
                  ),
                );
              },
            ),
          ],
          Container(
            width: _totalColumnWidth,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.centerRight,
            decoration: BoxDecoration(
              color: AppColors.surfaceVariant.withValues(alpha: 0.4),
              border: const Border(left: BorderSide(color: AppColors.border)),
            ),
            child: Text(
              '$rowTotal',
              style: AppTheme.monoMedium.copyWith(
                fontWeight: FontWeight.w600,
                color: rowTotal > 0 ? AppColors.onSurface : AppColors.muted,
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
    String courseId, {
    required bool isActive,
  }) {
    final key = _cellKey(lecturerId, courseId);
    final controller = _controllers[key]!;
    final focusNode = _focusNodes[key]!;
    final activeBorderColor = isActive
        ? AppColors.primary.withValues(alpha: 0.4)
        : AppColors.border;

    return TextField(
      key: ValueKey<String>('matrix-cell-$lecturerId-$courseId'),
      controller: controller,
      focusNode: focusNode,
      textAlign: TextAlign.center,
      keyboardType: TextInputType.number,
      inputFormatters: <TextInputFormatter>[
        FilteringTextInputFormatter.digitsOnly,
      ],
      style: AppTheme.monoMedium.copyWith(
        color: isActive ? AppColors.primary : AppColors.muted,
        fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
      ),
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: activeBorderColor),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: activeBorderColor),
        ),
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
    double courseColWidth,
  ) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      height: 46,
      decoration: const BoxDecoration(
        color: AppColors.surfaceVariant,
        border: Border(top: BorderSide(color: AppColors.border, width: 2)),
      ),
      child: Row(
        children: [
          Container(
            width: _lecturerColumnWidth,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.centerLeft,
            child: Text(
              'COLUMN TOTAL',
              style: textTheme.labelMedium?.copyWith(
                color: AppColors.onSurface,
              ),
            ),
          ),
          for (final course in courses)
            Container(
              width: courseColWidth,
              alignment: Alignment.center,
              child: Text(
                '${columnTotals[course.id] ?? 0}',
                style: AppTheme.monoMedium.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ),
          Container(
            width: _totalColumnWidth,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.centerRight,
            decoration: const BoxDecoration(
              border: Border(left: BorderSide(color: AppColors.border)),
            ),
            child: Text(
              '${problem.totalSessions}',
              style: AppTheme.monoMedium.copyWith(
                color: AppColors.accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
