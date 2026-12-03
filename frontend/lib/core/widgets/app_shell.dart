import 'package:flutter/material.dart';

import '../../features/optimization/presentation/optimization_screen.dart';
import '../../features/problem_setup/presentation/problem_setup_screen.dart';
import '../../features/results/presentation/results_screen.dart';
import '../network/api_client.dart';
import '../theme/app_theme.dart';
import 'app_sidebar.dart';

enum _BackendHealthState { checking, healthy, unreachable }

class AppShell extends StatefulWidget {
  const AppShell({super.key, this.apiClient});

  final ApiClient? apiClient;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _destinations = <({String label, IconData icon, Widget screen})>[
    (label: 'Problem Setup', icon: Icons.tune, screen: ProblemSetupScreen()),
    (
      label: 'Optimize',
      icon: Icons.play_circle_outline,
      screen: OptimizationScreen(),
    ),
    (
      label: 'Results',
      icon: Icons.calendar_month_outlined,
      screen: ResultsScreen(),
    ),
  ];

  late final ApiClient _apiClient = widget.apiClient ?? ApiClient();
  int _selectedIndex = 0;
  bool _isSidebarExpanded = true;
  _BackendHealthState _healthState = _BackendHealthState.checking;

  @override
  void initState() {
    super.initState();
    _verifyBackendHealth();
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

    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isSidebarExpanded)
            AppSidebar(
              items: [
                for (final d in _destinations) (label: d.label, icon: d.icon),
              ],
              selectedIndex: _selectedIndex,
              onSelected: (index) => setState(() => _selectedIndex = index),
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
                    border: Border(bottom: BorderSide(color: AppColors.border)),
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
                      _BackendHealthBadge(state: _healthState),
                      const SizedBox(width: 4),
                      IconButton(
                        onPressed: _healthState == _BackendHealthState.checking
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
                        child: current.screen,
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
