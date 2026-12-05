import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_state.dart';
import '../../../core/widgets/status_badge.dart';
import '../cubit/optimization_cubit.dart';
import '../cubit/optimization_state.dart';
import '../models/optimization_models.dart';
import 'job_status_helpers.dart';

class JobHistoryDialog extends StatefulWidget {
  const JobHistoryDialog({super.key, this.pageSize = 20});

  final int pageSize;

  static Future<void> show(BuildContext context, {int pageSize = 20}) {
    final cubit = context.read<OptimizationCubit>();
    cubit.loadHistory(limit: pageSize, offset: 0);
    return showDialog<void>(
      context: context,
      builder: (_) => BlocProvider<OptimizationCubit>.value(
        value: cubit,
        child: JobHistoryDialog(pageSize: pageSize),
      ),
    );
  }

  @override
  State<JobHistoryDialog> createState() => _JobHistoryDialogState();
}

class _JobHistoryDialogState extends State<JobHistoryDialog> {
  @override
  void initState() {
    super.initState();
    final cubit = context.read<OptimizationCubit>();
    if (cubit.state.historyPage == null &&
        !cubit.state.isLoadingHistory &&
        cubit.state.historyError == null) {
      cubit.loadHistory(limit: widget.pageSize, offset: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780, maxHeight: 580),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: BlocBuilder<OptimizationCubit, OptimizationState>(
            builder: (context, state) {
              final cubit = context.read<OptimizationCubit>();
              final page = state.historyPage;
              final currentLimit = page?.limit ?? widget.pageSize;
              final currentOffset = page?.offset ?? 0;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.history,
                        size: 20,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Job History',
                          style: textTheme.headlineSmall,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Refresh job history',
                        style: AppTheme.compactIconButtonStyle,
                        onPressed: state.isLoadingHistory
                            ? null
                            : () => cubit.loadHistory(
                                limit: currentLimit,
                                offset: currentOffset,
                              ),
                        icon: const Icon(Icons.refresh, size: 18),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Close',
                        style: AppTheme.compactIconButtonStyle,
                        onPressed: () {
                          final nav = Navigator.of(context);
                          if (nav.canPop()) nav.pop();
                        },
                        icon: const Icon(Icons.close, size: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(),
                  const SizedBox(height: 12),
                  Expanded(
                    child: _buildBody(
                      context,
                      state,
                      cubit,
                      currentLimit,
                      currentOffset,
                    ),
                  ),
                  if (page != null) ...[
                    const SizedBox(height: 12),
                    const Divider(),
                    const SizedBox(height: 12),
                    _PaginationFooter(
                      page: page,
                      isLoading: state.isLoadingHistory,
                      onPrevious: () => cubit.loadHistory(
                        limit: page.limit,
                        offset: math.max(0, page.offset - page.limit),
                      ),
                      onNext: () => cubit.loadHistory(
                        limit: page.limit,
                        offset: page.offset + page.limit,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    OptimizationState state,
    OptimizationCubit cubit,
    int limit,
    int offset,
  ) {
    if (state.isLoadingHistory && state.historyPage == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.historyError != null) {
      return Center(
        child: SingleChildScrollView(
          child: FeedbackBanner(
            tone: StatusTone.error,
            title: 'Failed to Load Job History',
            message: state.historyError!,
            action: OutlinedButton(
              style: AppTheme.compactOutlinedButtonStyle,
              onPressed: () => cubit.loadHistory(limit: limit, offset: offset),
              child: const Text('Retry'),
            ),
          ),
        ),
      );
    }

    final page = state.historyPage;
    if (page == null || page.items.isEmpty) {
      return const Center(
        child: SingleChildScrollView(
          child: EmptyStatePanel(
            icon: Icons.history_toggle_off,
            title: 'No Optimization Jobs Recorded',
            description: 'Submitted GA, MA, and Compare jobs will appear here so you can reopen or inspect them.',
          ),
        ),
      );
    }

    return Stack(
      children: [
        ListView.separated(
          itemCount: page.items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final item = page.items[index];
            return _HistoryRow(
              item: item,
              onOpen: () async {
                final navigator = Navigator.of(context);
                final opened = await cubit.openJob(item.jobId);
                if (!context.mounted) return;
                if (opened && navigator.canPop()) {
                  navigator.pop();
                }
              },
            );
          },
        ),
        if (state.isLoadingHistory)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(minHeight: 2),
          ),
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.item, required this.onOpen});

  final JobSummary item;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final badge = jobStatusBadgeMeta(item.status);
    final modeLabel = optimizationModeLabel(item.algorithm);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(item.jobId, style: AppTheme.monoMedium),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text(modeLabel, style: AppTheme.monoSmall),
                    ),
                    StatusBadge(label: badge.label, tone: badge.tone),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 14,
                  runSpacing: 4,
                  children: [
                    Text(
                      'Created: ${_formatUtc(item.createdAt)}',
                      style: textTheme.bodySmall,
                    ),
                    if (item.startedAt != null)
                      Text(
                        'Started: ${_formatUtc(item.startedAt!)}',
                        style: textTheme.bodySmall,
                      ),
                    if (item.finishedAt != null)
                      Text(
                        'Finished: ${_formatUtc(item.finishedAt!)}',
                        style: textTheme.bodySmall,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(
            style: AppTheme.compactOutlinedButtonStyle,
            onPressed: onOpen,
            child: const Text('Open'),
          ),
        ],
      ),
    );
  }
}

class _PaginationFooter extends StatelessWidget {
  const _PaginationFooter({
    required this.page,
    required this.isLoading,
    required this.onPrevious,
    required this.onNext,
  });

  final JobList page;
  final bool isLoading;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final start = page.items.isEmpty ? 0 : page.offset + 1;
    final end = page.offset + page.items.length;
    final hasPrev = !isLoading && page.offset > 0;
    final hasNext = !isLoading && end < page.total;

    return Row(
      children: [
        Expanded(
          child: Text(
            'Showing $start–$end of ${page.total}',
            style: textTheme.bodySmall,
          ),
        ),
        OutlinedButton.icon(
          style: AppTheme.compactOutlinedButtonStyle,
          onPressed: hasPrev ? onPrevious : null,
          icon: const Icon(Icons.chevron_left, size: 16),
          label: const Text('Previous'),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          style: AppTheme.compactOutlinedButtonStyle,
          onPressed: hasNext ? onNext : null,
          icon: const Icon(Icons.chevron_right, size: 16),
          label: const Text('Next'),
        ),
      ],
    );
  }
}

String _formatUtc(DateTime dt) {
  final u = dt.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${u.year}-${two(u.month)}-${two(u.day)} '
      '${two(u.hour)}:${two(u.minute)}:${two(u.second)} UTC';
}
