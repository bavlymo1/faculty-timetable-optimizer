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
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 720;
            final cards = <Widget>[
              MetricCard(
                label: 'Hard Violations',
                value: '${fitness.hardViolations}',
                detail: 'Must equal 0 for feasibility',
                tone: fitness.hardViolations == 0
                    ? StatusTone.success
                    : StatusTone.error,
                icon: fitness.hardViolations == 0
                    ? Icons.check_circle_outline
                    : Icons.error_outline,
              ),
              MetricCard(
                label: 'Soft Penalty',
                value: '${fitness.softPenalty}',
                detail: 'Lower indicates higher quality',
                tone: fitness.softPenalty == 0
                    ? StatusTone.success
                    : StatusTone.accent,
                icon: Icons.tune,
              ),
              MetricCard(
                label: 'Fitness (H, S)',
                value: '(${fitness.hardViolations}, ${fitness.softPenalty})',
                detail:
                    '${algorithmShortLabel(result.algorithm)} backend tuple',
                tone: StatusTone.primary,
                icon: Icons.analytics_outlined,
              ),
              MetricCard(
                label: 'Assigned Sessions',
                value: '${result.assignments.length}',
                detail: 'Stop: ${stopReasonLabel(result.metrics.stopReason)}',
                tone: StatusTone.neutral,
                icon: Icons.event_note_outlined,
              ),
            ];

            if (isWide) {
              return Row(
                children: [
                  for (var i = 0; i < cards.length; i++) ...[
                    if (i > 0) const SizedBox(width: 12),
                    Expanded(child: cards[i]),
                  ],
                ],
              );
            }

            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final card in cards) SizedBox(width: 240, child: card),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final hardCard = SectionCard(
              title: 'Hard Constraints',
              subtitle: 'Must Equal 0',
              trailing: StatusBadge(
                label: 'H = ${fitness.hardViolations}',
                tone: fitness.hardViolations == 0
                    ? StatusTone.success
                    : StatusTone.error,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _BreakdownRow(
                    label: 'Lecturer conflicts',
                    description: 'Same lecturer scheduled in multiple sessions at the same time',
                    count: breakdown.lecturerConflicts,
                    isHard: true,
                  ),
                  const Divider(height: 20),
                  _BreakdownRow(
                    label: 'Classroom conflicts',
                    description: 'Same classroom assigned to multiple sessions at the same time',
                    count: breakdown.roomConflicts,
                    isHard: true,
                  ),
                  const Divider(height: 20),
                  _BreakdownRow(
                    label: 'Mandatory student-group conflicts',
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
              trailing: StatusBadge(
                label: 'S = ${fitness.softPenalty}',
                tone: fitness.softPenalty == 0
                    ? StatusTone.success
                    : StatusTone.warning,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _BreakdownRow(
                    label: 'Elective overlaps',
                    description: 'Weight 5 per elective pair overlap',
                    count: breakdown.electiveOverlaps,
                    isHard: false,
                  ),
                  const Divider(height: 20),
                  _BreakdownRow(
                    label: 'Student timetable gaps',
                    description: 'Weight 1 per idle slot gap for a group',
                    count: breakdown.studentGaps,
                    isHard: false,
                  ),
                ],
              ),
            );

            if (constraints.maxWidth >= 880) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: hardCard),
                  const SizedBox(width: 16),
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
              '${result.constraintDetails.length} recorded detail(s) resolved against job problem snapshot',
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
  });

  final String label;
  final String description;
  final int count;
  final bool isHard;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final StatusTone tone;
    if (count == 0) {
      tone = StatusTone.success;
    } else if (isHard) {
      tone = StatusTone.error;
    } else {
      tone = StatusTone.warning;
    }

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: textTheme.titleSmall),
              const SizedBox(height: 2),
              Text(description, style: textTheme.bodySmall),
            ],
          ),
        ),
        const SizedBox(width: 12),
        StatusBadge(label: '$count', tone: tone, showDot: false),
      ],
    );
  }
}

class _ConstraintDetailsTable extends StatelessWidget {
  const _ConstraintDetailsTable({
    required this.details,
    required this.problemIndex,
  });

  final List<ConstraintDetail> details;
  final ProblemIndex problemIndex;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final headerStyle = textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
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
              columnSpacing: 20,
              horizontalMargin: 14,
              border: TableBorder.all(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(6),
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
                for (final detail in details)
                  _buildRow(context, detail, textTheme),
              ],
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
    final hard = isHardConstraint(detail.kind);
    final resolvedResources = detail.resourceIds
        .map((id) => problemIndex.resolveResourceName(detail.kind, id))
        .join(', ');

    return DataRow(
      cells: [
        DataCell(
          StatusBadge(
            label: hard ? 'Hard' : 'Soft',
            tone: hard ? StatusTone.error : StatusTone.warning,
            mono: false,
          ),
        ),
        DataCell(
          Text(constraintTypeLabel(detail.kind), style: textTheme.bodyMedium),
        ),
        DataCell(
          Text(
            resolvedResources.isEmpty ? '—' : resolvedResources,
            style: textTheme.bodyMedium,
          ),
        ),
        DataCell(Text(detail.day, style: textTheme.bodyMedium)),
        DataCell(
          Text(
            detail.slots.isEmpty ? '—' : detail.slots.join(', '),
            style: AppTheme.monoSmall,
          ),
        ),
        DataCell(
          Text(
            detail.sessionIds.isEmpty ? '—' : detail.sessionIds.join(', '),
            style: AppTheme.monoSmall,
          ),
        ),
        DataCell(Text('${detail.count}', style: AppTheme.monoSmall)),
      ],
    );
  }
}
