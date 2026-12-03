import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

class OptimizationScreen extends StatelessWidget {
  const OptimizationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Algorithm Execution Workspace', style: textTheme.headlineMedium),
        const SizedBox(height: 4),
        Text(
          'Select an optimization mode, configure parameters, and start the solver.',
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
                  'Optimization Engine Foundation',
                  style: textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  'Genetic Algorithm (GA), Memetic Algorithm (MA), and same-seed comparison execution controls will be connected once the backend optimization engine is implemented.',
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
