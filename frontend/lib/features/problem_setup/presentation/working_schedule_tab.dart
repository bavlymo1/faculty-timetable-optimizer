import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_state.dart';
import '../../../core/widgets/section_card.dart';
import '../cubit/problem_setup_cubit.dart';
import '../models/problem_models.dart';

class WorkingScheduleTab extends StatefulWidget {
  const WorkingScheduleTab({super.key});

  @override
  State<WorkingScheduleTab> createState() => _WorkingScheduleTabState();
}

class _WorkingScheduleTabState extends State<WorkingScheduleTab> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _slotController = TextEditingController();

  @override
  void dispose() {
    _slotController.dispose();
    super.dispose();
  }

  void _handleAddSlot(ProblemSetupCubit cubit) {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final added = cubit.addTimeSlot(_slotController.text.trim());
    if (added) {
      _slotController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final cubit = context.read<ProblemSetupCubit>();
    final schedule = context
        .watch<ProblemSetupCubit>()
        .state
        .problem
        .workingSchedule;
    final selectedDays = schedule.days.toSet();
    final weeklySlots = schedule.days.length * schedule.slots.length;
    final slotMinutes = schedule.effectiveSlotMinutes;

    return SectionCard(
      title: 'Working Schedule Configuration',
      subtitle: 'Select active teaching days and $slotMinutes-minute HH:00 slots.',
      showHeaderDivider: true,
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: weeklySlots > 0
              ? AppColors.primaryContainer
              : AppColors.errorContainer,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          '${schedule.days.length} days × ${schedule.slots.length} slots = $weeklySlots weekly slots',
          style: AppTheme.monoSmall.copyWith(
            color: weeklySlots > 0
                ? AppColors.onPrimaryContainer
                : AppColors.onErrorContainer,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Working Days', style: textTheme.labelMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final day in WorkingSchedule.validDays)
                FilterChip(
                  label: Text(day),
                  selected: selectedDays.contains(day),
                  backgroundColor: AppColors.surface,
                  selectedColor: AppColors.primaryContainer,
                  checkmarkColor: AppColors.primary,
                  side: BorderSide(
                    color: selectedDays.contains(day)
                        ? AppColors.primary.withValues(alpha: 0.4)
                        : AppColors.border,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                  labelStyle: textTheme.bodySmall?.copyWith(
                    color: selectedDays.contains(day)
                        ? AppColors.primary
                        : AppColors.onSurface,
                    fontWeight: selectedDays.contains(day)
                        ? FontWeight.w500
                        : FontWeight.w400,
                  ),
                  onSelected: (_) => cubit.toggleWorkingDay(day),
                ),
            ],
          ),
          const Divider(height: 32),
          Text('$slotMinutes-Minute Time Slots (HH:00)', style: textTheme.labelMedium),
          const SizedBox(height: 8),
          Form(
            key: _formKey,
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.start,
              children: [
                SizedBox(
                  width: 220,
                  child: TextFormField(
                    controller: _slotController,
                    style: AppTheme.monoMedium,
                    decoration: const InputDecoration(
                      labelText: 'New Time Slot',
                      hintText: 'e.g. 14:00',
                    ),
                    onFieldSubmitted: (_) => _handleAddSlot(cubit),
                    validator: (value) {
                      final trimmed = value?.trim() ?? '';
                      if (!ProblemValidator.slotPattern.hasMatch(trimmed)) {
                        return 'Use 24-hour HH:00 (00:00–23:00).';
                      }
                      if (schedule.slots.contains(trimmed)) {
                        return 'Slot "$trimmed" already exists.';
                      }
                      return null;
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: FilledButton.icon(
                    style: AppTheme.compactPrimaryButtonStyle,
                    onPressed: () => _handleAddSlot(cubit),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Add Slot'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (schedule.slots.isEmpty)
            EmptyStatePanel(
              icon: Icons.schedule,
              title: 'No time slots defined',
              description:
                  'Add at least one $slotMinutes-minute HH:00 slot (for example 09:00) above.',
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final slot in schedule.slots)
                  InputChip(
                    label: Text(slot, style: AppTheme.monoSmall),
                    backgroundColor: AppColors.surfaceVariant,
                    side: const BorderSide(color: AppColors.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                    deleteButtonTooltipMessage: 'Remove slot $slot',
                    onDeleted: () => cubit.removeTimeSlot(slot),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Each session lasts $slotMinutes minutes.',
              style: textTheme.labelSmall?.copyWith(color: AppColors.success),
            ),
          ],
        ],
      ),
    );
  }
}
