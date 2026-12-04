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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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
          Text(
            label,
            style: baseStyle?.copyWith(color: palette.foreground),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class MetricCard extends StatelessWidget {
  const MetricCard({
    super.key,
    required this.label,
    required this.value,
    this.detail,
    this.tone = StatusTone.neutral,
    this.icon,
    this.monoValue = true,
  });

  final String label;
  final String value;
  final String? detail;
  final StatusTone tone;
  final IconData? icon;
  final bool monoValue;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final palette = statusToneColors(tone);
    final valueColor = tone == StatusTone.neutral
        ? AppColors.onSurface
        : palette.accent;
    final valueStyle = monoValue
        ? AppTheme.monoMedium.copyWith(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            height: 26 / 20,
            color: valueColor,
          )
        : textTheme.headlineMedium?.copyWith(
            color: valueColor,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: textTheme.labelMedium,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (icon != null) ...[
                const SizedBox(width: 8),
                Icon(icon, size: 16, color: palette.accent),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(value, style: valueStyle, overflow: TextOverflow.ellipsis),
          if (detail != null && detail!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              detail!,
              style: textTheme.bodySmall,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}
