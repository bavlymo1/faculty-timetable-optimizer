import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum StatusTone { neutral, primary, accent, success, warning, error }

({Color background, Color foreground, Color accent, Color border})
statusToneColors(StatusTone tone) {
  return switch (tone) {
    StatusTone.neutral => (
      background: AppColors.surfaceVariant,
      foreground: AppColors.onSurfaceVariant,
      accent: AppColors.secondary,
      border: AppColors.border,
    ),
    StatusTone.primary => (
      background: AppColors.primaryContainer,
      foreground: AppColors.onPrimaryContainer,
      accent: AppColors.primary,
      border: AppColors.primary.withValues(alpha: 0.2),
    ),
    StatusTone.accent => (
      background: AppColors.accentContainer,
      foreground: AppColors.onAccentContainer,
      accent: AppColors.accent,
      border: AppColors.accent.withValues(alpha: 0.2),
    ),
    StatusTone.success => (
      background: AppColors.successContainer,
      foreground: AppColors.onSuccessContainer,
      accent: AppColors.success,
      border: AppColors.success.withValues(alpha: 0.2),
    ),
    StatusTone.warning => (
      background: AppColors.warningContainer,
      foreground: AppColors.onWarningContainer,
      accent: AppColors.warning,
      border: AppColors.warning.withValues(alpha: 0.25),
    ),
    StatusTone.error => (
      background: AppColors.errorContainer,
      foreground: AppColors.onErrorContainer,
      accent: AppColors.error,
      border: AppColors.error.withValues(alpha: 0.2),
    ),
  };
}

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    this.tone = StatusTone.neutral,
    this.showDot = true,
    this.icon,
    this.mono = true,
  });

  final String label;
  final StatusTone tone;
  final bool showDot;
  final IconData? icon;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final palette = statusToneColors(tone);
    final baseStyle = mono
        ? AppTheme.monoSmall
        : Theme.of(context).textTheme.labelMedium;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: palette.accent),
            const SizedBox(width: 6),
          ] else if (showDot) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: palette.accent,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              style: baseStyle?.copyWith(color: palette.foreground),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
