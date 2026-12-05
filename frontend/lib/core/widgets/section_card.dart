import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final titleContent = Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 10)],
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: textTheme.headlineSmall),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: textTheme.bodySmall),
                  ],
                ],
              ),
            ),
          ],
        );

        if (trailing == null) {
          return titleContent;
        }

        if (constraints.maxWidth < 540) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              titleContent,
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerLeft, child: trailing!),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: titleContent),
            const SizedBox(width: 12),
            Flexible(flex: 0, child: trailing!),
          ],
        );
      },
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.child,
    this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.padding = const EdgeInsets.all(24),
    this.headerSpacing = 16,
    this.showHeaderDivider = false,
  });

  final Widget child;
  final String? title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  final double headerSpacing;
  final bool showHeaderDivider;

  @override
  Widget build(BuildContext context) {
    final header = title == null
        ? null
        : SectionHeader(
            title: title!,
            subtitle: subtitle,
            leading: leading,
            trailing: trailing,
          );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (header != null) ...[
            if (showHeaderDivider)
              Container(
                padding: const EdgeInsets.only(bottom: 12),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppColors.border)),
                ),
                child: header,
              )
            else
              header,
            SizedBox(height: headerSpacing),
          ],
          child,
        ],
      ),
    );
  }
}

typedef SummaryCellData = ({String label, String value, Color? valueColor});

/// Compact Stitch horizontal divided summary strip (`bg-surface border rounded-[6px]`).
class SummaryStrip extends StatelessWidget {
  const SummaryStrip({super.key, required this.cells});

  final List<SummaryCellData> cells;

  @override
  Widget build(BuildContext context) {
    if (cells.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        // Require >=1080px for 6 cells in one row so labels like "Evaluations" +
        // "200000 / 200000" never truncate inside 24px-padded cards at 1366px.
        final wideThreshold = cells.length >= 6 ? 1080.0 : 680.0;
        final isSingleRow = constraints.maxWidth >= wideThreshold;
        final columns = isSingleRow
            ? cells.length
            : (constraints.maxWidth >= 520 ? (cells.length >= 6 ? 3 : 2) : 2);
        final rows = <List<SummaryCellData>>[
          for (var i = 0; i < cells.length; i += columns)
            cells.sublist(
              i,
              (i + columns) > cells.length ? cells.length : (i + columns),
            ),
        ];

        return Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var r = 0; r < rows.length; r++)
                Container(
                  decoration: BoxDecoration(
                    border: r == rows.length - 1
                        ? null
                        : const Border(
                            bottom: BorderSide(color: AppColors.border),
                          ),
                  ),
                  child: Row(
                    children: [
                      for (var c = 0; c < columns; c++)
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              border: c == columns - 1
                                  ? null
                                  : const Border(
                                      right: BorderSide(
                                        color: AppColors.border,
                                      ),
                                    ),
                            ),
                            child: c < rows[r].length
                                ? _SummaryCell(cell: rows[r][c])
                                : const SizedBox.shrink(),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _SummaryCell extends StatelessWidget {
  const _SummaryCell({required this.cell});

  final SummaryCellData cell;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            cell.label,
            style: Theme.of(context).textTheme.labelMedium,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          cell.value,
          style: AppTheme.monoMedium.copyWith(
            fontWeight: FontWeight.w600,
            color: cell.valueColor ?? AppColors.onSurface,
          ),
        ),
      ],
    );
  }
}

/// Compact Stitch pill group toggle (`bg-surface border rounded-[6px] p-1`).
class StitchSegmentedToggle<T> extends StatelessWidget {
  const StitchSegmentedToggle({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final List<({T value, String label})> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Material(
              color: options[i].value == selected
                  ? AppColors.primaryContainer
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
              child: InkWell(
                onTap: () => onSelected(options[i].value),
                borderRadius: BorderRadius.circular(4),
                hoverColor: options[i].value == selected
                    ? AppColors.primaryContainer
                    : AppColors.surfaceVariant,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  child: Text(
                    options[i].label,
                    style: textTheme.labelMedium?.copyWith(
                      color: options[i].value == selected
                          ? AppColors.primary
                          : AppColors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
