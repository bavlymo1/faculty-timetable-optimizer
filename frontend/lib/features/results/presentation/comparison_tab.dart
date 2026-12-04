import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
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
    final ga = widget.job.results.ga;
    final ma = widget.job.results.ma;
    final hasBoth = ga != null && ma != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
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
          subtitle: 'Side-by-side metrics with hard violations and soft penalties reported separately',
          child: _MetricsComparisonTable(ga: ga, ma: ma),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'Convergence Comparison',
          subtitle: 'Best-so-far hard violations and soft penalty trajectories for GA and MA',
          trailing: _AxisToggle(
            selected: _xAxis,
            onChanged: (axis) => setState(() => _xAxis = axis),
          ),
          child: ConvergenceChart(ga: ga, ma: ma, xAxis: _xAxis),
        ),
        if (hasBoth) ...[
          const SizedBox(height: 16),
          SectionCard(
            title: 'Execution Time & Soft Penalty',
            subtitle: 'Direct bar comparison across both completed algorithms',
            trailing: const _ChartLegend(),
            child: _ComparisonBarCharts(ga: ga, ma: ma),
          ),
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
    return SegmentedButton<ConvergenceXAxis>(
      showSelectedIcon: false,
      segments: const <ButtonSegment<ConvergenceXAxis>>[
        ButtonSegment<ConvergenceXAxis>(
          value: ConvergenceXAxis.evaluations,
          label: Text('By Fitness Evaluations'),
        ),
        ButtonSegment<ConvergenceXAxis>(
          value: ConvergenceXAxis.generations,
          label: Text('By Generations'),
        ),
      ],
      selected: <ConvergenceXAxis>{selected},
      onSelectionChanged: (selection) {
        if (selection.isNotEmpty) {
          onChanged(selection.first);
        }
      },
    );
  }
}

class _MetricsComparisonTable extends StatelessWidget {
  const _MetricsComparisonTable({required this.ga, required this.ma});

  final AlgorithmResult? ga;
  final AlgorithmResult? ma;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final headerStyle = textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );

    final rows =
        <
          ({
            String metric,
            String gaValue,
            String maValue,
            bool mono,
            StatusTone? gaTone,
            StatusTone? maTone,
          })
        >[
          (
            metric: 'Feasibility',
            gaValue: _feasibilityText(ga),
            maValue: _feasibilityText(ma),
            mono: false,
            gaTone: _feasibilityTone(ga),
            maTone: _feasibilityTone(ma),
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
          ),
          (
            metric: 'Seed',
            gaValue: ga == null ? 'Not available' : '${ga!.metrics.seed}',
            maValue: ma == null ? 'Not available' : '${ma!.metrics.seed}',
            mono: true,
            gaTone: null,
            maTone: null,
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
          ),
        ];

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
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
              columnSpacing: 28,
              horizontalMargin: 16,
              border: TableBorder.all(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(6),
              ),
              columns: [
                DataColumn(label: Text('Metric', style: headerStyle)),
                DataColumn(
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text('GA', style: headerStyle),
                    ],
                  ),
                ),
                DataColumn(
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: AppColors.accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text('MA', style: headerStyle),
                    ],
                  ),
                ),
              ],
              rows: [
                for (final row in rows)
                  DataRow(
                    cells: [
                      DataCell(Text(row.metric, style: textTheme.titleSmall)),
                      DataCell(
                        _buildCellValue(
                          context,
                          value: row.gaValue,
                          mono: row.mono,
                          tone: row.gaTone,
                        ),
                      ),
                      DataCell(
                        _buildCellValue(
                          context,
                          value: row.maValue,
                          mono: row.mono,
                          tone: row.maTone,
                        ),
                      ),
                    ],
                  ),
              ],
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
  }) {
    if (value == 'Not available') {
      return Text(
        value,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: AppColors.muted),
      );
    }
    if (tone != null) {
      return StatusBadge(label: value, tone: tone, mono: false);
    }
    return Text(
      value,
      style: mono
          ? AppTheme.monoMedium
          : Theme.of(context).textTheme.bodyMedium,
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

    final hardChart = _SingleConvergencePanel(
      title: 'Hard Violations Convergence',
      xAxisLabel: xAxis == ConvergenceXAxis.evaluations
          ? 'Fitness Evaluations'
          : 'Generations',
      gaSpots: _spotsFor(ga?.history, hardMetric: true),
      maSpots: _spotsFor(ma?.history, hardMetric: true),
    );

    final softChart = _SingleConvergencePanel(
      title: 'Soft Penalty Convergence',
      xAxisLabel: xAxis == ConvergenceXAxis.evaluations
          ? 'Fitness Evaluations'
          : 'Generations',
      gaSpots: _spotsFor(ga?.history, hardMetric: false),
      maSpots: _spotsFor(ma?.history, hardMetric: false),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const _ChartLegend(),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 860) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: hardChart),
                  const SizedBox(width: 16),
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
        ),
      ],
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
    final textTheme = Theme.of(context).textTheme;
    final allSpots = <FlSpot>[...gaSpots, ...maSpots];

    var minX = allSpots.first.x;
    var maxX = allSpots.first.x;
    var maxVal = 0.0;
    for (final spot in allSpots) {
      if (spot.x < minX) minX = spot.x;
      if (spot.x > maxX) maxX = spot.x;
      if (spot.y > maxVal) maxVal = spot.y;
    }

    final safeMaxX = minX == maxX ? minX + 1 : maxX;
    final safeMaxY = math.max(1.0, maxVal * 1.15);
    final xSpan = safeMaxX - minX;
    final xInterval = xSpan <= 0 ? 1.0 : math.max(1.0, xSpan / 4);
    final yInterval = math.max(0.5, safeMaxY / 4);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: textTheme.titleSmall),
          const SizedBox(height: 2),
          Text(xAxisLabel, style: textTheme.labelSmall),
          const SizedBox(height: 12),
          SizedBox(
            height: 220,
            child: LineChart(
              LineChartData(
                minX: minX,
                maxX: safeMaxX,
                minY: 0,
                maxY: safeMaxY,
                clipData: const FlClipData.all(),
                gridData: FlGridData(
                  show: true,
                  horizontalInterval: yInterval,
                  verticalInterval: xInterval,
                  getDrawingHorizontalLine: (_) =>
                      const FlLine(color: AppColors.border, strokeWidth: 1),
                  getDrawingVerticalLine: (_) =>
                      const FlLine(color: AppColors.border, strokeWidth: 1),
                ),
                borderData: FlBorderData(
                  show: true,
                  border: Border.all(color: AppColors.border),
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
                      reservedSize: 40,
                      interval: yInterval,
                      getTitlesWidget: (value, meta) => SideTitleWidget(
                        meta: meta,
                        child: Text(
                          value.toStringAsFixed(
                            value == value.roundToDouble() ? 0 : 1,
                          ),
                          style: AppTheme.monoSmall.copyWith(fontSize: 10),
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 26,
                      interval: xInterval,
                      getTitlesWidget: (value, meta) => SideTitleWidget(
                        meta: meta,
                        child: Text(
                          value.round().toString(),
                          style: AppTheme.monoSmall.copyWith(fontSize: 10),
                        ),
                      ),
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  enabled: true,
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => AppColors.surface,
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        final label = spot.barIndex == 0 && gaSpots.isNotEmpty
                            ? 'GA'
                            : 'MA';
                        return LineTooltipItem(
                          '$label: ${spot.y.toStringAsFixed(0)}',
                          AppTheme.monoSmall,
                        );
                      }).toList();
                    },
                  ),
                ),
                lineBarsData: [
                  if (gaSpots.isNotEmpty)
                    LineChartBarData(
                      spots: gaSpots,
                      color: AppColors.primary,
                      barWidth: 2.5,
                      isCurved: false,
                      dotData: FlDotData(show: gaSpots.length <= 20),
                    ),
                  if (maSpots.isNotEmpty)
                    LineChartBarData(
                      spots: maSpots,
                      color: AppColors.accent,
                      barWidth: 2.5,
                      isCurved: false,
                      dotData: FlDotData(show: maSpots.length <= 20),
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

class _ComparisonBarCharts extends StatelessWidget {
  const _ComparisonBarCharts({required this.ga, required this.ma});

  final AlgorithmResult ga;
  final AlgorithmResult ma;

  @override
  Widget build(BuildContext context) {
    final elapsedChart = _SingleBarPanel(
      title: 'Execution Time (ms)',
      gaValue: ga.metrics.elapsedMs.toDouble(),
      maValue: ma.metrics.elapsedMs.toDouble(),
      unitSuffix: 'ms',
    );

    final softPenaltyChart = _SingleBarPanel(
      title: 'Soft Penalty',
      gaValue: ga.fitness.softPenalty.toDouble(),
      maValue: ma.fitness.softPenalty.toDouble(),
      unitSuffix: '',
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 720) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: elapsedChart),
              const SizedBox(width: 16),
              Expanded(child: softPenaltyChart),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            elapsedChart,
            const SizedBox(height: 16),
            softPenaltyChart,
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
    final maxVal = math.max(gaValue, maValue);
    final safeMaxY = math.max(1.0, maxVal * 1.2);
    final interval = math.max(0.5, safeMaxY / 4);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              Text(
                'GA ${gaValue.round()}${unitSuffix.isEmpty ? '' : ' $unitSuffix'} · MA ${maValue.round()}${unitSuffix.isEmpty ? '' : ' $unitSuffix'}',
                style: AppTheme.monoSmall.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 180,
            child: BarChart(
              BarChartData(
                minY: 0,
                maxY: safeMaxY,
                alignment: BarChartAlignment.spaceEvenly,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: interval,
                  getDrawingHorizontalLine: (_) =>
                      const FlLine(color: AppColors.border, strokeWidth: 1),
                ),
                borderData: FlBorderData(
                  show: true,
                  border: Border.all(color: AppColors.border),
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
                      reservedSize: 44,
                      interval: interval,
                      getTitlesWidget: (value, meta) => SideTitleWidget(
                        meta: meta,
                        child: Text(
                          value.toStringAsFixed(
                            value == value.roundToDouble() ? 0 : 1,
                          ),
                          style: AppTheme.monoSmall.copyWith(fontSize: 10),
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 26,
                      getTitlesWidget: (value, meta) {
                        final label = value.toInt() == 0 ? 'GA' : 'MA';
                        return SideTitleWidget(
                          meta: meta,
                          child: Text(label, style: AppTheme.monoSmall),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: [
                  BarChartGroupData(
                    x: 0,
                    barRods: [
                      BarChartRodData(
                        toY: gaValue,
                        color: AppColors.primary,
                        width: 28,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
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
                        width: 28,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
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
  const _ChartLegend();

  @override
  Widget build(BuildContext context) {
    return const Wrap(
      spacing: 16,
      runSpacing: 6,
      children: [
        _LegendItem(color: AppColors.primary, label: 'GA'),
        _LegendItem(color: AppColors.accent, label: 'MA'),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: AppTheme.monoSmall),
      ],
    );
  }
}
