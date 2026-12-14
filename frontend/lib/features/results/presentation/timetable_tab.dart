import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_state.dart';
import '../../optimization/models/optimization_models.dart';
import '../../problem_setup/models/problem_models.dart';
import 'results_helpers.dart';

class TimetableTab extends StatefulWidget {
  const TimetableTab({super.key, required this.problem, required this.result});

  final Problem problem;
  final AlgorithmResult result;

  @override
  State<TimetableTab> createState() => _TimetableTabState();
}

class _TimetableTabState extends State<TimetableTab> {
  String? _selectedGroupId;
  String? _selectedLecturerId;
  String? _selectedRoomId;

  @override
  void didUpdateWidget(covariant TimetableTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.problem != widget.problem) {
      final groupIds = widget.problem.studentGroups.map((g) => g.id).toSet();
      final lecturerIds = widget.problem.lecturers.map((l) => l.id).toSet();
      final roomIds = widget.problem.rooms.map((r) => r.id).toSet();
      if (_selectedGroupId != null && !groupIds.contains(_selectedGroupId)) {
        _selectedGroupId = null;
      }
      if (_selectedLecturerId != null &&
          !lecturerIds.contains(_selectedLecturerId)) {
        _selectedLecturerId = null;
      }
      if (_selectedRoomId != null && !roomIds.contains(_selectedRoomId)) {
        _selectedRoomId = null;
      }
    }
  }

  bool get _hasActiveFilters =>
      _selectedGroupId != null ||
      _selectedLecturerId != null ||
      _selectedRoomId != null;

  void _resetFilters() {
    setState(() {
      _selectedGroupId = null;
      _selectedLecturerId = null;
      _selectedRoomId = null;
    });
  }

  List<Assignment> _filterAssignments(List<Assignment> assignments) {
    return assignments.where((a) {
      if (_selectedGroupId != null && !a.groupIds.contains(_selectedGroupId)) {
        return false;
      }
      if (_selectedLecturerId != null && a.lecturerId != _selectedLecturerId) {
        return false;
      }
      if (_selectedRoomId != null && a.roomId != _selectedRoomId) {
        return false;
      }
      return true;
    }).toList();
  }

  Set<String> _hardConflictSessionIds() {
    final ids = <String>{};
    for (final detail in widget.result.constraintDetails) {
      if (detail.kind.isHard) {
        ids.addAll(detail.sessionIds);
      }
    }
    return ids;
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final problemIndex = ProblemIndex(widget.problem);
    final filteredAssignments = _filterAssignments(widget.result.assignments);
    final conflictSessionIds = _hardConflictSessionIds();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      children: [
                        _FilterDropdown(
                          label: 'Student Group',
                          allLabel: 'All groups',
                          value: _selectedGroupId,
                          items: [
                            for (final g in widget.problem.studentGroups)
                              (id: g.id, label: g.name),
                          ],
                          onChanged: (value) =>
                              setState(() => _selectedGroupId = value),
                        ),
                        _FilterDropdown(
                          label: 'Lecturer',
                          allLabel: 'All lecturers',
                          value: _selectedLecturerId,
                          items: [
                            for (final l in widget.problem.lecturers)
                              (id: l.id, label: l.name),
                          ],
                          onChanged: (value) =>
                              setState(() => _selectedLecturerId = value),
                        ),
                        _FilterDropdown(
                          label: 'Classroom',
                          allLabel: 'All classrooms',
                          value: _selectedRoomId,
                          items: [
                            for (final r in widget.problem.rooms)
                              (id: r.id, label: r.name),
                          ],
                          onChanged: (value) =>
                              setState(() => _selectedRoomId = value),
                        ),
                        OutlinedButton.icon(
                          style: AppTheme.compactOutlinedButtonStyle,
                          onPressed: _hasActiveFilters ? _resetFilters : null,
                          icon: const Icon(
                            Icons.filter_alt_off_outlined,
                            size: 16,
                          ),
                          label: const Text('Reset Filters'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Showing ${filteredAssignments.length} of ${widget.result.assignments.length} scheduled sessions',
                    style: textTheme.labelSmall,
                  ),
                  _CourseLegendStrip(
                    courses: widget.problem.courses,
                    problemIndex: problemIndex,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (widget.result.assignments.isEmpty)
          const EmptyStatePanel(
            icon: Icons.event_busy_outlined,
            title: 'No Sessions Assigned',
            description: 'This algorithm result did not produce any session assignments.',
          )
        else if (filteredAssignments.isEmpty)
          EmptyStatePanel(
            icon: Icons.search_off_outlined,
            title: 'No Matching Sessions',
            description: 'No scheduled sessions match the active Student Group, Lecturer, and Classroom filters.',
            action: OutlinedButton(
              style: AppTheme.compactOutlinedButtonStyle,
              onPressed: _resetFilters,
              child: const Text('Reset Filters'),
            ),
          )
        else
          TimetableGrid(
            problemIndex: problemIndex,
            assignments: filteredAssignments,
            conflictSessionIds: conflictSessionIds,
          ),
      ],
    );
  }
}

class _CourseLegendStrip extends StatelessWidget {
  const _CourseLegendStrip({required this.courses, required this.problemIndex});

  final List<Course> courses;
  final ProblemIndex problemIndex;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final visibleCourses = courses.take(6).toList();
    final extraCount = courses.length - visibleCourses.length;

    return Wrap(
      spacing: 12,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final course in visibleCourses)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: problemIndex.paletteForCourse(course.id).background,
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(
                    color: problemIndex
                        .paletteForCourse(course.id)
                        .foreground
                        .withValues(alpha: 0.3),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(
                  course.id,
                  style: textTheme.labelSmall?.copyWith(
                    color: AppColors.onSurface,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        if (extraCount > 0)
          Text('+$extraCount more', style: textTheme.labelSmall),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: AppColors.errorContainer,
                borderRadius: BorderRadius.circular(3),
                border: Border.all(color: AppColors.error, width: 2),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              'Hard conflict',
              style: textTheme.labelSmall?.copyWith(color: AppColors.error),
            ),
          ],
        ),
      ],
    );
  }
}

class _FilterDropdown extends StatelessWidget {
  const _FilterDropdown({
    required this.label,
    required this.allLabel,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final String allLabel;
  final String? value;
  final List<({String id, String label})> items;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return SizedBox(
      width: 210,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: textTheme.labelSmall),
          const SizedBox(height: 4),
          Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.border),
            ),
            alignment: Alignment.center,
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String?>(
                value: value,
                isDense: true,
                isExpanded: true,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.onSurface,
                ),
                items: <DropdownMenuItem<String?>>[
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(
                      allLabel,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  for (final item in items)
                    DropdownMenuItem<String?>(
                      value: item.id,
                      child: Text(item.label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: onChanged,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class TimetableGrid extends StatefulWidget {
  const TimetableGrid({
    super.key,
    required this.problemIndex,
    required this.assignments,
    required this.conflictSessionIds,
  });

  final ProblemIndex problemIndex;
  final List<Assignment> assignments;
  final Set<String> conflictSessionIds;

  @override
  State<TimetableGrid> createState() => _TimetableGridState();
}

class _TimetableGridState extends State<TimetableGrid> {
  final ScrollController _horizontalController = ScrollController();
  final ScrollController _verticalController = ScrollController();

  double get _slotColumnWidth =>
      widget.problemIndex.problem.workingSchedule.effectiveSlotMinutes == 120
      ? 116
      : 88;

  String _formatSlotLabel(String slot) {
    final slotMinutes =
        widget.problemIndex.problem.workingSchedule.effectiveSlotMinutes;
    if (slotMinutes == 60) return slot;
    final startHour = int.tryParse(slot.split(':').first);
    if (startHour == null) return slot;
    final endHour = (startHour + slotMinutes ~/ 60).toString().padLeft(2, '0');
    return '$slot–$endHour:00';
  }
  static const double _dayColumnWidth = 176;

  @override
  void dispose() {
    _horizontalController.dispose();
    _verticalController.dispose();
    super.dispose();
  }

  Map<(String, String), List<Assignment>> _groupByCell() {
    final map = <(String, String), List<Assignment>>{};
    for (final assignment in widget.assignments) {
      final key = (assignment.day, assignment.slot);
      map.putIfAbsent(key, () => <Assignment>[]).add(assignment);
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    final days = widget.problemIndex.problem.workingSchedule.days;
    final slots = widget.problemIndex.problem.workingSchedule.slots;
    final cellAssignments = _groupByCell();

    return LayoutBuilder(
      builder: (context, constraints) {
        final minTableWidth = _slotColumnWidth + days.length * _dayColumnWidth;
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : minTableWidth;
        final tableWidth = availableWidth > minTableWidth
            ? availableWidth
            : minTableWidth;
        final colWidth = days.isEmpty
            ? _dayColumnWidth
            : (tableWidth - _slotColumnWidth) / days.length;
        final needsHorizontalScroll = tableWidth > availableWidth + 0.5;

        return Scrollbar(
          controller: _horizontalController,
          thumbVisibility: needsHorizontalScroll,
          child: SingleChildScrollView(
            controller: _horizontalController,
            scrollDirection: Axis.horizontal,
            child: Padding(
              padding: EdgeInsets.only(bottom: needsHorizontalScroll ? 10 : 0),
              child: Container(
                width: tableWidth,
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.border),
                  borderRadius: BorderRadius.circular(6),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildHeaderRow(context, days),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(context).height,
                      ),
                      child: Scrollbar(
                        controller: _verticalController,
                        thumbVisibility: slots.length > 6,
                        child: SingleChildScrollView(
                          controller: _verticalController,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < slots.length; i++)
                                _buildSlotRow(
                                  context,
                                  slots[i],
                                  days,
                                  cellAssignments,
                                  dayColumnWidth: colWidth,
                                  isLast: i == slots.length - 1,
                                ),
                            ],
                          ),
                        ),
                      ),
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

  Widget _buildHeaderRow(BuildContext context, List<String> days) {
    final headerStyle = Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: AppColors.onSurfaceVariant);

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surfaceVariant,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: _slotColumnWidth,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Text('Time Slot', style: headerStyle),
            ),
          ),
          for (final day in days)
            Expanded(
              child: Container(
                decoration: const BoxDecoration(
                  border: Border(left: BorderSide(color: AppColors.border)),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Text(
                  day,
                  textAlign: TextAlign.center,
                  style: headerStyle?.copyWith(color: AppColors.onSurface),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSlotRow(
    BuildContext context,
    String slot,
    List<String> days,
    Map<(String, String), List<Assignment>> cellAssignments, {
    required double dayColumnWidth,
    required bool isLast,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: _slotColumnWidth,
              color: AppColors.surface,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              alignment: Alignment.topLeft,
              child: Text(
                _formatSlotLabel(slot),
                style: AppTheme.monoSmall.copyWith(color: AppColors.muted),
              ),
            ),
            for (final day in days)
              Expanded(
                child: Container(
                  constraints: const BoxConstraints(minHeight: 72),
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    border: Border(left: BorderSide(color: AppColors.border)),
                  ),
                  padding: const EdgeInsets.all(6),
                  child: _buildCellContent(
                    cellAssignments[(day, slot)] ?? const <Assignment>[],
                    dayColumnWidth: dayColumnWidth,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCellContent(
    List<Assignment> sessions, {
    required double dayColumnWidth,
  }) {
    if (sessions.isEmpty) {
      return const SizedBox.shrink();
    }

    final canPlaceSideBySide =
        sessions.length == 2 &&
        dayColumnWidth >= 240 &&
        sessions.every(
          (s) =>
              s.courseId.length <= 10 &&
              !widget.conflictSessionIds.contains(s.sessionId),
        );

    if (canPlaceSideBySide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _SessionCard(
              assignment: sessions[0],
              problemIndex: widget.problemIndex,
              hasConflict: false,
              isNarrow: true,
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _SessionCard(
              assignment: sessions[1],
              problemIndex: widget.problemIndex,
              hasConflict: false,
              isNarrow: true,
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < sessions.length; i++) ...[
          if (i > 0) const SizedBox(height: 4),
          _SessionCard(
            assignment: sessions[i],
            problemIndex: widget.problemIndex,
            hasConflict: widget.conflictSessionIds.contains(
              sessions[i].sessionId,
            ),
          ),
        ],
      ],
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({
    required this.assignment,
    required this.problemIndex,
    required this.hasConflict,
    this.isNarrow = false,
  });

  final Assignment assignment;
  final ProblemIndex problemIndex;
  final bool hasConflict;
  final bool isNarrow;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final palette = problemIndex.paletteForCourse(assignment.courseId);
    final backgroundColor = hasConflict
        ? AppColors.errorContainer
        : palette.background;
    final foregroundColor = hasConflict
        ? AppColors.onErrorContainer
        : palette.foreground;
    final borderColor = hasConflict
        ? AppColors.error
        : palette.foreground.withValues(alpha: 0.25);

    final courseName = problemIndex.courseName(assignment.courseId);
    final lecturerName = problemIndex.lecturerName(assignment.lecturerId);
    final roomName = problemIndex.roomName(assignment.roomId);
    final groupsText = problemIndex.groupNames(assignment.groupIds).join(', ');

    final tooltipLines = <String>[
      '${assignment.courseId} — $courseName',
      'Room: $roomName',
      'Lecturer: $lecturerName',
      if (groupsText.isNotEmpty) 'Groups: $groupsText',
      if (hasConflict) 'Hard constraint conflict',
    ];

    return Tooltip(
      message: tooltipLines.join('\n'),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: borderColor, width: hasConflict ? 2 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    assignment.courseId,
                    style: AppTheme.monoSmall.copyWith(
                      fontWeight: FontWeight.w600,
                      color: foregroundColor,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (!hasConflict) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      roomName,
                      textAlign: TextAlign.right,
                      style: AppTheme.monoSmall.copyWith(
                        fontSize: 11,
                        color: foregroundColor,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                if (hasConflict) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.error,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Conflict',
                      style: textTheme.labelSmall?.copyWith(
                        color: AppColors.onPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 2),
            Text(
              courseName,
              style: textTheme.labelMedium?.copyWith(
                color: foregroundColor,
                letterSpacing: 0,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (hasConflict) ...[
              const SizedBox(height: 2),
              Text(
                roomName,
                style: AppTheme.monoSmall.copyWith(
                  fontSize: 11,
                  color: foregroundColor.withValues(alpha: 0.92),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 3),
            Row(
              children: [
                Expanded(
                  child: Text(
                    lecturerName,
                    style: textTheme.labelSmall?.copyWith(
                      color: foregroundColor.withValues(alpha: 0.9),
                      letterSpacing: 0,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (!isNarrow && groupsText.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      groupsText,
                      textAlign: TextAlign.right,
                      style: textTheme.labelSmall?.copyWith(
                        color: foregroundColor.withValues(alpha: 0.78),
                        letterSpacing: 0,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
