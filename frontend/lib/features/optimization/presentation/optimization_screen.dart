import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_state.dart';
import '../../../core/widgets/section_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../problem_setup/models/problem_models.dart';
import '../cubit/optimization_cubit.dart';
import '../cubit/optimization_state.dart';
import '../models/optimization_models.dart';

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
        final statusInfo = _statusBadgeMeta(state.activeStatus);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Algorithm Execution Workspace',
                        style: textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Select an optimization mode, configure parameters, and monitor solver progress.',
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                StatusBadge(label: statusInfo.label, tone: statusInfo.tone),
              ],
            ),
            const SizedBox(height: 16),
            _ProblemReadinessBanner(
              problem: widget.problem,
              problemVersion: widget.problemVersion,
              isProblemValid: widget.isProblemValid,
              submittedProblemVersion: state.submittedProblemVersion,
              hasCurrentJob: state.currentJob != null,
              onOpenSetup: widget.onOpenSetup,
            ),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Optimization Mode',
              subtitle: 'Choose single-algorithm execution or a same-seed GA vs MA comparison.',
              child: _ModeSelector(
                selectedMode: state.mode,
                enabled: !isLocked,
                onSelected: cubit.setMode,
              ),
            ),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Solver Parameters',
              subtitle: 'Configured generation and evaluation budgets govern termination for GA and MA runs.',
              trailing: OutlinedButton.icon(
                onPressed: isLocked
                    ? null
                    : () {
                        FocusScope.of(context).unfocus();
                        cubit.resetDefaults();
                      },
                icon: const Icon(Icons.restart_alt, size: 18),
                label: const Text('Reset to Defaults'),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ParameterForm(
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
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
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
                      OutlinedButton.icon(
                        onPressed: widget.onOpenHistory,
                        icon: const Icon(Icons.history, size: 18),
                        label: const Text('Open Job History'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

({String label, StatusTone tone}) _statusBadgeMeta(JobStatus? status) {
  return switch (status) {
    null => (label: 'Ready', tone: StatusTone.neutral),
    JobStatus.queued => (label: 'Queued', tone: StatusTone.primary),
    JobStatus.running => (label: 'Running', tone: StatusTone.accent),
    JobStatus.cancelling => (label: 'Cancelling', tone: StatusTone.warning),
    JobStatus.completed => (label: 'Completed', tone: StatusTone.success),
    JobStatus.cancelled => (label: 'Cancelled', tone: StatusTone.warning),
    JobStatus.failed => (label: 'Failed', tone: StatusTone.error),
  };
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FeedbackBanner(
          tone: StatusTone.success,
          title: 'Problem Ready (v$problemVersion)',
          message:
              '${problem.courses.length} courses, ${problem.lecturers.length} lecturers, '
              '${problem.rooms.length} rooms, ${problem.totalSessions} scheduled sessions.',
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
      <
        ({
          OptimizationMode mode,
          String title,
          String description,
          IconData icon,
        })
      >[
        (
          mode: OptimizationMode.ga,
          title: 'Genetic Algorithm (GA)',
          description: 'Pure evolutionary search with tournament selection, crossover, and mutation.',
          icon: Icons.hub_outlined,
        ),
        (
          mode: OptimizationMode.ma,
          title: 'Memetic Algorithm (MA)',
          description: 'Evolutionary search enhanced with hill-climbing local search on elite solutions.',
          icon: Icons.auto_awesome_outlined,
        ),
        (
          mode: OptimizationMode.compare,
          title: 'Compare Both',
          description: 'Runs GA then MA sequentially using the same seed, population, and budget.',
          icon: Icons.compare_arrows_rounded,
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
              icon: item.icon,
              selected: selectedMode == item.mode,
              enabled: enabled,
              onTap: () => onSelected(item.mode),
            ),
        ];

        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(child: cards[i]),
              ],
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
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
    required this.icon,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String title;
  final String description;
  final IconData icon;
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
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor, width: selected ? 1.5 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: selected
                        ? AppColors.primary
                        : AppColors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: textTheme.titleSmall?.copyWith(
                        color: selected
                            ? AppColors.onPrimaryContainer
                            : AppColors.onSurface,
                      ),
                    ),
                  ),
                  Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 18,
                    color: selected ? AppColors.primary : AppColors.muted,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(description, style: textTheme.bodySmall),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ResponsiveFieldGrid(children: fields),
        if (showLocalSearch) ...[
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 14),
          Text('Memetic Local Search Settings', style: textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            'Applied only during Memetic Algorithm (MA) refinement.',
            style: textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          _ResponsiveFieldGrid(
            children: [
              _ParamField(
                fieldKey: const ValueKey<String>(
                  'config_local_search_elite_fraction',
                ),
                controller: _eliteFractionCtrl,
                label: 'Local Search Elite Fraction',
                helperText: 'Range: 0.0–1.0',
                errorText: _errorForPath('config.local_search.elite_fraction'),
                enabled: widget.enabled,
                decimal: true,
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
                errorText: _errorForPath('config.local_search.max_attempts'),
                enabled: widget.enabled,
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
      ],
    );
  }
}

class _ResponsiveFieldGrid extends StatelessWidget {
  const _ResponsiveFieldGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 900
            ? 4
            : (constraints.maxWidth >= 560 ? 2 : 1);
        final itemWidth = (constraints.maxWidth - (columns - 1) * 12) / columns;

        return Wrap(
          spacing: 12,
          runSpacing: 12,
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
  });

  final Key fieldKey;
  final TextEditingController controller;
  final String label;
  final String helperText;
  final String? errorText;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final bool decimal;

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: fieldKey,
      controller: controller,
      enabled: enabled,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      style: AppTheme.monoMedium,
      decoration: InputDecoration(
        labelText: label,
        helperText: helperText,
        errorText: errorText,
        errorMaxLines: 2,
      ),
      onChanged: onChanged,
    );
  }
}
