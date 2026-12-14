import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/chart_axis_utils.dart';
import '../../../core/widgets/feedback_state.dart';
import '../../../core/widgets/section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../optimization/models/optimization_models.dart';
import 'results_helpers.dart';

enum ConvergenceXAxis { evaluations, generations }

class ComparisonTab extends StatefulWidget {
  const ComparisonTab({super.key, required this.job});

  final Job job;

  @override
  State<ComparisonTab> createState() => _ComparisonTabState();
}

class _ComparisonTabState extends State<ComparisonTab> {
  ConvergenceXAxis _xAxis = ConvergenceXAxis.evaluations;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final ga = widget.job.results.ga;
    final ma = widget.job.results.ma;
    final hasBoth = ga != null && ma != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Equal-budget comparison under identical problem inputs',
              style: textTheme.bodySmall,
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Genetic Algorithm (GA)',
                        style: textTheme.labelMedium?.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accentContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Memetic Algorithm (MA)',
                        style: textTheme.labelMedium?.copyWith(
                          color: AppColors.onAccentContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (!hasBoth) ...[
          FeedbackBanner(
            tone: StatusTone.neutral,
            title: 'Partial Comparison Data',
            message: ga == null && ma == null
                ? 'Neither GA nor MA results are available for this job.'
                : '${ga == null ? 'GA' : 'MA'} results are not available for this job. Available metrics are shown alongside an unavailable column.',
          ),
          const SizedBox(height: 16),
        ],
        SectionCard(
          title: 'Algorithm Comparison',
          subtitle: 'Soft Penalty = (5 × Elective Overlaps) + (1 × Idle Gaps)',
          child: _MetricsComparisonTable(ga: ga, ma: ma),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Convergence Comparison', style: textTheme.titleSmall),
                Text(
                  'Best-so-far hard violations and soft penalty trajectories for GA and MA',
                  style: textTheme.bodySmall,
                ),
              ],
            ),
            _AxisToggle(
              selected: _xAxis,
              onChanged: (axis) => setState(() => _xAxis = axis),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ConvergenceChart(ga: ga, ma: ma, xAxis: _xAxis),
        if (hasBoth) ...[
          const SizedBox(height: 16),
          Text('Execution Time & Solution Quality', style: textTheme.titleSmall),
          const SizedBox(height: 2),
          Text(
            'Evaluated lexicographically by (Hard Violations, Soft Penalty): lower hard violations always take precedence; soft penalty breaks ties only when hard violations are equal.',
            style: textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          _ComparisonBarCharts(ga: ga, ma: ma),
        ],
      ],
    );
  }
}

class _AxisToggle extends StatelessWidget {
  const _AxisToggle({required this.selected, required this.onChanged});

  final ConvergenceXAxis selected;
  final ValueChanged<ConvergenceXAxis> onChanged;

  @override
  Widget build(BuildContext context) {
    return StitchSegmentedToggle<ConvergenceXAxis>(
      options: const [
        (value: ConvergenceXAxis.generations, label: 'By Generations'),
        (value: ConvergenceXAxis.evaluations, label: 'By Fitness Evaluations'),
      ],
      selected: selected,
      onSelected: onChanged,
    );
  }
}

int _compareFitness(Fitness a, Fitness b) {
  final hardCmp = a.hardViolations.compareTo(b.hardViolations);
  if (hardCmp != 0) return hardCmp;
  return a.softPenalty.compareTo(b.softPenalty);
}

class _MetricsComparisonTable extends StatelessWidget {
  const _MetricsComparisonTable({required this.ga, required this.ma});

  final AlgorithmResult? ga;
  final AlgorithmResult? ma;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final headerStyle = textTheme.labelMedium;
    final fitnessCmp = (ga != null && ma != null)
        ? _compareFitness(ga!.fitness, ma!.fitness)
        : 0;
    final gaBetterHard =
        ga != null &&
        ma != null &&
        ga!.fitness.hardViolations < ma!.fitness.hardViolations;
    final maBetterHard =
        ga != null &&
        ma != null &&
        ma!.fitness.hardViolations < ga!.fitness.hardViolations;
    final sameHard =
        ga != null &&
        ma != null &&
        ga!.fitness.hardViolations == ma!.fitness.hardViolations;
    final gaBetterSoft =
        sameHard && ga!.fitness.softPenalty < ma!.fitness.softPenalty;
    final maBetterSoft =
        sameHard && ma!.fitness.softPenalty < ga!.fitness.softPenalty;
    final gaFaster =
        ga != null &&
        ma != null &&
        ga!.metrics.elapsedMs < ma!.metrics.elapsedMs;
    final maFaster =
        ga != null &&
        ma != null &&
        ma!.metrics.elapsedMs < ga!.metrics.elapsedMs;

    final rows =
        <
          ({
            String metric,
            String gaValue,
            String maValue,
            bool mono,
            StatusTone? gaTone,
            StatusTone? maTone,
            Color? gaColor,
            Color? maColor,
          })
        >[
          (
            metric: 'Feasibility',
            gaValue: _feasibilityText(ga),
            maValue: _feasibilityText(ma),
            mono: false,
            gaTone: _feasibilityTone(ga),
            maTone: _feasibilityTone(ma),
            gaColor: null,
            maColor: null,
          ),
          (
            metric: 'Hard violations',
            gaValue: ga == null
                ? 'Not available'
                : '${ga!.fitness.hardViolations}',
            maValue: ma == null
                ? 'Not available'
                : '${ma!.fitness.hardViolations}',
            mono: true,
            gaTone: null,
            maTone: null,
            gaColor: gaBetterHard ? AppColors.primary : null,
            maColor: maBetterHard ? AppColors.accent : null,
          ),
          (
            metric: 'Soft penalty',
            gaValue: ga == null
                ? 'Not available'
                : '${ga!.fitness.softPenalty}',
            maValue: ma == null
                ? 'Not available'
                : '${ma!.fitness.softPenalty}',
            mono: true,
            gaTone: null,
            maTone: null,
            gaColor: gaBetterSoft ? AppColors.primary : null,
            maColor: maBetterSoft ? AppColors.accent : null,
          ),
          (
            metric: 'Fitness (H, S)',
            gaValue: ga == null
                ? 'Not available'
                : '(${ga!.fitness.hardViolations}, ${ga!.fitness.softPenalty})',
            maValue: ma == null
                ? 'Not available'
                : '(${ma!.fitness.hardViolations}, ${ma!.fitness.softPenalty})',
            mono: true,
            gaTone: null,
            maTone: null,
            gaColor: fitnessCmp < 0 ? AppColors.primary : null,
            maColor: fitnessCmp > 0 ? AppColors.accent : null,
          ),
          (
            metric: 'Execution time',
            gaValue: ga == null
                ? 'Not available'
                : '${ga!.metrics.elapsedMs} ms',
            maValue: ma == null
                ? 'Not available'
                : '${ma!.metrics.elapsedMs} ms',
            mono: true,
            gaTone: null,
            maTone: null,
            gaColor: gaFaster ? AppColors.primary : null,
            maColor: maFaster ? AppColors.accent : null,
          ),
          (
            metric: 'Generations',
            gaValue: ga == null
                ? 'Not available'
                : '${ga!.metrics.generations}',
            maValue: ma == null
                ? 'Not available'
                : '${ma!.metrics.generations}',
            mono: true,
            gaTone: null,
            maTone: null,
            gaColor: null,
            maColor: null,
          ),
          (
            metric: 'Fitness evaluations',
            gaValue: ga == null
                ? 'Not available'
                : '${ga!.metrics.fitnessEvaluations}',
            maValue: ma == null
                ? 'Not available'
                : '${ma!.metrics.fitnessEvaluations}',
            mono: true,
            gaTone: null,
            maTone: null,
            gaColor: null,
            maColor: null,
          ),
          (
            metric: 'Seed',
            gaValue: ga == null ? 'Not available' : '${ga!.metrics.seed}',
            maValue: ma == null ? 'Not available' : '${ma!.metrics.seed}',
            mono: true,
            gaTone: null,
            maTone: null,
            gaColor: null,
            maColor: null,
          ),
          (
            metric: 'Stop reason',
            gaValue: ga == null
                ? 'Not available'
                : stopReasonLabel(ga!.metrics.stopReason),
            maValue: ma == null
                ? 'Not available'
                : stopReasonLabel(ma!.metrics.stopReason),
            mono: false,
            gaTone: null,
            maTone: null,
            gaColor: null,
            maColor: null,
          ),
        ];

    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(6),
          ),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: constraints.hasBoundedWidth
                    ? constraints.maxWidth
                    : 640,
              ),
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(
                  AppColors.surfaceVariant,
                ),
                headingRowHeight: 38,
                dataRowMinHeight: 42,
                dataRowMaxHeight: 46,
                columnSpacing: 28,
                horizontalMargin: 14,
                border: const TableBorder(
                  horizontalInside: BorderSide(color: AppColors.border),
                ),
                columns: [
                  DataColumn(label: Text('Metric', style: headerStyle)),
                  DataColumn(
                    numeric: true,
                    label: Text(
                      'GA',
                      style: headerStyle?.copyWith(color: AppColors.primary),
                    ),
                  ),
                  DataColumn(
                    numeric: true,
                    label: Text(
                      'MA',
                      style: headerStyle?.copyWith(color: AppColors.accent),
                    ),
                  ),
                ],
                rows: [
                  for (final row in rows)
                    DataRow(
                      cells: [
                        DataCell(
                          Text(
                            row.metric,
                            style: textTheme.bodySmall?.copyWith(
                              color: AppColors.onSurface,
                            ),
                          ),
                        ),
                        DataCell(
                          _buildCellValue(
                            context,
                            value: row.gaValue,
                            mono: row.mono,
                            tone: row.gaTone,
                            highlightColor: row.gaColor,
                          ),
                        ),
                        DataCell(
                          _buildCellValue(
                            context,
                            value: row.maValue,
                            mono: row.mono,
                            tone: row.maTone,
                            highlightColor: row.maColor,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static String _feasibilityText(AlgorithmResult? result) {
    if (result == null) return 'Not available';
    return result.feasible && result.fitness.hardViolations == 0
        ? 'Feasible'
        : 'Infeasible';
  }

  static StatusTone? _feasibilityTone(AlgorithmResult? result) {
    if (result == null) return StatusTone.neutral;
    return result.feasible && result.fitness.hardViolations == 0
        ? StatusTone.success
        : StatusTone.error;
  }

  Widget _buildCellValue(
    BuildContext context, {
    required String value,
    required bool mono,
    StatusTone? tone,
    Color? highlightColor,
  }) {
    if (value == 'Not available') {
      return Text(
        value,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: AppColors.muted),
      );
    }
    if (tone != null) {
      return StatusBadge(label: value, tone: tone, showDot: false, mono: false);
    }
    return Text(
      value,
      style: mono
          ? AppTheme.monoMedium.copyWith(
              color: highlightColor ?? AppColors.onSurface,
              fontWeight: highlightColor != null
                  ? FontWeight.w600
                  : FontWeight.w500,
            )
          : Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: highlightColor ?? AppColors.onSurface),
    );
  }
}

class ConvergenceChart extends StatelessWidget {
  const ConvergenceChart({
    super.key,
    required this.ga,
    required this.ma,
    required this.xAxis,
  });

  final AlgorithmResult? ga;
  final AlgorithmResult? ma;
  final ConvergenceXAxis xAxis;

  List<FlSpot> _spotsFor(
    List<HistoryPoint>? history, {
    required bool hardMetric,
  }) {
    if (history == null || history.isEmpty) return const <FlSpot>[];
    return <FlSpot>[
      for (final point in history)
        FlSpot(
          (xAxis == ConvergenceXAxis.evaluations
                  ? point.fitnessEvaluations
                  : point.generation)
              .toDouble(),
          (hardMetric
                  ? point.fitness.hardViolations
                  : point.fitness.softPenalty)
              .toDouble(),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final gaHistory = ga?.history ?? const <HistoryPoint>[];
    final maHistory = ma?.history ?? const <HistoryPoint>[];

    if (gaHistory.isEmpty && maHistory.isEmpty) {
      return const EmptyStatePanel(
        icon: Icons.show_chart,
        title: 'No Convergence History',
        description: 'No history points were recorded for the available algorithm results.',
      );
    }

    final axisSubtitle = xAxis == ConvergenceXAxis.evaluations
        ? 'Equal-budget evaluation history'
        : 'Recorded generation history';

    final hardChart = _SingleConvergencePanel(
      title: xAxis == ConvergenceXAxis.evaluations
          ? 'Hard Violations vs Fitness Evaluations'
          : 'Hard Violations over Generations',
      xAxisLabel: axisSubtitle,
      gaSpots: _spotsFor(ga?.history, hardMetric: true),
      maSpots: _spotsFor(ma?.history, hardMetric: true),
    );

    final softChart = _SingleConvergencePanel(
      title: xAxis == ConvergenceXAxis.evaluations
          ? 'Soft Penalty vs Fitness Evaluations'
          : 'Soft Penalty over Generations',
      xAxisLabel: axisSubtitle,
      gaSpots: _spotsFor(ga?.history, hardMetric: false),
      maSpots: _spotsFor(ma?.history, hardMetric: false),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 860) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: hardChart),
              const SizedBox(width: 24),
              Expanded(child: softChart),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [hardChart, const SizedBox(height: 16), softChart],
        );
      },
    );
  }
}

class _SingleConvergencePanel extends StatelessWidget {
  const _SingleConvergencePanel({
    required this.title,
    required this.xAxisLabel,
    required this.gaSpots,
    required this.maSpots,
  });

  final String title;
  final String xAxisLabel;
  final List<FlSpot> gaSpots;
  final List<FlSpot> maSpots;

  @override
  Widget build(BuildContext context) {
    final visibleGaSpots = decimateSpots(gaSpots);
    final visibleMaSpots = decimateSpots(maSpots);
    final allSpots = <FlSpot>[...visibleGaSpots, ...visibleMaSpots];

    var rawMinX = allSpots.first.x;
    var rawMaxX = allSpots.first.x;
    var maxVal = 0.0;
    for (final spot in allSpots) {
      if (spot.x < rawMinX) rawMinX = spot.x;
      if (spot.x > rawMaxX) rawMaxX = spot.x;
      if (spot.y > maxVal) maxVal = spot.y;
    }

    final xScale = computeXAxisBounds(rawMinX, rawMaxX);
    final yScale = computeIntegerYAxis(maxVal);

    return SectionCard(
      title: title,
      subtitle: xAxisLabel,
      trailing: _ChartLegend(
        showGa: visibleGaSpots.isNotEmpty,
        showMa: visibleMaSpots.isNotEmpty,
      ),
      headerSpacing: 12,
      child: Container(
        height: 196,
        padding: const EdgeInsets.fromLTRB(8, 12, 18, 8),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AppColors.border),
        ),
        child: LineChart(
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
                        style: AppTheme.monoSmall.copyWith(
                          fontSize: 10,
                          color: AppColors.muted,
                        ),
                      ),
                    );
                  },
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 24,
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
                        formatCompactTick(value),
                        style: AppTheme.monoSmall.copyWith(
                          fontSize: 10,
                          color: AppColors.muted,
                        ),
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
                    final isGaSeries =
                        visibleGaSpots.isNotEmpty && spot.barIndex == 0;
                    final label = isGaSeries ? 'GA' : 'MA';
                    return LineTooltipItem(
                      '$label: ${spot.y.round()}',
                      AppTheme.monoSmall.copyWith(
                        color: isGaSeries
                            ? AppColors.primary
                            : AppColors.accent,
                      ),
                    );
                  }).toList();
                },
              ),
            ),
            lineBarsData: [
              if (visibleGaSpots.isNotEmpty)
                LineChartBarData(
                  spots: visibleGaSpots,
                  color: AppColors.primary,
                  barWidth: 2,
                  isCurved: false,
                  dotData: FlDotData(show: visibleGaSpots.length <= 24),
                ),
              if (visibleMaSpots.isNotEmpty)
                LineChartBarData(
                  spots: visibleMaSpots,
                  color: AppColors.accent,
                  barWidth: 2,
                  isCurved: false,
                  dotData: FlDotData(show: visibleMaSpots.length <= 24),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ComparisonBarCharts extends StatelessWidget {
  const _ComparisonBarCharts({required this.ga, required this.ma});

  final AlgorithmResult ga;
  final AlgorithmResult ma;

  @override
  Widget build(BuildContext context) {
    final hardChart = _SingleBarPanel(
      title: 'Final Hard Violations (Primary Objective)',
      gaValue: ga.fitness.hardViolations.toDouble(),
      maValue: ma.fitness.hardViolations.toDouble(),
      unitSuffix: 'violations',
    );
    final softChart = _SingleBarPanel(
      title: 'Final Soft Penalty (Tie-Breaker Objective)',
      gaValue: ga.fitness.softPenalty.toDouble(),
      maValue: ma.fitness.softPenalty.toDouble(),
      unitSuffix: 'penalty',
    );
    final elapsedChart = _SingleBarPanel(
      title: 'Execution Time Comparison (ms)',
      gaValue: ga.metrics.elapsedMs.toDouble(),
      maValue: ma.metrics.elapsedMs.toDouble(),
      unitSuffix: 'ms',
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 960) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: hardChart),
              const SizedBox(width: 16),
              Expanded(child: softChart),
              const SizedBox(width: 16),
              Expanded(child: elapsedChart),
            ],
          );
        }
        if (constraints.maxWidth >= 640) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: hardChart),
                  const SizedBox(width: 16),
                  Expanded(child: softChart),
                ],
              ),
              const SizedBox(height: 16),
              elapsedChart,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            hardChart,
            const SizedBox(height: 16),
            softChart,
            const SizedBox(height: 16),
            elapsedChart,
          ],
        );
      },
    );
  }
}

class _SingleBarPanel extends StatelessWidget {
  const _SingleBarPanel({
    required this.title,
    required this.gaValue,
    required this.maValue,
    required this.unitSuffix,
  });

  final String title;
  final double gaValue;
  final double maValue;
  final String unitSuffix;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final maxVal = math.max(gaValue, maValue);
    final safeMaxY = math.max(1.0, maxVal * 1.15);
    final gaLabel =
        '${gaValue.round()}${unitSuffix.isEmpty ? '' : ' $unitSuffix'}';
    final maLabel =
        '${maValue.round()}${unitSuffix.isEmpty ? '' : ' $unitSuffix'}';

    return SectionCard(
      title: title,
      headerSpacing: 12,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Genetic Algorithm (GA)',
                  style: textTheme.labelMedium,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text('GA: $gaLabel', style: AppTheme.monoSmall),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Memetic Algorithm (MA)',
                  style: textTheme.labelMedium,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text('MA: $maLabel', style: AppTheme.monoSmall),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 76,
            child: BarChart(
              BarChartData(
                rotationQuarterTurns: 1,
                minY: 0,
                maxY: safeMaxY,
                alignment: BarChartAlignment.spaceBetween,
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                titlesData: const FlTitlesData(show: false),
                barTouchData: BarTouchData(
                  enabled: true,
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => AppColors.surface,
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      final algo = group.x == 0 ? 'GA' : 'MA';
                      final val = group.x == 0 ? gaLabel : maLabel;
                      return BarTooltipItem('$algo: $val', AppTheme.monoSmall);
                    },
                  ),
                ),
                barGroups: [
                  BarChartGroupData(
                    x: 0,
                    barRods: [
                      BarChartRodData(
                        toY: gaValue,
                        color: AppColors.primary,
                        width: 24,
                        borderRadius: BorderRadius.circular(6),
                        backDrawRodData: BackgroundBarChartRodData(
                          show: true,
                          toY: safeMaxY,
                          color: AppColors.surfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  BarChartGroupData(
                    x: 1,
                    barRods: [
                      BarChartRodData(
                        toY: maValue,
                        color: AppColors.accent,
                        width: 24,
                        borderRadius: BorderRadius.circular(6),
                        backDrawRodData: BackgroundBarChartRodData(
                          show: true,
                          toY: safeMaxY,
                          color: AppColors.surfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartLegend extends StatelessWidget {
  const _ChartLegend({this.showGa = true, this.showMa = true});

  final bool showGa;
  final bool showMa;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showGa)
          _LegendLineItem(
            color: AppColors.primary,
            label: 'GA',
            style: textTheme.labelSmall,
          ),
        if (showGa && showMa) const SizedBox(width: 12),
        if (showMa)
          _LegendLineItem(
            color: AppColors.accent,
            label: 'MA',
            style: textTheme.labelSmall,
          ),
      ],
    );
  }
}

class _LegendLineItem extends StatelessWidget {
  const _LegendLineItem({
    required this.color,
    required this.label,
    required this.style,
  });

  final Color color;
  final String label;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 12, height: 2, color: color),
        const SizedBox(width: 4),
        Text(label, style: style?.copyWith(color: color)),
      ],
    );
  }
}
