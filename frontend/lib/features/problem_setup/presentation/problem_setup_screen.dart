import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_state.dart';
import '../../../core/widgets/status_badge.dart';
import '../cubit/problem_setup_cubit.dart';
import '../models/problem_models.dart';
import 'entities_tab.dart';
import 'groups_electives_tab.dart';
import 'requirements_matrix_tab.dart';
import 'working_schedule_tab.dart';

class ProblemSetupScreen extends StatefulWidget {
  const ProblemSetupScreen({super.key, this.onContinueToOptimize});

  final VoidCallback? onContinueToOptimize;

  @override
  State<ProblemSetupScreen> createState() => _ProblemSetupScreenState();
}

class _ProblemSetupScreenState extends State<ProblemSetupScreen> {
  ProblemSetupCubit? _ancestorCubit;
  ProblemSetupCubit? _ownedCubit;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    try {
      _ancestorCubit = BlocProvider.of<ProblemSetupCubit>(
        context,
        listen: false,
      );
    } on Object {
      _ancestorCubit = null;
      _ownedCubit ??= ProblemSetupCubit(apiClient: ApiClient());
    }
  }

  @override
  void dispose() {
    _ownedCubit?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final view = _ProblemSetupView(
      onContinueToOptimize: widget.onContinueToOptimize,
    );
    if (_ancestorCubit != null) {
      return view;
    }
    return BlocProvider<ProblemSetupCubit>.value(
      value: _ownedCubit!,
      child: view,
    );
  }
}

class _ProblemSetupView extends StatefulWidget {
  const _ProblemSetupView({this.onContinueToOptimize});

  final VoidCallback? onContinueToOptimize;

  @override
  State<_ProblemSetupView> createState() => _ProblemSetupViewState();
}

class _ProblemSetupViewState extends State<_ProblemSetupView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(
    length: 4,
    vsync: this,
  );

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ProblemSetupCubit>();
    final state = context.watch<ProblemSetupCubit>().state;

    return LayoutBuilder(
      builder: (context, constraints) {
        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeaderAndActions(context, cubit, state),
            if (state.errorMessage != null) ...[
              const SizedBox(height: 12),
              FeedbackBanner(
                message: state.errorMessage!,
                tone: StatusTone.error,
                onDismiss: cubit.dismissMessages,
              ),
            ] else if (state.statusMessage != null) ...[
              const SizedBox(height: 12),
              FeedbackBanner(
                message: state.statusMessage!,
                tone: StatusTone.success,
                onDismiss: cubit.dismissMessages,
              ),
            ],
            const SizedBox(height: 16),
            _buildMetricsStrip(state.problem),
            const SizedBox(height: 16),
            _buildTabbedEditor(),
            const SizedBox(height: 16),
            _buildValidationFooter(context, state),
          ],
        );

        if (constraints.hasBoundedHeight) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: content,
          );
        }
        return content;
      },
    );
  }

  Widget _buildHeaderAndActions(
    BuildContext context,
    ProblemSetupCubit cubit,
    ProblemSetupState state,
  ) {
    final textTheme = Theme.of(context).textTheme;

    return Wrap(
      spacing: 16,
      runSpacing: 12,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Scheduling Problem Definition',
                style: textTheme.headlineMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'Define departments, courses, lecturers, classrooms, student groups, teaching hours, and working periods.',
                style: textTheme.bodySmall,
              ),
            ],
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: cubit.importFromPicker,
              icon: const Icon(Icons.file_upload_outlined, size: 18),
              label: const Text('Import JSON'),
            ),
            OutlinedButton.icon(
              onPressed: cubit.exportToJson,
              icon: const Icon(Icons.file_download_outlined, size: 18),
              label: const Text('Export JSON'),
            ),
            PopupMenuButton<SampleDataset>(
              tooltip: 'Load a bundled sample dataset',
              onSelected: cubit.loadSample,
              itemBuilder: (context) => [
                for (final dataset in SampleDataset.values)
                  PopupMenuItem<SampleDataset>(
                    value: dataset,
                    child: Text(dataset.label),
                  ),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.dataset_outlined,
                      size: 18,
                      color: AppColors.onSurface,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Load Sample',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.arrow_drop_down,
                      size: 18,
                      color: AppColors.onSurface,
                    ),
                  ],
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: state.isValidatingServer
                  ? null
                  : cubit.validateWithBackend,
              icon: state.isValidatingServer
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.verified_outlined, size: 18),
              label: Text(
                state.isValidatingServer ? 'Validating…' : 'Validate with API',
              ),
            ),
            OutlinedButton.icon(
              onPressed: cubit.clearProblem,
              icon: const Icon(Icons.delete_sweep_outlined, size: 18),
              label: const Text('Clear Problem'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMetricsStrip(Problem problem) {
    final weeklySlots =
        problem.workingSchedule.days.length *
        problem.workingSchedule.slots.length;

    final cards = <Widget>[
      MetricCard(
        label: 'Courses',
        value: '${problem.courses.length}',
        tone: problem.courses.isEmpty ? StatusTone.warning : StatusTone.primary,
      ),
      MetricCard(
        label: 'Lecturers',
        value: '${problem.lecturers.length}',
        tone: problem.lecturers.isEmpty
            ? StatusTone.warning
            : StatusTone.primary,
      ),
      MetricCard(
        label: 'Classrooms',
        value: '${problem.rooms.length}',
        tone: problem.rooms.isEmpty ? StatusTone.warning : StatusTone.primary,
      ),
      MetricCard(
        label: 'Student Groups',
        value: '${problem.studentGroups.length}',
        tone: StatusTone.neutral,
      ),
      MetricCard(
        label: 'Weekly Slots',
        value: '$weeklySlots',
        tone: weeklySlots == 0 ? StatusTone.error : StatusTone.accent,
      ),
      MetricCard(
        label: 'Total Sessions',
        value: '${problem.totalSessions}',
        tone: problem.totalSessions == 0
            ? StatusTone.warning
            : StatusTone.success,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 900) {
          return Row(
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                Expanded(child: cards[i]),
                if (i < cards.length - 1) const SizedBox(width: 12),
              ],
            ],
          );
        }

        final columns = constraints.maxWidth >= 560 ? 3 : 2;
        final itemWidth = (constraints.maxWidth - (columns - 1) * 12) / columns;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final card in cards) SizedBox(width: itemWidth, child: card),
          ],
        );
      },
    );
  }

  Widget _buildTabbedEditor() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
          child: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: const <Tab>[
              Tab(text: 'Entities'),
              Tab(text: 'Groups & Electives'),
              Tab(text: 'Requirements Matrix'),
              Tab(text: 'Working Schedule'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AnimatedBuilder(
          animation: _tabController,
          builder: (context, _) {
            return switch (_tabController.index) {
              0 => const EntitiesTab(),
              1 => const GroupsElectivesTab(),
              2 => const RequirementsMatrixTab(),
              3 => const WorkingScheduleTab(),
              _ => const EntitiesTab(),
            };
          },
        ),
      ],
    );
  }

  Widget _buildValidationFooter(BuildContext context, ProblemSetupState state) {
    final textTheme = Theme.of(context).textTheme;
    final serverCurrent = state.isServerValidationCurrent
        ? state.serverValidation
        : null;

    final errors = <ValidationIssue>[
      ...state.localValidation.errors,
      if (serverCurrent != null)
        ...serverCurrent.errors.where(
          (se) => !state.localValidation.errors.any(
            (le) => le.code == se.code && le.path == se.path,
          ),
        ),
    ];
    final warnings = <ValidationIssue>[
      ...state.localValidation.warnings,
      if (serverCurrent != null)
        ...serverCurrent.warnings.where(
          (sw) => !state.localValidation.warnings.any(
            (lw) => lw.code == sw.code && lw.path == sw.path,
          ),
        ),
    ];

    final StatusTone badgeTone;
    final String badgeLabel;
    if (errors.isNotEmpty) {
      badgeTone = StatusTone.error;
      badgeLabel = '${errors.length} Error(s)';
    } else if (warnings.isNotEmpty) {
      badgeTone = StatusTone.warning;
      badgeLabel = '${warnings.length} Warning(s)';
    } else if (serverCurrent != null && serverCurrent.valid) {
      badgeTone = StatusTone.success;
      badgeLabel = 'Valid (Local & API)';
    } else {
      badgeTone = StatusTone.success;
      badgeLabel = 'Valid Problem';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StatusBadge(label: badgeLabel, tone: badgeTone),
                  const SizedBox(width: 12),
                  Text(
                    errors.isEmpty
                        ? 'Problem satisfies scheduling schema and domain constraints.'
                        : 'Resolve validation errors before starting optimization.',
                    style: textTheme.bodySmall,
                  ),
                ],
              ),
              FilledButton.icon(
                onPressed: state.canStartOptimization
                    ? () => widget.onContinueToOptimize?.call()
                    : null,
                icon: const Icon(Icons.arrow_forward, size: 18),
                label: const Text('Continue to Optimization'),
              ),
            ],
          ),
          if (errors.isNotEmpty || warnings.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 10),
            for (final issue in errors.take(5))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: _ValidationIssueRow(issue: issue, isError: true),
              ),
            if (errors.length > 5)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '+${errors.length - 5} more error(s)',
                  style: textTheme.labelSmall?.copyWith(color: AppColors.error),
                ),
              ),
            for (final issue in warnings.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: _ValidationIssueRow(issue: issue, isError: false),
              ),
          ],
        ],
      ),
    );
  }
}

class _ValidationIssueRow extends StatelessWidget {
  const _ValidationIssueRow({required this.issue, required this.isError});

  final ValidationIssue issue;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final color = isError ? AppColors.error : AppColors.warning;
    final icon = isError ? Icons.error_outline : Icons.warning_amber_rounded;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 15, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${issue.path.isNotEmpty ? "[${issue.path}] " : ""}${issue.message}',
            style: textTheme.bodySmall?.copyWith(
              color: isError
                  ? AppColors.onErrorContainer
                  : AppColors.onWarningContainer,
            ),
          ),
        ),
      ],
    );
  }
}
