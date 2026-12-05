import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_state.dart';
import '../../../core/widgets/section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../optimization/models/optimization_models.dart';
import '../../problem_setup/models/problem_models.dart';
import 'results_helpers.dart';

class ConstraintAnalysisTab extends StatelessWidget {
  const ConstraintAnalysisTab({
    super.key,
    required this.job,
    required this.problem,
    required this.result,
  });

  final Job job;
  final Problem problem;
  final AlgorithmResult result;

  @override
  Widget build(BuildContext context) {
    final problemIndex = ProblemIndex(problem);
    final breakdown = result.constraintBreakdown;
    final fitness = result.fitness;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildSolutionBanner(),
        const SizedBox(height: 16),
        SummaryStrip(
          cells: <SummaryCellData>[
            (
              label: 'Fitness (Hard, Soft)',
              value: '(${fitness.hardViolations}, ${fitness.softPenalty})',
              valueColor: AppColors.primary,
            ),
            (
              label: 'Hard Violations',
              value: '${fitness.hardViolations}',
              valueColor: fitness.hardViolations == 0
                  ? AppColors.success
                  : AppColors.error,
            ),
            (
              label: 'Soft Penalty',
              value: '${fitness.softPenalty}',
              valueColor: fitness.softPenalty == 0
                  ? AppColors.success
                  : AppColors.onWarningContainer,
            ),
            (
              label: 'Assigned Sessions',
              value: '${result.assignments.length}',
              valueColor: null,
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final hardCard = SectionCard(
              title: 'Hard Constraints',
              subtitle: 'Must Equal 0',
              showHeaderDivider: true,
              trailing: Text(
                '${fitness.hardViolations} ${fitness.hardViolations == 1 ? 'Violation' : 'Violations'}',
                style: AppTheme.monoSmall.copyWith(
                  color: fitness.hardViolations == 0
                      ? AppColors.success
                      : AppColors.error,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _BreakdownRow(
                    label: 'Lecturer scheduling conflicts',
                    description: 'Same lecturer scheduled in multiple sessions at the same time',
                    count: breakdown.lecturerConflicts,
                    isHard: true,
                  ),
                  const Divider(height: 1),
                  _BreakdownRow(
                    label: 'Classroom scheduling conflicts',
                    description: 'Same classroom assigned to multiple sessions at the same time',
                    count: breakdown.roomConflicts,
                    isHard: true,
                  ),
                  const Divider(height: 1),
                  _BreakdownRow(
                    label: 'Mandatory student-group course overlaps',
                    description: 'Same student group booked in overlapping mandatory sessions',
                    count: breakdown.groupConflicts,
                    isHard: true,
                  ),
                ],
              ),
            );

            final softCard = SectionCard(
              title: 'Soft Constraints',
              subtitle: 'S = 5 * elective_overlaps + 1 * student_gaps',
              showHeaderDivider: true,
              trailing: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: fitness.softPenalty == 0
                      ? AppColors.successContainer
                      : AppColors.warningContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${fitness.softPenalty} Total Penalty',
                  style: AppTheme.monoSmall.copyWith(
                    color: fitness.softPenalty == 0
                        ? AppColors.onSuccessContainer
                        : AppColors.onWarningContainer,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _BreakdownRow(
                    label:
                        'Conflicting elective course combinations (weight 5)',
                    description:
                        '${breakdown.electiveOverlaps} × 5 = ${breakdown.electiveOverlaps * 5} penalty',
                    count: breakdown.electiveOverlaps,
                    isHard: false,
                    pillSuffix: breakdown.electiveOverlaps == 1
                        ? 'overlap'
                        : 'overlaps',
                  ),
                  const Divider(height: 1),
                  _BreakdownRow(
                    label: 'Unnecessary gaps in student-group timetables (weight 1)',
                    description:
                        '${breakdown.studentGaps} × 1 = ${breakdown.studentGaps} penalty',
                    count: breakdown.studentGaps,
                    isHard: false,
                    pillSuffix: 'idle slots',
                  ),
                ],
              ),
            );

            if (constraints.maxWidth >= 880) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: hardCard),
                  const SizedBox(width: 24),
                  Expanded(child: softCard),
                ],
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [hardCard, const SizedBox(height: 16), softCard],
            );
          },
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'Constraint Violation Details',
          subtitle:
              '${result.constraintDetails.length} recorded ${result.constraintDetails.length == 1 ? 'detail' : 'details'} resolved against job problem snapshot',
          child: result.constraintDetails.isEmpty
              ? const EmptyStatePanel(
                  icon: Icons.verified_outlined,
                  title: 'No Constraint Violations Recorded',
                  description: 'All hard and soft constraint checks reported zero individual violation records for this result.',
                )
              : _ConstraintDetailsTable(
                  details: result.constraintDetails,
                  problemIndex: problemIndex,
                ),
        ),
      ],
    );
  }

  Widget _buildSolutionBanner() {
    if (isPartialSolution(job, result)) {
      return FeedbackBanner(
        tone: StatusTone.warning,
        title: 'Partial Solution',
        message:
            'This optimization run did not run to full completion (status: ${job.status.value}, stop reason: ${stopReasonLabel(result.metrics.stopReason)}). Snapshot shows H = ${result.fitness.hardViolations}, S = ${result.fitness.softPenalty}.',
      );
    }

    if (result.feasible && result.fitness.hardViolations == 0) {
      return FeedbackBanner(
        tone: StatusTone.success,
        title: 'Feasible Solution',
        message:
            'All hard constraints are satisfied (0 hard violations) with soft penalty S = ${result.fitness.softPenalty}.',
      );
    }

    return FeedbackBanner(
      tone: StatusTone.error,
      title: 'Infeasible Solution',
      message:
          'This timetable has ${result.fitness.hardViolations} hard constraint violation(s) and soft penalty S = ${result.fitness.softPenalty}.',
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    required this.label,
    required this.description,
    required this.count,
    required this.isHard,
    this.pillSuffix,
  });

  final String label;
  final String description;
  final int count;
  final bool isHard;
  final String? pillSuffix;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(description, style: textTheme.labelSmall),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (isHard)
            Text(
              '$count',
              style: AppTheme.monoSmall.copyWith(
                fontWeight: FontWeight.w600,
                color: count == 0 ? AppColors.success : AppColors.error,
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: count == 0
                    ? AppColors.successContainer
                    : AppColors.warningContainer,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                pillSuffix == null ? '$count' : '$count $pillSuffix',
                style: AppTheme.monoSmall.copyWith(
                  fontWeight: FontWeight.w600,
                  color: count == 0
                      ? AppColors.onSuccessContainer
                      : AppColors.onWarningContainer,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ConstraintDetailsTable extends StatefulWidget {
  const _ConstraintDetailsTable({
    required this.details,
    required this.problemIndex,
  });

  final List<ConstraintDetail> details;
  final ProblemIndex problemIndex;

  @override
  State<_ConstraintDetailsTable> createState() =>
      _ConstraintDetailsTableState();
}

class _ConstraintDetailsTableState extends State<_ConstraintDetailsTable> {
  final ScrollController _horizontalController = ScrollController();

  @override
  void dispose() {
    _horizontalController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final headerStyle = textTheme.labelMedium;

    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(6),
          ),
          clipBehavior: Clip.antiAlias,
          child: Scrollbar(
            controller: _horizontalController,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _horizontalController,
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: constraints.hasBoundedWidth
                      ? constraints.maxWidth
                      : 760,
                ),
                child: DataTable(
                  headingRowColor: WidgetStateProperty.all(
                    AppColors.surfaceVariant,
                  ),
                  headingRowHeight: 38,
                  dataRowMinHeight: 44,
                  dataRowMaxHeight: 68,
                  columnSpacing: 20,
                  horizontalMargin: 14,
                  border: const TableBorder(
                    horizontalInside: BorderSide(color: AppColors.border),
                  ),
                  columns: [
                    DataColumn(label: Text('Severity', style: headerStyle)),
                    DataColumn(label: Text('Type', style: headerStyle)),
                    DataColumn(label: Text('Resources', style: headerStyle)),
                    DataColumn(label: Text('Day', style: headerStyle)),
                    DataColumn(label: Text('Slots', style: headerStyle)),
                    DataColumn(label: Text('Session IDs', style: headerStyle)),
                    DataColumn(label: Text('Count', style: headerStyle)),
                  ],
                  rows: [
                    for (final detail in widget.details)
                      _buildRow(context, detail, textTheme),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  DataRow _buildRow(
    BuildContext context,
    ConstraintDetail detail,
    TextTheme textTheme,
  ) {
    final hard = detail.kind.isHard;
    final resolvedResources = detail.resourceIds
        .map((id) => widget.problemIndex.resolveResourceName(detail.kind, id))
        .join(', ');
    final resourcesLabel = resolvedResources.isEmpty ? '—' : resolvedResources;
    final slotsLabel = detail.slots.isEmpty ? '—' : detail.slots.join(', ');
    final sessionsLabel = detail.sessionIds.isEmpty
        ? '—'
        : detail.sessionIds.join(', ');

    return DataRow(
      cells: [
        DataCell(
          StatusBadge(
            label: hard ? 'Hard' : 'Soft',
            tone: hard ? StatusTone.error : StatusTone.warning,
            showDot: false,
            mono: false,
          ),
        ),
        DataCell(
          Text(
            constraintTypeLabel(detail.kind),
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.onSurface,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        DataCell(
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Tooltip(
              message: resourcesLabel,
              child: Text(
                resourcesLabel,
                style: detail.kind == ConstraintKind.electiveOverlap
                    ? AppTheme.monoSmall.copyWith(color: AppColors.primary)
                    : textTheme.bodySmall?.copyWith(color: AppColors.onSurface),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
        DataCell(Text(detail.day, style: textTheme.bodySmall)),
        DataCell(
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Text(
              slotsLabel,
              style: AppTheme.monoSmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        DataCell(
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(
              sessionsLabel,
              style: AppTheme.monoSmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        DataCell(Text('${detail.count}', style: AppTheme.monoSmall)),
      ],
    );
  }
}
