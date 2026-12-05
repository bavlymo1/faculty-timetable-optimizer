import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../features/optimization/cubit/optimization_cubit.dart';
import '../../features/optimization/cubit/optimization_state.dart';
import '../../features/optimization/models/optimization_models.dart';
import '../../features/optimization/presentation/job_history_dialog.dart';
import '../../features/optimization/presentation/job_status_helpers.dart';
import '../../features/optimization/presentation/optimization_screen.dart';
import '../../features/problem_setup/cubit/problem_setup_cubit.dart';
import '../../features/problem_setup/models/problem_models.dart';
import '../../features/problem_setup/presentation/problem_setup_screen.dart';
import '../../features/results/presentation/results_screen.dart';
import '../network/api_client.dart';
import '../theme/app_theme.dart';
import 'app_sidebar.dart';
import 'status_badge.dart';

enum _BackendHealthState { checking, healthy, unreachable }

class AppShell extends StatefulWidget {
  const AppShell({super.key, this.apiClient, this.assetBundle});

  final ApiClient? apiClient;
  final AssetBundle? assetBundle;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _destinations = <({String label, IconData icon})>[
    (label: 'Problem Setup', icon: Icons.tune),
    (label: 'Optimize', icon: Icons.play_circle_outline),
    (label: 'Results', icon: Icons.calendar_month_outlined),
  ];

  late final ApiClient _apiClient = widget.apiClient ?? ApiClient();
  late final ProblemSetupCubit _problemSetupCubit;
  late final OptimizationCubit _optimizationCubit;
  final ScrollController _workspaceScrollController = ScrollController();
  int _selectedIndex = 0;
  bool _isSidebarExpanded = true;
  _BackendHealthState _healthState = _BackendHealthState.checking;

  @override
  void initState() {
    super.initState();
    _problemSetupCubit = ProblemSetupCubit(
      apiClient: _apiClient,
      assetBundle: widget.assetBundle,
    )..loadSample(SampleDataset.small);
    _optimizationCubit = OptimizationCubit(apiClient: _apiClient);
    _verifyBackendHealth();
  }

  @override
  void dispose() {
    _workspaceScrollController.dispose();
    _problemSetupCubit.close();
    _optimizationCubit.close();
    _apiClient.close();
    super.dispose();
  }

  Future<void> _verifyBackendHealth() async {
    if (_healthState != _BackendHealthState.checking) {
      setState(() => _healthState = _BackendHealthState.checking);
    }

    final isHealthy = await _apiClient.checkHealth();
    if (!mounted) return;

    setState(() {
      _healthState = isHealthy
          ? _BackendHealthState.healthy
          : _BackendHealthState.unreachable;
    });
  }

  void _selectTab(int index) {
    setState(() => _selectedIndex = index);
    if (_workspaceScrollController.hasClients) {
      _workspaceScrollController.jumpTo(0);
    }
  }

  Widget _buildActiveScreen(BuildContext context) {
    return switch (_selectedIndex) {
      0 => ProblemSetupScreen(onContinueToOptimize: () => _selectTab(1)),
      1 =>
        BlocSelector<
          ProblemSetupCubit,
          ProblemSetupState,
          ({Problem problem, int version, bool canStart})
        >(
          selector: (s) => (
            problem: s.problem,
            version: s.version,
            canStart: s.canStartOptimization,
          ),
          builder: (context, setup) => OptimizationScreen(
            problem: setup.problem,
            problemVersion: setup.version,
            isProblemValid: setup.canStart,
            onViewResults: () => _selectTab(2),
            onOpenSetup: () => _selectTab(0),
            onOpenHistory: () => JobHistoryDialog.show(context),
          ),
        ),
      _ => BlocSelector<ProblemSetupCubit, ProblemSetupState, int>(
        selector: (s) => s.version,
        builder: (context, setupVersion) =>
            BlocSelector<
              OptimizationCubit,
              OptimizationState,
              ({Job? job, int? submittedVersion})
            >(
              selector: (o) => (
                job: o.currentJob,
                submittedVersion: o.submittedProblemVersion,
              ),
              builder: (context, opt) => ResultsScreen(
                job: opt.job,
                isProblemModifiedSinceJob:
                    opt.job != null &&
                    opt.submittedVersion != null &&
                    opt.submittedVersion != setupVersion,
                onNavigateToSetup: () => _selectTab(0),
                onNavigateToOptimize: () => _selectTab(1),
                onOpenHistory: () => JobHistoryDialog.show(context),
              ),
            ),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final current = _destinations[_selectedIndex];
    final isNarrowViewport = MediaQuery.sizeOf(context).width < 960;

    return MultiBlocProvider(
      providers: [
        BlocProvider<ProblemSetupCubit>.value(value: _problemSetupCubit),
        BlocProvider<OptimizationCubit>.value(value: _optimizationCubit),
      ],
      child: Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_isSidebarExpanded && !isNarrowViewport)
              AppSidebar(
                items: _destinations,
                selectedIndex: _selectedIndex,
                onSelected: _selectTab,
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: const BoxDecoration(
                      color: AppColors.surface,
                      border: Border(
                        bottom: BorderSide(color: AppColors.border),
                      ),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => setState(
                            () => _isSidebarExpanded = !_isSidebarExpanded,
                          ),
                          tooltip: 'Toggle navigation sidebar',
                          style: IconButton.styleFrom(
                            minimumSize: const Size(32, 32),
                            fixedSize: const Size(32, 32),
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: const Icon(Icons.menu, size: 20),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            current.label,
                            style: textTheme.headlineSmall,
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                        BlocSelector<
                          OptimizationCubit,
                          OptimizationState,
                          ({JobStatus? status, String? jobId})
                        >(
                          selector: (s) =>
                              (status: s.activeStatus, jobId: s.activeJobId),
                          builder: (context, active) {
                            final status = active.status;
                            if (status == null || !status.isActive) {
                              return const SizedBox.shrink();
                            }
                            return Flexible(
                              flex: 0,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: _ActiveJobPill(
                                  status: status,
                                  jobId: active.jobId,
                                  onTap: () => _selectTab(1),
                                ),
                              ),
                            );
                          },
                        ),
                        Builder(
                          builder: (context) => Tooltip(
                            message: 'Job History',
                            child: OutlinedButton.icon(
                              style: AppTheme.compactOutlinedButtonStyle,
                              onPressed: () => JobHistoryDialog.show(context),
                              icon: const Icon(Icons.history, size: 16),
                              label: const Text('History'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _BackendHealthBadge(state: _healthState),
                        const SizedBox(width: 4),
                        IconButton(
                          onPressed:
                              _healthState == _BackendHealthState.checking
                              ? null
                              : _verifyBackendHealth,
                          tooltip: 'Check backend health',
                          style: IconButton.styleFrom(
                            minimumSize: const Size(32, 32),
                            fixedSize: const Size(32, 32),
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: const Icon(Icons.refresh, size: 18),
                        ),
                      ],
                    ),
                  ),
                  if (_isSidebarExpanded && isNarrowViewport)
                    Material(
                      color: AppColors.surface,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: AppColors.border),
                          ),
                        ),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (var i = 0; i < _destinations.length; i++)
                              ChoiceChip(
                                avatar: Icon(
                                  _destinations[i].icon,
                                  size: 16,
                                  color: i == _selectedIndex
                                      ? AppColors.primary
                                      : AppColors.onSurfaceVariant,
                                ),
                                label: Text(_destinations[i].label),
                                selected: i == _selectedIndex,
                                showCheckmark: false,
                                selectedColor: AppColors.primaryContainer,
                                backgroundColor: AppColors.surface,
                                side: BorderSide(
                                  color: i == _selectedIndex
                                      ? AppColors.primary.withValues(
                                          alpha: 0.35,
                                        )
                                      : AppColors.border,
                                ),
                                labelStyle: textTheme.labelMedium?.copyWith(
                                  color: i == _selectedIndex
                                      ? AppColors.primary
                                      : AppColors.onSurfaceVariant,
                                ),
                                onSelected: (_) => _selectTab(i),
                              ),
                          ],
                        ),
                      ),
                    ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        const padding = EdgeInsets.all(16);
                        final content = constraints.deflate(padding);
                        return SingleChildScrollView(
                          controller: _workspaceScrollController,
                          padding: padding,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: content.maxHeight,
                            ),
                            child: Builder(builder: _buildActiveScreen),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveJobPill extends StatelessWidget {
  const _ActiveJobPill({required this.status, required this.onTap, this.jobId});

  final JobStatus status;
  final String? jobId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final meta = jobStatusBadgeMeta(status);
    final label = status == JobStatus.cancelling
        ? 'Cancelling Job'
        : 'Job ${meta.label}';

    final tooltip = jobId == null
        ? 'Open Optimize workspace'
        : 'Job $jobId (${status.value}) — click to monitor';

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: StatusBadge(label: label, tone: meta.tone),
      ),
    );
  }
}

class _BackendHealthBadge extends StatelessWidget {
  const _BackendHealthBadge({required this.state});

  final _BackendHealthState state;

  @override
  Widget build(BuildContext context) {
    final (
      String label,
      Color bg,
      Color fg,
      Color dotColor,
      Color border,
    ) = switch (state) {
      _BackendHealthState.checking => (
        'Checking backend…',
        AppColors.surfaceVariant,
        AppColors.onSurfaceVariant,
        AppColors.secondary,
        AppColors.border,
      ),
      _BackendHealthState.healthy => (
        'API: ok',
        AppColors.successContainer,
        AppColors.onSuccessContainer,
        AppColors.success,
        AppColors.success.withValues(alpha: 0.2),
      ),
      _BackendHealthState.unreachable => (
        'API: offline',
        AppColors.errorContainer,
        AppColors.onErrorContainer,
        AppColors.error,
        AppColors.error.withValues(alpha: 0.2),
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(label, style: AppTheme.monoSmall.copyWith(color: fg)),
        ],
      ),
    );
  }
}
