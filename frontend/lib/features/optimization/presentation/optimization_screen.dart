import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/chart_axis_utils.dart';
import '../../../core/widgets/feedback_state.dart';
import '../../../core/widgets/section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../problem_setup/models/problem_models.dart';
import '../cubit/optimization_cubit.dart';
import '../cubit/optimization_state.dart';
import '../models/optimization_models.dart';
import 'job_history_dialog.dart';
import 'job_status_helpers.dart';

const Problem _emptyProblem = Problem(
  courses: <Course>[],
  lecturers: <Lecturer>[],
  rooms: <Classroom>[],
  studentGroups: <StudentGroup>[],
  electivePairs: <ElectivePair>[],
  requirementsMatrix: <String, Map<String, int>>{},
  workingSchedule: WorkingSchedule(days: <String>[], slots: <String>[]),
);

class OptimizationScreen extends StatelessWidget {
  const OptimizationScreen({
    super.key,
    this.problem = _emptyProblem,
    this.problemVersion = 0,
    this.isProblemValid = false,
    this.onViewResults,
    this.onOpenSetup,
    this.onOpenHistory,
  });

  final Problem problem;
  final int problemVersion;
  final bool isProblemValid;
  final VoidCallback? onViewResults;
  final VoidCallback? onOpenSetup;
  final VoidCallback? onOpenHistory;

  @override
  Widget build(BuildContext context) {
    OptimizationCubit? existingCubit;
    try {
      existingCubit = context.read<OptimizationCubit>();
    } on ProviderNotFoundException {
      existingCubit = null;
    }

    final workspace = _OptimizationWorkspace(
      problem: problem,
      problemVersion: problemVersion,
      isProblemValid: isProblemValid,
      onViewResults: onViewResults,
      onOpenSetup: onOpenSetup,
      onOpenHistory: onOpenHistory,
    );

    if (existingCubit != null) {
      return workspace;
    }

    return BlocProvider<OptimizationCubit>(
      create: (_) => OptimizationCubit(apiClient: ApiClient()),
      child: workspace,
    );
  }
}

class _OptimizationWorkspace extends StatefulWidget {
  const _OptimizationWorkspace({
    required this.problem,
    required this.problemVersion,
    required this.isProblemValid,
    this.onViewResults,
    this.onOpenSetup,
    this.onOpenHistory,
  });

  final Problem problem;
  final int problemVersion;
  final bool isProblemValid;
  final VoidCallback? onViewResults;
  final VoidCallback? onOpenSetup;
  final VoidCallback? onOpenHistory;

  @override
  State<_OptimizationWorkspace> createState() => _OptimizationWorkspaceState();
}

class _OptimizationWorkspaceState extends State<_OptimizationWorkspace> {
  bool _hasParseErrors = false;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return BlocBuilder<OptimizationCubit, OptimizationState>(
      builder: (context, state) {
        final cubit = context.read<OptimizationCubit>();
        final isLocked = state.isSubmitting || state.hasActiveJob;
        final canStart =
            widget.isProblemValid &&
            state.isConfigValid &&
            !_hasParseErrors &&
            !isLocked;
        final statusInfo = jobStatusBadgeMeta(state.activeStatus);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Algorithm Execution Workspace',
                        style: textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Select an optimization mode, configure parameters, and run the solver.',
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                _WorkspaceStatePill(
                  label: statusInfo.label,
                  dotColor: state.activeStatus == null
                      ? AppColors.accent
                      : statusToneColors(statusInfo.tone).accent,
                ),
              ],
            ),
            const SizedBox(height: 16),
            _ModeSelector(
              selectedMode: state.mode,
              enabled: !isLocked,
              onSelected: cubit.setMode,
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final configCard = SectionCard(
                  title: 'Algorithm Configuration',
                  subtitle:
                      'Configure evolutionary parameters and stopping budgets.',
                  showHeaderDivider: true,
                  trailing: OutlinedButton.icon(
                    style: AppTheme.compactOutlinedButtonStyle,
                    onPressed: isLocked
                        ? null
                        : () {
                            FocusScope.of(context).unfocus();
                            cubit.resetDefaults();
                          },
                    icon: const Icon(Icons.restart_alt, size: 16),
                    label: const Text('Reset to Defaults'),
                  ),
                  child: _ParameterForm(
                    config: state.config,
                    mode: state.mode,
                    configErrors: state.configErrors,
                    enabled: !isLocked,
                    onConfigChanged: cubit.updateConfig,
                    onParseErrorChanged: (hasError) {
                      if (hasError != _hasParseErrors) {
                        setState(() => _hasParseErrors = hasError);
                      }
                    },
                  ),
                );

                final controlsCard = SectionCard(
                  title: 'Execution Controls',
                  subtitle: 'Run the optimization and open the generated timetable upon completion.',
                  showHeaderDivider: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ProblemReadinessBanner(
                        problem: widget.problem,
                        problemVersion: widget.problemVersion,
                        isProblemValid: widget.isProblemValid,
                        submittedProblemVersion: state.submittedProblemVersion,
                        hasCurrentJob: state.currentJob != null,
                        onOpenSetup: widget.onOpenSetup,
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: canStart
                            ? () => cubit.startRun(
                                problemSnapshot: widget.problem,
                                problemVersion: widget.problemVersion,
                                isProblemValid: widget.isProblemValid,
                              )
                            : null,
                        icon: state.isSubmitting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.onPrimary,
                                ),
                              )
                            : const Icon(Icons.play_arrow_rounded, size: 18),
                        label: Text(
                          state.isSubmitting
                              ? 'Submitting...'
                              : 'Start Optimization',
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed:
                            widget.onOpenHistory ??
                            () => JobHistoryDialog.show(context),
                        icon: const Icon(Icons.history, size: 18),
                        label: const Text('Open Job History'),
                      ),
                      if (state.configErrors.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        FeedbackBanner(
                          tone: StatusTone.error,
                          title: 'Configuration Validation Errors',
                          message: state.configErrors
                              .map((issue) => issue.message)
                              .join('\n'),
                        ),
                      ],
                      if (state.submissionError != null) ...[
                        const SizedBox(height: 14),
                        FeedbackBanner(
                          tone: StatusTone.error,
                          title: 'Submission Error',
                          message: state.submissionError!,
                        ),
                      ],
                    ],
                  ),
                );

                if (constraints.maxWidth >= 960) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 8, child: configCard),
                      const SizedBox(width: 24),
                      Expanded(flex: 4, child: controlsCard),
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    configCard,
                    const SizedBox(height: 16),
                    controlsCard,
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            if (state.activeJobId != null || state.currentJob != null)
              _LiveJobMonitoringCard(
                state: state,
                onCancel: cubit.cancelActiveJob,
                onViewResults: widget.onViewResults,
              )
            else
              const EmptyStatePanel(
                icon: Icons.monitor_heart_outlined,
                title: 'No Active Optimization Job',
                description: 'Start a Genetic Algorithm, Memetic Algorithm, or Comparison run above, or open a recorded run from Job History.',
              ),
          ],
        );
      },
    );
  }
}

class _LiveJobMonitoringCard extends StatelessWidget {
  const _LiveJobMonitoringCard({
    required this.state,
    required this.onCancel,
    this.onViewResults,
  });

  final OptimizationState state;
  final VoidCallback onCancel;
  final VoidCallback? onViewResults;

  @override
  Widget build(BuildContext context) {
    final job = state.currentJob;
    final jobId = state.activeJobId ?? job?.jobId ?? '—';
    final effectiveStatus = state.activeStatus ?? job?.status;
    final statusInfo = jobStatusBadgeMeta(effectiveStatus);
    final progress = job?.progress;
    final isActive = effectiveStatus?.isActive ?? false;
    final isCancelling =
        state.isCancelling || effectiveStatus == JobStatus.cancelling;
    final isCompare =
        (job?.algorithm ?? state.mode) == OptimizationMode.compare;
    final activeAlgoLabel = progress != null
        ? progress.algorithm.value.toUpperCase()
        : (job?.algorithm.value.toUpperCase() ??
              state.mode.value.toUpperCase());

    final genText = progress != null
        ? '${progress.generation} / ${progress.maxGenerations}'
        : '0 / ${state.config.maxGenerations}';
    final evalText = progress != null
        ? '${progress.fitnessEvaluations} / ${progress.evaluationBudget}'
        : '0 / ${state.config.evaluationBudget}';
    final hardText = progress?.fitness != null
        ? '${progress!.fitness!.hardViolations}'
        : '—';
    final softText = progress?.fitness != null
        ? '${progress!.fitness!.softPenalty}'
        : '—';
    final elapsedText = progress != null ? '${progress.elapsedMs} ms' : '—';

    return SectionCard(
      title: 'Live Job Monitoring',
      subtitle: 'Job ID: $jobId',
      showHeaderDivider: true,
      trailing: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          StatusBadge(label: statusInfo.label, tone: statusInfo.tone),
          if (isActive)
            OutlinedButton.icon(
              style: AppTheme.compactOutlinedButtonStyle,
              onPressed: isCancelling ? null : onCancel,
              icon: const Icon(Icons.stop_circle_outlined, size: 16),
              label: Text(
                isCancelling ? 'Cancelling...' : 'Cancel Optimization',
              ),
            ),
          if (state.hasResults)
            FilledButton.icon(
              style: AppTheme.compactPrimaryButtonStyle,
              onPressed: onViewResults ?? () {},
              icon: const Icon(Icons.table_chart_outlined, size: 16),
              label: const Text('View Detailed Results'),
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.transientPollWarning != null) ...[
            FeedbackBanner(
              tone: StatusTone.warning,
              title:
                  'Polling Interrupted (Retrying #${state.consecutivePollFailures})',
              message: state.transientPollWarning!,
            ),
            const SizedBox(height: 12),
          ],
          if (job?.status == JobStatus.failed && job?.error != null) ...[
            FeedbackBanner(
              tone: StatusTone.error,
              title: 'Job Failed (${job!.error!.code})',
              message: job.error!.message,
            ),
            const SizedBox(height: 12),
          ],
          if (isCompare) ...[
            _ComparePhaseStrip(job: job, effectiveStatus: effectiveStatus),
            const SizedBox(height: 14),
          ],
          SummaryStrip(
            cells: <SummaryCellData>[
              (
                label: 'Active Algorithm',
                value: activeAlgoLabel,
                valueColor: isActive ? AppColors.primary : null,
              ),
              (label: 'Generations', value: genText, valueColor: null),
              (label: 'Evaluations', value: evalText, valueColor: null),
              (
                label: 'Hard Violations',
                value: hardText,
                valueColor: progress?.fitness == null
                    ? null
                    : (progress!.fitness!.hardViolations == 0
                          ? AppColors.success
                          : AppColors.error),
              ),
              (
                label: 'Soft Penalty',
                value: softText,
                valueColor: progress?.fitness == null ? null : AppColors.accent,
              ),
              (label: 'Elapsed Time', value: elapsedText, valueColor: null),
            ],
          ),
          const SizedBox(height: 16),
          _ConvergenceChartPanel(history: progress?.history ?? const []),
        ],
      ),
    );
  }
}

class _ComparePhaseStrip extends StatelessWidget {
  const _ComparePhaseStrip({required this.job, required this.effectiveStatus});

  final Job? job;
  final JobStatus? effectiveStatus;

  ({String label, StatusTone tone}) _gaPhase() {
    final gaResult = job?.results.ga;
    if (gaResult != null) {
      if (gaResult.metrics.stopReason == StopReason.cancelled) {
        return (label: 'Cancelled', tone: StatusTone.warning);
      }
      return (label: 'Completed', tone: StatusTone.success);
    }
    final activeAlgo = job?.progress?.algorithm;
    if (effectiveStatus == JobStatus.cancelling &&
        activeAlgo == AlgorithmType.ga) {
      return (label: 'Cancelling', tone: StatusTone.warning);
    }
    if (effectiveStatus == JobStatus.running &&
        activeAlgo == AlgorithmType.ga) {
      return (label: 'Active', tone: StatusTone.accent);
    }
    if (effectiveStatus == JobStatus.cancelled) {
      return (label: 'Cancelled', tone: StatusTone.warning);
    }
    if (effectiveStatus == JobStatus.failed) {
      return (label: 'Failed', tone: StatusTone.error);
    }
    return (label: 'Queued', tone: StatusTone.neutral);
  }

  ({String label, StatusTone tone}) _maPhase() {
    final maResult = job?.results.ma;
    if (maResult != null) {
      if (maResult.metrics.stopReason == StopReason.cancelled ||
          effectiveStatus == JobStatus.cancelled) {
        return (label: 'Cancelled', tone: StatusTone.warning);
      }
      return (label: 'Completed', tone: StatusTone.success);
    }
    if (job?.results.ga?.metrics.stopReason == StopReason.cancelled) {
      return (label: 'Not Started', tone: StatusTone.neutral);
    }
    final activeAlgo = job?.progress?.algorithm;
    if (effectiveStatus == JobStatus.cancelling &&
        activeAlgo == AlgorithmType.ma) {
      return (label: 'Cancelling', tone: StatusTone.warning);
    }
    if (effectiveStatus == JobStatus.running &&
        activeAlgo == AlgorithmType.ma) {
      return (label: 'Active', tone: StatusTone.accent);
    }
    if (effectiveStatus == JobStatus.cancelled) {
      return (label: 'Cancelled', tone: StatusTone.warning);
    }
    if (effectiveStatus == JobStatus.failed) {
      return (label: 'Failed', tone: StatusTone.error);
    }
    return (label: 'Queued', tone: StatusTone.neutral);
  }

  @override
  Widget build(BuildContext context) {
    final ga = _gaPhase();
    final ma = _maPhase();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('GA Phase', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(width: 8),
              StatusBadge(label: ga.label, tone: ga.tone),
            ],
          ),
          const Icon(Icons.arrow_forward, size: 16, color: AppColors.muted),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('MA Phase', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(width: 8),
              StatusBadge(label: ma.label, tone: ma.tone),
            ],
          ),
        ],
      ),
    );
  }
}

class _ConvergenceChartPanel extends StatelessWidget {
  const _ConvergenceChartPanel({required this.history});

  final List<HistoryPoint> history;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 16, 10),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Live Convergence', style: textTheme.titleSmall),
              const Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  _ChartLegendItem(
                    color: AppColors.error,
                    label: 'Hard Violations',
                  ),
                  _ChartLegendItem(
                    color: AppColors.accent,
                    label: 'Soft Penalty',
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 204,
            child: history.isEmpty
                ? Center(
                    child: Text(
                      'Waiting for convergence samples...',
                      style: textTheme.bodySmall,
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.only(top: 6, right: 8),
                    child: _buildChart(history),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildChart(List<HistoryPoint> points) {
    final hardSpots = decimateSpots(<FlSpot>[
      for (final p in points)
        FlSpot(p.generation.toDouble(), p.fitness.hardViolations.toDouble()),
    ]);
    final softSpots = decimateSpots(<FlSpot>[
      for (final p in points)
        FlSpot(p.generation.toDouble(), p.fitness.softPenalty.toDouble()),
    ]);

    final rawMinX = points.map((p) => p.generation.toDouble()).reduce(math.min);
    final rawMaxX = points.map((p) => p.generation.toDouble()).reduce(math.max);
    final xScale = computeXAxisBounds(rawMinX, rawMaxX);

    final rawMaxY = points
        .map(
          (p) => math
              .max(p.fitness.hardViolations, p.fitness.softPenalty)
              .toDouble(),
        )
        .reduce(math.max);
    final yScale = computeIntegerYAxis(rawMaxY);
    final showDots = hardSpots.length <= 24;

    return LineChart(
      LineChartData(
        minX: xScale.minX,
        maxX: xScale.maxX,
        minY: 0,
        maxY: yScale.maxY,
        clipData: const FlClipData.none(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: yScale.interval,
          getDrawingHorizontalLine: (_) => const FlLine(
            color: AppColors.border,
            strokeWidth: 1,
            dashArray: <int>[3, 3],
          ),
        ),
        borderData: FlBorderData(
          show: true,
          border: const Border(
            left: BorderSide(color: AppColors.outline),
            bottom: BorderSide(color: AppColors.outline),
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: yScale.reservedSize,
              interval: yScale.interval,
              getTitlesWidget: (value, meta) {
                if ((value - value.roundToDouble()).abs() > 1e-6) {
                  return const SizedBox.shrink();
                }
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    formatCompactTick(value),
                    style: AppTheme.monoSmall.copyWith(color: AppColors.muted),
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 26,
              interval: xScale.interval,
              getTitlesWidget: (value, meta) {
                if (!shouldShowXAxisTick(
                  value: value,
                  min: xScale.minX,
                  max: xScale.maxX,
                  interval: xScale.interval,
                  isSinglePoint: xScale.isSinglePoint,
                )) {
                  return const SizedBox.shrink();
                }
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    formatCompactTick(value, prefix: 'G'),
                    style: AppTheme.monoSmall.copyWith(color: AppColors.muted),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => AppColors.surface,
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                final isHard = spot.barIndex == 0;
                return LineTooltipItem(
                  '${isHard ? 'Hard' : 'Soft'}: ${spot.y.round()}',
                  AppTheme.monoSmall.copyWith(
                    color: isHard ? AppColors.error : AppColors.accent,
                  ),
                );
              }).toList();
            },
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: hardSpots,
            color: AppColors.error,
            barWidth: 2,
            isCurved: false,
            dotData: FlDotData(show: showDots),
          ),
          LineChartBarData(
            spots: softSpots,
            color: AppColors.accent,
            barWidth: 2,
            isCurved: false,
            dotData: FlDotData(show: showDots),
          ),
        ],
      ),
    );
  }
}

class _ChartLegendItem extends StatelessWidget {
  const _ChartLegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 3,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _ProblemReadinessBanner extends StatelessWidget {
  const _ProblemReadinessBanner({
    required this.problem,
    required this.problemVersion,
    required this.isProblemValid,
    required this.submittedProblemVersion,
    required this.hasCurrentJob,
    this.onOpenSetup,
  });

  final Problem problem;
  final int problemVersion;
  final bool isProblemValid;
  final int? submittedProblemVersion;
  final bool hasCurrentJob;
  final VoidCallback? onOpenSetup;

  @override
  Widget build(BuildContext context) {
    if (!isProblemValid) {
      return FeedbackBanner(
        tone: StatusTone.warning,
        title: 'Problem Setup Incomplete',
        message: 'Validate your courses, lecturers, rooms, student groups, and requirements matrix in Problem Setup before starting optimization.',
        action: onOpenSetup == null
            ? null
            : OutlinedButton(
                onPressed: onOpenSetup,
                child: const Text('Go to Problem Setup'),
              ),
      );
    }

    final showStaleBanner =
        hasCurrentJob &&
        submittedProblemVersion != null &&
        submittedProblemVersion != problemVersion;

    String countLabel(int count, String singular) =>
        count == 1 ? '1 $singular' : '$count ${singular}s';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FeedbackBanner(
          tone: StatusTone.success,
          title: 'Problem Ready (v$problemVersion)',
          message:
              '${countLabel(problem.courses.length, 'course')}, '
              '${countLabel(problem.lecturers.length, 'lecturer')}, '
              '${countLabel(problem.rooms.length, 'room')}, '
              '${countLabel(problem.totalSessions, 'scheduled session')}.',
        ),
        if (showStaleBanner) ...[
          const SizedBox(height: 10),
          FeedbackBanner(
            tone: StatusTone.warning,
            title: 'Problem Modified Since Last Run',
            message:
                'Displayed job used problem v$submittedProblemVersion; current setup is v$problemVersion.',
          ),
        ],
      ],
    );
  }
}

class _WorkspaceStatePill extends StatelessWidget {
  const _WorkspaceStatePill({required this.label, required this.dotColor});

  final String label;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            'State: ',
            style: textTheme.labelMedium?.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
          ),
          Text(
            label,
            style: textTheme.labelMedium?.copyWith(color: AppColors.onSurface),
          ),
        ],
      ),
    );
  }
}

class _ModeSelector extends StatelessWidget {
  const _ModeSelector({
    required this.selectedMode,
    required this.enabled,
    required this.onSelected,
  });

  final OptimizationMode selectedMode;
  final bool enabled;
  final ValueChanged<OptimizationMode> onSelected;

  static const _modes =
      <({OptimizationMode mode, String title, String description})>[
        (
          mode: OptimizationMode.ga,
          title: 'Genetic Algorithm (GA)',
          description: 'GA uses population-based evolutionary optimization with selection, crossover, and mutation.',
        ),
        (
          mode: OptimizationMode.ma,
          title: 'Memetic Algorithm (MA)',
          description: 'MA extends GA with a local-search improvement stage applied to candidate schedules.',
        ),
        (
          mode: OptimizationMode.compare,
          title: 'Compare Both',
          description: 'Run both algorithms sequentially with identical problem inputs, seed, and evaluation budget.',
        ),
      ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 720;
        final cards = [
          for (final item in _modes)
            _ModeCard(
              title: item.title,
              description: item.description,
              selected: selectedMode == item.mode,
              enabled: enabled,
              onTap: () => onSelected(item.mode),
            ),
        ];

        if (isWide) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < cards.length; i++) ...[
                  if (i > 0) const SizedBox(width: 16),
                  Expanded(child: cards[i]),
                ],
              ],
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              cards[i],
            ],
          ],
        );
      },
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.title,
    required this.description,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String title;
  final String description;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final bgColor = selected ? AppColors.primaryContainer : AppColors.surface;
    final borderColor = selected ? AppColors.primary : AppColors.border;

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor, width: selected ? 2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: textTheme.titleMedium?.copyWith(
                        color: selected
                            ? AppColors.onPrimaryContainer
                            : AppColors.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    selected
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 20,
                    color: selected ? AppColors.primary : AppColors.muted,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                description,
                style: textTheme.bodySmall?.copyWith(
                  color: selected
                      ? AppColors.onPrimaryContainer
                      : AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ParameterForm extends StatefulWidget {
  const _ParameterForm({
    required this.config,
    required this.mode,
    required this.configErrors,
    required this.enabled,
    required this.onConfigChanged,
    required this.onParseErrorChanged,
  });

  final OptimizationConfig config;
  final OptimizationMode mode;
  final List<ValidationIssue> configErrors;
  final bool enabled;
  final ValueChanged<OptimizationConfig> onConfigChanged;
  final ValueChanged<bool> onParseErrorChanged;

  @override
  State<_ParameterForm> createState() => _ParameterFormState();
}

class _ParameterFormState extends State<_ParameterForm> {
  late final TextEditingController _populationCtrl;
  late final TextEditingController _maxGenCtrl;
  late final TextEditingController _budgetCtrl;
  late final TextEditingController _crossoverCtrl;
  late final TextEditingController _mutationCtrl;
  late final TextEditingController _tournamentCtrl;
  late final TextEditingController _eliteCtrl;
  late final TextEditingController _seedCtrl;
  late final TextEditingController _eliteFractionCtrl;
  late final TextEditingController _maxAttemptsCtrl;

  final Map<String, String> _parseErrors = <String, String>{};
  OptimizationConfig? _lastEmittedConfig;

  @override
  void initState() {
    super.initState();
    _populationCtrl = TextEditingController();
    _maxGenCtrl = TextEditingController();
    _budgetCtrl = TextEditingController();
    _crossoverCtrl = TextEditingController();
    _mutationCtrl = TextEditingController();
    _tournamentCtrl = TextEditingController();
    _eliteCtrl = TextEditingController();
    _seedCtrl = TextEditingController();
    _eliteFractionCtrl = TextEditingController();
    _maxAttemptsCtrl = TextEditingController();
    _syncControllers(widget.config);
  }

  @override
  void didUpdateWidget(covariant _ParameterForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.config != oldWidget.config &&
        widget.config != _lastEmittedConfig) {
      _syncControllers(widget.config);
      if (_parseErrors.isNotEmpty) {
        setState(_parseErrors.clear);
        widget.onParseErrorChanged(false);
      }
    }
    _lastEmittedConfig = null;
  }

  void _syncControllers(OptimizationConfig config) {
    _populationCtrl.text = '${config.populationSize}';
    _maxGenCtrl.text = '${config.maxGenerations}';
    _budgetCtrl.text = '${config.evaluationBudget}';
    _crossoverCtrl.text = '${config.crossoverRate}';
    _mutationCtrl.text = '${config.mutationRate}';
    _tournamentCtrl.text = '${config.tournamentSize}';
    _eliteCtrl.text = '${config.eliteCount}';
    _seedCtrl.text = '${config.seed}';
    _eliteFractionCtrl.text = '${config.localSearch.eliteFraction}';
    _maxAttemptsCtrl.text = '${config.localSearch.maxAttempts}';
  }

  @override
  void dispose() {
    _populationCtrl.dispose();
    _maxGenCtrl.dispose();
    _budgetCtrl.dispose();
    _crossoverCtrl.dispose();
    _mutationCtrl.dispose();
    _tournamentCtrl.dispose();
    _eliteCtrl.dispose();
    _seedCtrl.dispose();
    _eliteFractionCtrl.dispose();
    _maxAttemptsCtrl.dispose();
    super.dispose();
  }

  void _updateIntField(
    String path,
    String raw,
    OptimizationConfig Function(int value) builder,
  ) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null) {
      setState(() => _parseErrors[path] = 'Enter a valid integer.');
      widget.onParseErrorChanged(true);
      return;
    }

    if (_parseErrors.remove(path) != null) {
      setState(() {});
      widget.onParseErrorChanged(_parseErrors.isNotEmpty);
    }

    final next = builder(parsed);
    _lastEmittedConfig = next;
    widget.onConfigChanged(next);
  }

  void _updateDoubleField(
    String path,
    String raw,
    OptimizationConfig Function(double value) builder,
  ) {
    final parsed = double.tryParse(raw.trim());
    if (parsed == null || parsed.isNaN || parsed.isInfinite) {
      setState(() => _parseErrors[path] = 'Enter a valid decimal number.');
      widget.onParseErrorChanged(true);
      return;
    }

    if (_parseErrors.remove(path) != null) {
      setState(() {});
      widget.onParseErrorChanged(_parseErrors.isNotEmpty);
    }

    final next = builder(parsed);
    _lastEmittedConfig = next;
    widget.onConfigChanged(next);
  }

  String? _errorForPath(String path) {
    final parseErr = _parseErrors[path];
    if (parseErr != null) return parseErr;
    for (final issue in widget.configErrors) {
      if (issue.path == path) return issue.message;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final showLocalSearch =
        widget.mode == OptimizationMode.ma ||
        widget.mode == OptimizationMode.compare;

    final fields = <Widget>[
      _ParamField(
        fieldKey: const ValueKey<String>('config_population_size'),
        controller: _populationCtrl,
        label: 'Population Size',
        helperText: 'Range: 4–500',
        errorText: _errorForPath('config.population_size'),
        enabled: widget.enabled,
        onChanged: (val) => _updateIntField(
          'config.population_size',
          val,
          (v) => widget.config.copyWith(populationSize: v),
        ),
      ),
      _ParamField(
        fieldKey: const ValueKey<String>('config_max_generations'),
        controller: _maxGenCtrl,
        label: 'Max Generations',
        helperText: 'Generation limit: 1–5000',
        errorText: _errorForPath('config.max_generations'),
        enabled: widget.enabled,
        onChanged: (val) => _updateIntField(
          'config.max_generations',
          val,
          (v) => widget.config.copyWith(maxGenerations: v),
        ),
      ),
      _ParamField(
        fieldKey: const ValueKey<String>('config_evaluation_budget'),
        controller: _budgetCtrl,
        label: 'Evaluation Budget',
        helperText: 'Evaluation limit: 4–1,000,000',
        errorText: _errorForPath('config.evaluation_budget'),
        enabled: widget.enabled,
        onChanged: (val) => _updateIntField(
          'config.evaluation_budget',
          val,
          (v) => widget.config.copyWith(evaluationBudget: v),
        ),
      ),
      _ParamField(
        fieldKey: const ValueKey<String>('config_crossover_rate'),
        controller: _crossoverCtrl,
        label: 'Crossover Rate',
        helperText: 'Range: 0.0–1.0',
        errorText: _errorForPath('config.crossover_rate'),
        enabled: widget.enabled,
        decimal: true,
        onChanged: (val) => _updateDoubleField(
          'config.crossover_rate',
          val,
          (v) => widget.config.copyWith(crossoverRate: v),
        ),
      ),
      _ParamField(
        fieldKey: const ValueKey<String>('config_mutation_rate'),
        controller: _mutationCtrl,
        label: 'Mutation Rate',
        helperText: 'Range: 0.0–1.0',
        errorText: _errorForPath('config.mutation_rate'),
        enabled: widget.enabled,
        decimal: true,
        onChanged: (val) => _updateDoubleField(
          'config.mutation_rate',
          val,
          (v) => widget.config.copyWith(mutationRate: v),
        ),
      ),
      _ParamField(
        fieldKey: const ValueKey<String>('config_tournament_size'),
        controller: _tournamentCtrl,
        label: 'Tournament Size',
        helperText: 'Range: 2–500 (<= population size)',
        errorText: _errorForPath('config.tournament_size'),
        enabled: widget.enabled,
        onChanged: (val) => _updateIntField(
          'config.tournament_size',
          val,
          (v) => widget.config.copyWith(tournamentSize: v),
        ),
      ),
      _ParamField(
        fieldKey: const ValueKey<String>('config_elite_count'),
        controller: _eliteCtrl,
        label: 'Elite Count',
        helperText: 'Range: 1–499 (< population size)',
        errorText: _errorForPath('config.elite_count'),
        enabled: widget.enabled,
        onChanged: (val) => _updateIntField(
          'config.elite_count',
          val,
          (v) => widget.config.copyWith(eliteCount: v),
        ),
      ),
      _ParamField(
        fieldKey: const ValueKey<String>('config_seed'),
        controller: _seedCtrl,
        label: 'Random Seed',
        helperText: 'Range: 0–2147483647',
        errorText: _errorForPath('config.seed'),
        enabled: widget.enabled,
        onChanged: (val) => _updateIntField(
          'config.seed',
          val,
          (v) => widget.config.copyWith(seed: v),
        ),
      ),
    ];

    final accentInputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: BorderSide(color: AppColors.accent.withValues(alpha: 0.4)),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ResponsiveFieldGrid(children: fields),
        if (showLocalSearch) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.accentContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: AppColors.accent.withValues(alpha: 0.25),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Memetic Local Search Settings',
                  style: textTheme.labelMedium?.copyWith(
                    color: AppColors.onAccentContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Applied only during Memetic Algorithm (MA) refinement.',
                  style: textTheme.labelSmall?.copyWith(
                    color: AppColors.onAccentContainer.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(height: 10),
                _ResponsiveFieldGrid(
                  maxColumns: 2,
                  children: [
                    _ParamField(
                      fieldKey: const ValueKey<String>(
                        'config_local_search_elite_fraction',
                      ),
                      controller: _eliteFractionCtrl,
                      label: 'Local Search Elite Fraction',
                      helperText: 'Range: 0.0–1.0',
                      errorText: _errorForPath(
                        'config.local_search.elite_fraction',
                      ),
                      enabled: widget.enabled,
                      decimal: true,
                      labelColor: AppColors.onAccentContainer,
                      helperColor: AppColors.onAccentContainer.withValues(
                        alpha: 0.8,
                      ),
                      enabledBorder: accentInputBorder,
                      onChanged: (val) => _updateDoubleField(
                        'config.local_search.elite_fraction',
                        val,
                        (v) => widget.config.copyWith(
                          localSearch: widget.config.localSearch.copyWith(
                            eliteFraction: v,
                          ),
                        ),
                      ),
                    ),
                    _ParamField(
                      fieldKey: const ValueKey<String>(
                        'config_local_search_max_attempts',
                      ),
                      controller: _maxAttemptsCtrl,
                      label: 'Local Search Max Attempts',
                      helperText: 'Range: 1–100',
                      errorText: _errorForPath(
                        'config.local_search.max_attempts',
                      ),
                      enabled: widget.enabled,
                      labelColor: AppColors.onAccentContainer,
                      helperColor: AppColors.onAccentContainer.withValues(
                        alpha: 0.8,
                      ),
                      enabledBorder: accentInputBorder,
                      onChanged: (val) => _updateIntField(
                        'config.local_search.max_attempts',
                        val,
                        (v) => widget.config.copyWith(
                          localSearch: widget.config.localSearch.copyWith(
                            maxAttempts: v,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ResponsiveFieldGrid extends StatelessWidget {
  const _ResponsiveFieldGrid({required this.children, this.maxColumns = 3});

  final List<Widget> children;
  final int maxColumns;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 680
            ? maxColumns
            : (constraints.maxWidth >= 420 ? math.min(2, maxColumns) : 1);
        final itemWidth = (constraints.maxWidth - (columns - 1) * 16) / columns;

        return Wrap(
          spacing: 16,
          runSpacing: 14,
          children: [
            for (final child in children)
              SizedBox(width: itemWidth, child: child),
          ],
        );
      },
    );
  }
}

class _ParamField extends StatelessWidget {
  const _ParamField({
    required this.fieldKey,
    required this.controller,
    required this.label,
    required this.helperText,
    required this.errorText,
    required this.enabled,
    required this.onChanged,
    this.decimal = false,
    this.labelColor,
    this.helperColor,
    this.enabledBorder,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final String label;
  final String helperText;
  final String? errorText;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final bool decimal;
  final Color? labelColor;
  final Color? helperColor;
  final InputBorder? enabledBorder;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: textTheme.labelMedium?.copyWith(
            color: labelColor ?? AppColors.onSurface,
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          key: fieldKey,
          controller: controller,
          enabled: enabled,
          keyboardType: TextInputType.numberWithOptions(decimal: decimal),
          style: AppTheme.monoMedium,
          decoration: InputDecoration(
            filled: true,
            fillColor: enabled ? AppColors.surface : AppColors.surfaceVariant,
            enabledBorder: enabledBorder,
            errorText: errorText,
            errorMaxLines: 2,
          ),
          onChanged: onChanged,
        ),
        if (errorText == null) ...[
          const SizedBox(height: 4),
          Text(
            helperText,
            style: textTheme.labelSmall?.copyWith(
              color: helperColor ?? AppColors.muted,
            ),
          ),
        ],
      ],
    );
  }
}
