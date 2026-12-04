import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../features/optimization/cubit/optimization_cubit.dart';
import '../../features/optimization/models/optimization_models.dart';
import '../../features/optimization/presentation/job_history_dialog.dart';
import '../../features/optimization/presentation/optimization_screen.dart';
import '../../features/problem_setup/cubit/problem_setup_cubit.dart';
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
    _problemSetupCubit.close();
    _optimizationCubit.close();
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

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final current = _destinations[_selectedIndex];

    return MultiBlocProvider(
      providers: [
        BlocProvider<ProblemSetupCubit>.value(value: _problemSetupCubit),
        BlocProvider<OptimizationCubit>.value(value: _optimizationCubit),
      ],
      child: Builder(
        builder: (context) {
          final setupState = context.watch<ProblemSetupCubit>().state;
          final optState = context.watch<OptimizationCubit>().state;
          final activeStatus = optState.activeStatus;

          final currentScreen = switch (_selectedIndex) {
            0 => ProblemSetupScreen(
              onContinueToOptimize: () => setState(() => _selectedIndex = 1),
            ),
            1 => OptimizationScreen(
              problem: setupState.problem,
              problemVersion: setupState.version,
              isProblemValid: setupState.canStartOptimization,
              onViewResults: () => setState(() => _selectedIndex = 2),
              onOpenSetup: () => setState(() => _selectedIndex = 0),
              onOpenHistory: () => JobHistoryDialog.show(context),
            ),
            _ => ResultsScreen(
              job: optState.currentJob,
              isProblemModifiedSinceJob:
                  optState.currentJob != null &&
                  optState.submittedProblemVersion != null &&
                  optState.submittedProblemVersion != setupState.version,
              onNavigateToSetup: () => setState(() => _selectedIndex = 0),
              onNavigateToOptimize: () => setState(() => _selectedIndex = 1),
              onOpenHistory: () => JobHistoryDialog.show(context),
            ),
          };

          return Scaffold(
            body: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_isSidebarExpanded)
                  AppSidebar(
                    items: _destinations,
                    selectedIndex: _selectedIndex,
                    onSelected: (index) =>
                        setState(() => _selectedIndex = index),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        height: 56,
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
                              icon: const Icon(Icons.menu, size: 20),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                current.label,
                                style: textTheme.headlineSmall,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (activeStatus != null &&
                                activeStatus.isActive) ...[
                              _ActiveJobPill(
                                status: activeStatus,
                                jobId: optState.activeJobId,
                                onTap: () => setState(() => _selectedIndex = 1),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Tooltip(
                              message: 'Job History',
                              child: OutlinedButton.icon(
                                onPressed: () => JobHistoryDialog.show(context),
                                icon: const Icon(Icons.history, size: 18),
                                label: const Text('History'),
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
                              icon: const Icon(Icons.refresh, size: 18),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(24),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1360),
                              child: currentScreen,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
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
    final (String label, StatusTone tone) = switch (status) {
      JobStatus.queued => ('Job Queued', StatusTone.primary),
      JobStatus.running => ('Job Running', StatusTone.accent),
      JobStatus.cancelling => ('Cancelling Job', StatusTone.warning),
      _ => (status.value, StatusTone.neutral),
    };

    final tooltip = jobId == null
        ? 'Open Optimize workspace'
        : 'Job $jobId (${status.value}) — click to monitor';

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: StatusBadge(label: label, tone: tone),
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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
