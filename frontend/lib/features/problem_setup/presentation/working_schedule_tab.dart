import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback_state.dart';
import '../../../core/widgets/section_card.dart';
import '../../../core/widgets/status_badge.dart';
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
    final cubit = context.read<ProblemSetupCubit>();
    final schedule = context
        .watch<ProblemSetupCubit>()
        .state
        .problem
        .workingSchedule;
    final selectedDays = schedule.days.toSet();
    final weeklySlots = schedule.days.length * schedule.slots.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionCard(
          title: 'Working Days',
          subtitle: 'Select the active teaching days in canonical Sunday–Saturday order.',
          trailing: StatusBadge(
            label: '${schedule.days.length} day(s)',
            tone: schedule.days.isNotEmpty
                ? StatusTone.primary
                : StatusTone.error,
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final day in WorkingSchedule.validDays)
                FilterChip(
                  label: Text(day),
                  selected: selectedDays.contains(day),
                  onSelected: (_) => cubit.toggleWorkingDay(day),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: '1-Hour Time Slots (HH:00)',
          subtitle: 'Each slot represents a single 1-hour period in 24-hour HH:00 format, kept sorted chronologically.',
          trailing: StatusBadge(
            label: '$weeklySlots weekly slots',
            tone: weeklySlots > 0 ? StatusTone.accent : StatusTone.error,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Form(
                key: _formKey,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 240,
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
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed: () => _handleAddSlot(cubit),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add Slot'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (schedule.slots.isEmpty)
                const EmptyStatePanel(
                  icon: Icons.schedule,
                  title: 'No time slots defined',
                  description: 'Add at least one 1-hour HH:00 slot (for example 09:00) above.',
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final slot in schedule.slots)
                      InputChip(
                        label: Text(slot, style: AppTheme.monoSmall),
                        deleteButtonTooltipMessage: 'Remove slot $slot',
                        onDeleted: () => cubit.removeTimeSlot(slot),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}
