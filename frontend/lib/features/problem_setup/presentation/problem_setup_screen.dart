import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_state.dart';
import '../../../core/widgets/section_card.dart';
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
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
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
              ],
            ),
            _buildValidationFooter(context, state),
          ],
        );

        if (constraints.hasBoundedHeight) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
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
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Scheduling Problem Definition',
                style: textTheme.headlineMedium,
              ),
              const SizedBox(height: 2),
              Text(
                'Define courses, lecturers, classrooms, student groups, teaching sessions, and working periods.',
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
              style: AppTheme.compactOutlinedButtonStyle,
              onPressed: cubit.importFromPicker,
              icon: const Icon(
                Icons.upload_file_outlined,
                size: 16,
                color: AppColors.primary,
              ),
              label: const Text('Import JSON'),
            ),
            OutlinedButton.icon(
              style: AppTheme.compactOutlinedButtonStyle,
              onPressed: cubit.exportToJson,
              icon: const Icon(
                Icons.download_outlined,
                size: 16,
                color: AppColors.primary,
              ),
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
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 12),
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
                      size: 16,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Load Sample',
                      style: textTheme.labelMedium?.copyWith(
                        color: AppColors.onSurface,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.arrow_drop_down,
                      size: 16,
                      color: AppColors.onSurface,
                    ),
                  ],
                ),
              ),
            ),
            OutlinedButton.icon(
              style: AppTheme.compactOutlinedButtonStyle,
              onPressed: state.isValidatingServer
                  ? null
                  : cubit.validateWithBackend,
              icon: state.isValidatingServer
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(
                      Icons.verified_outlined,
                      size: 16,
                      color: AppColors.primary,
                    ),
              label: Text(
                state.isValidatingServer ? 'Validating…' : 'Validate with API',
              ),
            ),
            OutlinedButton.icon(
              style: AppTheme.compactDangerOutlinedButtonStyle,
              onPressed: () =>
                  _confirmClearProblem(context, cubit, state.problem),
              icon: const Icon(
                Icons.delete_outline,
                size: 16,
                color: AppColors.error,
              ),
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

    return SummaryStrip(
      cells: <SummaryCellData>[
        (
          label: 'Courses',
          value: '${problem.courses.length}',
          valueColor: problem.courses.isEmpty ? AppColors.warning : null,
        ),
        (
          label: 'Lecturers',
          value: '${problem.lecturers.length}',
          valueColor: problem.lecturers.isEmpty ? AppColors.warning : null,
        ),
        (
          label: 'Classrooms',
          value: '${problem.rooms.length}',
          valueColor: problem.rooms.isEmpty ? AppColors.warning : null,
        ),
        (
          label: 'Groups',
          value: '${problem.studentGroups.length}',
          valueColor: null,
        ),
        (
          label: 'Weekly Slots',
          value: '$weeklySlots',
          valueColor: weeklySlots == 0 ? AppColors.error : AppColors.accent,
        ),
        (
          label: 'Total Sessions',
          value: '${problem.totalSessions}',
          valueColor: problem.totalSessions == 0
              ? AppColors.warning
              : AppColors.primary,
        ),
      ],
    );
  }

  Future<void> _confirmClearProblem(
    BuildContext context,
    ProblemSetupCubit cubit,
    Problem problem,
  ) async {
    final hasAnyData =
        problem.courses.isNotEmpty ||
        problem.lecturers.isNotEmpty ||
        problem.rooms.isNotEmpty ||
        problem.studentGroups.isNotEmpty ||
        problem.electivePairs.isNotEmpty;
    if (!hasAnyData) {
      cubit.clearProblem();
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear Problem Definition?'),
        content: const SizedBox(
          width: 420,
          child: Text(
            'This will remove all courses, lecturers, classrooms, student groups, elective pairs, and teaching sessions from the current setup.',
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Clear Problem'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      cubit.clearProblem();
    }
  }

  Widget _buildTabbedEditor() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            dividerColor: Colors.transparent,
            padding: EdgeInsets.zero,
            labelPadding: const EdgeInsets.only(right: 24),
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

    String pluralize(int n, String unit) => n == 1 ? '1 $unit' : '$n ${unit}s';
    final p = state.problem;
    final summaryText = errors.isEmpty
        ? '${pluralize(p.courses.length, 'course')}, '
              '${pluralize(p.lecturers.length, 'lecturer')}, '
              '${pluralize(p.rooms.length, 'classroom')}, '
              '${pluralize(p.studentGroups.length, 'student group')}, '
              'and ${pluralize(p.totalSessions, 'weekly session')} '
              '(${pluralize(p.totalTeachingHours, 'teaching hour')}) configured.'
        : 'Resolve validation errors before starting optimization.';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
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
                  Icon(
                    errors.isEmpty
                        ? Icons.check_circle_outline
                        : Icons.error_outline,
                    size: 20,
                    color: errors.isEmpty ? AppColors.success : AppColors.error,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              errors.isEmpty
                                  ? 'Problem Definition Valid'
                                  : 'Validation Issues Detected',
                              style: textTheme.titleSmall,
                            ),
                            StatusBadge(label: badgeLabel, tone: badgeTone),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(summaryText, style: textTheme.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
              FilledButton(
                onPressed: state.canStartOptimization
                    ? () => widget.onContinueToOptimize?.call()
                    : null,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Continue to Optimization'),
                    SizedBox(width: 8),
                    Icon(Icons.arrow_forward, size: 18),
                  ],
                ),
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
