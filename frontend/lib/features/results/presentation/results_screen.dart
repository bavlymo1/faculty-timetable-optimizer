import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_state.dart';
import '../../../core/widgets/status_badge.dart';
import '../../optimization/models/optimization_models.dart';
import 'comparison_tab.dart';
import 'constraint_analysis_tab.dart';
import 'results_helpers.dart';
import 'timetable_tab.dart';

class ResultsScreen extends StatefulWidget {
  const ResultsScreen({
    super.key,
    this.job,
    this.isProblemModifiedSinceJob = false,
    this.onNavigateToSetup,
    this.onNavigateToOptimize,
    this.onOpenHistory,
  });

  final Job? job;
  final bool isProblemModifiedSinceJob;
  final VoidCallback? onNavigateToSetup;
  final VoidCallback? onNavigateToOptimize;
  final VoidCallback? onOpenHistory;

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late AlgorithmType _selectedAlgorithm;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this)
      ..addListener(_handleTabChanged);
    _selectedAlgorithm = _defaultAlgorithmFor(widget.job);
  }

  @override
  void didUpdateWidget(covariant ResultsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newJob = widget.job;
    if (oldWidget.job?.jobId != newJob?.jobId) {
      _selectedAlgorithm = _defaultAlgorithmFor(newJob);
      return;
    }
    if (newJob != null) {
      final hasSelected = _resultFor(newJob, _selectedAlgorithm) != null;
      if (!hasSelected) {
        _selectedAlgorithm = _defaultAlgorithmFor(newJob);
      }
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  void _handleTabChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  static AlgorithmType _defaultAlgorithmFor(Job? job) {
    if (job == null) return AlgorithmType.ga;
    final ga = job.results.ga;
    final ma = job.results.ma;
    if (job.algorithm == OptimizationMode.ma && ma != null) {
      return AlgorithmType.ma;
    }
    if (ga != null) return AlgorithmType.ga;
    if (ma != null) return AlgorithmType.ma;
    return AlgorithmType.ga;
  }

  static AlgorithmResult? _resultFor(Job job, AlgorithmType algorithm) {
    return switch (algorithm) {
      AlgorithmType.ga => job.results.ga,
      AlgorithmType.ma => job.results.ma,
    };
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    final hasAnyResult =
        job != null && (job.results.ga != null || job.results.ma != null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildHeader(context, job),
        const SizedBox(height: 16),
        if (!hasAnyResult)
          _buildEmptyOrFailedState(job)
        else
          _buildResultsBody(context, job),
      ],
    );
  }

  Widget _buildHeader(BuildContext context, Job? job) {
    final textTheme = Theme.of(context).textTheme;

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Optimization Results', style: textTheme.headlineMedium),
            const SizedBox(height: 4),
            Text(
              'Inspect generated weekly timetables, constraint violation breakdowns, and convergence comparisons.',
              style: textTheme.bodySmall,
            ),
          ],
        ),
        if (job != null)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusBadge(
                label: 'Job ${job.jobId}',
                tone: StatusTone.neutral,
                showDot: false,
              ),
              StatusBadge(
                label: modeLabel(job.algorithm),
                tone: StatusTone.primary,
                showDot: false,
                mono: false,
              ),
              StatusBadge(
                label: job.status.value,
                tone: _jobStatusTone(job.status),
              ),
              if (widget.onOpenHistory != null)
                OutlinedButton.icon(
                  onPressed: widget.onOpenHistory,
                  icon: const Icon(Icons.history, size: 16),
                  label: const Text('Job History'),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildEmptyOrFailedState(Job? job) {
    final actions = Wrap(
      spacing: 12,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        FilledButton.icon(
          onPressed: widget.onNavigateToOptimize,
          icon: const Icon(Icons.play_arrow_outlined, size: 18),
          label: const Text('Go to Optimization'),
        ),
        OutlinedButton.icon(
          onPressed: widget.onOpenHistory,
          icon: const Icon(Icons.history, size: 18),
          label: const Text('Browse Job History'),
        ),
      ],
    );

    if (job != null && job.error != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          FeedbackBanner(
            tone: StatusTone.error,
            title: 'Job Failed (${job.error!.code})',
            message: job.error!.message,
          ),
          const SizedBox(height: 16),
          EmptyStatePanel(
            icon: Icons.error_outline,
            title: 'No Timetable Produced',
            description:
                'Job ${job.jobId} terminated without a result snapshot. You can return to Optimization or open Job History.',
            action: actions,
          ),
        ],
      );
    }

    if (job != null) {
      return EmptyStatePanel(
        icon: Icons.hourglass_empty_outlined,
        title: 'No Results Available Yet',
        description:
            'Job ${job.jobId} (${job.status.value}) does not have completed or partial algorithm results yet.',
        action: actions,
      );
    }

    return EmptyStatePanel(
      icon: Icons.calendar_month_outlined,
      title: 'No Optimization Results Selected',
      description: 'Run an optimization job or select a previous run from Job History to inspect timetables, constraints, and comparisons.',
      action: actions,
    );
  }

  Widget _buildResultsBody(BuildContext context, Job job) {
    final ga = job.results.ga;
    final ma = job.results.ma;
    final hasBoth = ga != null && ma != null;
    final activeResult = _resultFor(job, _selectedAlgorithm) ?? ga ?? ma!;
    final showAlgorithmSelector = _tabController.index != 2;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.isProblemModifiedSinceJob) ...[
          FeedbackBanner(
            tone: StatusTone.warning,
            title: 'Problem Setup Modified Since Job Run',
            message:
                'Your active problem setup has been edited after job ${job.jobId} was submitted. All names, schedules, and conflicts below use the immutable problem snapshot captured for this job.',
            action: widget.onNavigateToSetup != null
                ? OutlinedButton(
                    onPressed: widget.onNavigateToSetup,
                    child: const Text('Review Setup'),
                  )
                : null,
          ),
          const SizedBox(height: 16),
        ],
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final tabBar = TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                dividerColor: Colors.transparent,
                tabs: const <Tab>[
                  Tab(text: 'Timetable'),
                  Tab(text: 'Constraint Analysis'),
                  Tab(text: 'Comparison'),
                ],
              );

              final selector = showAlgorithmSelector
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: hasBoth
                          ? SegmentedButton<AlgorithmType>(
                              showSelectedIcon: false,
                              segments: const <ButtonSegment<AlgorithmType>>[
                                ButtonSegment<AlgorithmType>(
                                  value: AlgorithmType.ga,
                                  label: Text('GA'),
                                ),
                                ButtonSegment<AlgorithmType>(
                                  value: AlgorithmType.ma,
                                  label: Text('MA'),
                                ),
                              ],
                              selected: <AlgorithmType>{_selectedAlgorithm},
                              onSelectionChanged: (selection) {
                                if (selection.isNotEmpty) {
                                  setState(
                                    () => _selectedAlgorithm = selection.first,
                                  );
                                }
                              },
                            )
                          : StatusBadge(
                              label:
                                  'Showing ${algorithmFullLabel(activeResult.algorithm)}',
                              tone: activeResult.algorithm == AlgorithmType.ga
                                  ? StatusTone.primary
                                  : StatusTone.accent,
                              mono: false,
                            ),
                    )
                  : null;

              if (constraints.maxWidth >= 680) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(child: tabBar),
                    if (selector != null) ...[
                      const SizedBox(width: 12),
                      selector,
                    ],
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  tabBar,
                  if (selector != null)
                    Align(alignment: Alignment.centerRight, child: selector),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        switch (_tabController.index) {
          0 => TimetableTab(problem: job.problem, result: activeResult),
          1 => ConstraintAnalysisTab(
            job: job,
            problem: job.problem,
            result: activeResult,
          ),
          _ => ComparisonTab(job: job),
        },
      ],
    );
  }

  static StatusTone _jobStatusTone(JobStatus status) {
    return switch (status) {
      JobStatus.completed => StatusTone.success,
      JobStatus.cancelled => StatusTone.warning,
      JobStatus.failed => StatusTone.error,
      JobStatus.queued ||
      JobStatus.running ||
      JobStatus.cancelling => StatusTone.primary,
    };
  }
}
