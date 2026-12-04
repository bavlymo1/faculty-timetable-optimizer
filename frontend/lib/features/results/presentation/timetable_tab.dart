import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_state.dart';
import '../../../core/widgets/section_card.dart';
import '../../../core/widgets/status_badge.dart';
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
      if (isHardConstraint(detail.kind)) {
        ids.addAll(detail.sessionIds);
      }
    }
    return ids;
  }

  @override
  Widget build(BuildContext context) {
    final problemIndex = ProblemIndex(widget.problem);
    final filteredAssignments = _filterAssignments(widget.result.assignments);
    final conflictSessionIds = _hardConflictSessionIds();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionCard(
          title: 'Filter Timetable',
          subtitle:
              'Showing ${filteredAssignments.length} of ${widget.result.assignments.length} scheduled sessions',
          trailing: OutlinedButton.icon(
            onPressed: _hasActiveFilters ? _resetFilters : null,
            icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
            label: const Text('Reset Filters'),
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _FilterDropdown(
                label: 'Student Group',
                allLabel: 'All groups',
                value: _selectedGroupId,
                items: [
                  for (final g in widget.problem.studentGroups)
                    (id: g.id, label: g.name),
                ],
                onChanged: (value) => setState(() => _selectedGroupId = value),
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
                onChanged: (value) => setState(() => _selectedRoomId = value),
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
              onPressed: _resetFilters,
              child: const Text('Reset Filters'),
            ),
          )
        else
          SectionCard(
            title: 'Weekly Schedule',
            subtitle:
                '${widget.problem.workingSchedule.days.length} days · ${widget.problem.workingSchedule.slots.length} time slots',
            trailing: conflictSessionIds.isNotEmpty
                ? const StatusBadge(
                    label: 'Conflicts highlighted',
                    tone: StatusTone.error,
                    icon: Icons.warning_amber_rounded,
                    mono: false,
                  )
                : null,
            child: TimetableGrid(
              problemIndex: problemIndex,
              assignments: filteredAssignments,
              conflictSessionIds: conflictSessionIds,
            ),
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
    return SizedBox(
      width: 240,
      child: InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String?>(
            value: value,
            isDense: true,
            isExpanded: true,
            items: <DropdownMenuItem<String?>>[
              DropdownMenuItem<String?>(
                value: null,
                child: Text(
                  allLabel,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: AppColors.onSurfaceVariant),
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

  static const double _slotColumnWidth = 88;
  static const double _dayColumnWidth = 216;
  static const double _maxGridHeight = 680;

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

        return Scrollbar(
          controller: _horizontalController,
          thumbVisibility: tableWidth > availableWidth,
          child: SingleChildScrollView(
            controller: _horizontalController,
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: tableWidth,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: _maxGridHeight),
                child: Scrollbar(
                  controller: _verticalController,
                  child: SingleChildScrollView(
                    controller: _verticalController,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.border),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildHeaderRow(context, days),
                          for (var i = 0; i < slots.length; i++)
                            _buildSlotRow(
                              context,
                              slots[i],
                              days,
                              cellAssignments,
                              isLast: i == slots.length - 1,
                            ),
                        ],
                      ),
                    ),
                  ),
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
        ?.copyWith(fontWeight: FontWeight.w600);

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
              child: Text('Time', style: headerStyle),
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
                  style: headerStyle,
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
    required bool isLast,
  }) {
    return Container(
      decoration: BoxDecoration(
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
              color: AppColors.background,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              alignment: Alignment.topLeft,
              child: Text(slot, style: AppTheme.monoMedium),
            ),
            for (final day in days)
              Expanded(
                child: Container(
                  constraints: const BoxConstraints(minHeight: 84),
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    border: Border(left: BorderSide(color: AppColors.border)),
                  ),
                  padding: const EdgeInsets.all(6),
                  child: _buildCellContent(
                    cellAssignments[(day, slot)] ?? const <Assignment>[],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCellContent(List<Assignment> sessions) {
    if (sessions.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < sessions.length; i++) ...[
          if (i > 0) const SizedBox(height: 6),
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
  });

  final Assignment assignment;
  final ProblemIndex problemIndex;
  final bool hasConflict;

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
        : palette.foreground.withValues(alpha: 0.22);

    final courseName = problemIndex.courseName(assignment.courseId);
    final lecturerName = problemIndex.lecturerName(assignment.lecturerId);
    final roomName = problemIndex.roomName(assignment.roomId);
    final groupsText = problemIndex.groupNames(assignment.groupIds).join(', ');

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borderColor, width: hasConflict ? 1.5 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: foregroundColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  assignment.courseId,
                  style: AppTheme.monoSmall.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: foregroundColor,
                  ),
                ),
              ),
              const Spacer(),
              if (hasConflict)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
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
          ),
          const SizedBox(height: 4),
          Text(
            courseName,
            style: textTheme.titleSmall?.copyWith(
              color: foregroundColor,
              fontSize: 13,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          _SessionMetaRow(
            icon: Icons.person_outline,
            text: lecturerName,
            color: foregroundColor,
          ),
          const SizedBox(height: 2),
          _SessionMetaRow(
            icon: Icons.meeting_room_outlined,
            text: roomName,
            color: foregroundColor,
          ),
          if (groupsText.isNotEmpty) ...[
            const SizedBox(height: 2),
            _SessionMetaRow(
              icon: Icons.groups_outlined,
              text: groupsText,
              color: foregroundColor,
            ),
          ],
        ],
      ),
    );
  }
}

class _SessionMetaRow extends StatelessWidget {
  const _SessionMetaRow({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 12, color: color.withValues(alpha: 0.85)),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontSize: 11.5,
              height: 15 / 11.5,
              color: color.withValues(alpha: 0.92),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
