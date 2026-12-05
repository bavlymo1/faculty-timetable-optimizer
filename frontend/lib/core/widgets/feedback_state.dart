import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'status_badge.dart';

class FeedbackBanner extends StatelessWidget {
  const FeedbackBanner({
    super.key,
    required this.message,
    this.title,
    this.tone = StatusTone.neutral,
    this.icon,
    this.action,
    this.onDismiss,
  });

  final String? title;
  final String message;
  final StatusTone tone;
  final IconData? icon;
  final Widget? action;
  final VoidCallback? onDismiss;

  IconData _defaultIcon() {
    return switch (tone) {
      StatusTone.neutral => Icons.info_outline,
      StatusTone.primary => Icons.info_outline,
      StatusTone.accent => Icons.lightbulb_outline,
      StatusTone.success => Icons.check_circle_outline,
      StatusTone.warning => Icons.warning_amber_rounded,
      StatusTone.error => Icons.error_outline,
    };
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final palette = statusToneColors(tone);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: palette.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stackAction =
              action != null &&
              constraints.hasBoundedWidth &&
              constraints.maxWidth < 460;

          final textColumn = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (title != null && title!.isNotEmpty) ...[
                Text(
                  title!,
                  style: textTheme.titleSmall?.copyWith(
                    color: palette.foreground,
                  ),
                ),
                const SizedBox(height: 2),
              ],
              Text(
                message,
                style: textTheme.bodySmall?.copyWith(color: palette.foreground),
              ),
              if (stackAction) ...[
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerLeft, child: action!),
              ],
            ],
          );

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  icon ?? _defaultIcon(),
                  size: 18,
                  color: palette.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: textColumn),
              if (action != null && !stackAction) ...[
                const SizedBox(width: 12),
                action!,
              ],
              if (onDismiss != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  onPressed: onDismiss,
                  tooltip: 'Dismiss',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close, size: 16, color: palette.foreground),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class EmptyStatePanel extends StatelessWidget {
  const EmptyStatePanel({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.action,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.surfaceVariant,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: Icon(icon, size: 22, color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Text(
              description,
              style: textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}
