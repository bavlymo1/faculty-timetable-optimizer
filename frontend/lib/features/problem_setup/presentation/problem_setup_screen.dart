import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

class ProblemSetupScreen extends StatelessWidget {
  const ProblemSetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Scheduling Problem Definition', style: textTheme.headlineMedium),
        const SizedBox(height: 4),
        Text(
          'Define departments, courses, lecturers, classrooms, student groups, teaching hours, and working periods.',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Problem Setup Foundation',
                  style: textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  'Entity management, Course Requirements Matrix input, and JSON scenario import/export will be added in the domain implementation phase.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
