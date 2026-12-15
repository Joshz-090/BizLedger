import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/utils/formatters.dart';

class ChartTrendDatum {
  const ChartTrendDatum({
    required this.label,
    required this.primaryValue,
    this.secondaryValue,
    this.count = 0,
  });

  final String label;
  final Decimal primaryValue;
  final Decimal? secondaryValue;
  final int count;
}

class ChartBreakdownDatum {
  const ChartBreakdownDatum({
    required this.name,
    required this.value,
    this.subtitle,
    this.percentage,
  });

  final String name;
  final Decimal value;
  final String? subtitle;
  final Decimal? percentage;
}

/// Responsive vertical bar / grouped bar chart for trends and period comparisons.
class TrendBarChart extends StatelessWidget {
  const TrendBarChart({
    super.key,
    required this.items,
    required this.currency,
    this.primaryLabel = 'Amount',
    this.secondaryLabel,
    this.primaryColor,
    this.secondaryColor = AppTheme.warningAmber,
    this.height = 170,
  });

  final List<ChartTrendDatum> items;
  final String currency;
  final String primaryLabel;
  final String? secondaryLabel;
  final Color? primaryColor;
  final Color secondaryColor;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pColor = primaryColor ?? theme.colorScheme.primary;
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: Text(
            'No trend points for selected period',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    var maxVal = 0.0;
    for (final item in items) {
      final p = double.tryParse(item.primaryValue.toString()) ?? 0.0;
      if (p > maxVal) maxVal = p;
      if (item.secondaryValue != null) {
        final s = double.tryParse(item.secondaryValue.toString()) ?? 0.0;
        if (s > maxVal) maxVal = s;
      }
    }
    if (maxVal <= 0) maxVal = 1.0;

    final visible = items.length > 14 ? items.sublist(items.length - 14) : items;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (secondaryLabel != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Wrap(
              spacing: 14,
              children: [
                _LegendDot(color: pColor, label: primaryLabel),
                _LegendDot(color: secondaryColor, label: secondaryLabel!),
              ],
            ),
          ),
        SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final item in visible)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Tooltip(
                      message:
                          '${item.label}\n$primaryLabel: ${Formatters.money(item.primaryValue, currency: currency)}'
                          '${secondaryLabel != null && item.secondaryValue != null ? '\n$secondaryLabel: ${Formatters.money(item.secondaryValue!, currency: currency)}' : ''}',
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final maxBarH =
                                    (constraints.maxHeight - 8).clamp(8.0, 140.0);
                                final pVal =
                                    (double.tryParse(item.primaryValue.toString()) ??
                                            0.0)
                                        .clamp(0.0, maxVal);
                                final pH = maxVal == 0
                                    ? 2.0
                                    : ((pVal / maxVal) * maxBarH).clamp(3.0, maxBarH);
                                final sVal = item.secondaryValue == null
                                    ? 0.0
                                    : (double.tryParse(
                                                item.secondaryValue.toString()) ??
                                            0.0)
                                        .clamp(0.0, maxVal);
                                final sH = maxVal == 0
                                    ? 2.0
                                    : ((sVal / maxVal) * maxBarH).clamp(3.0, maxBarH);

                                return Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Flexible(
                                        child: Container(
                                          width: secondaryLabel != null ? 10 : 16,
                                          height: pH,
                                          decoration: BoxDecoration(
                                            color: pColor,
                                            borderRadius: const BorderRadius.vertical(
                                              top: Radius.circular(5),
                                            ),
                                          ),
                                        ),
                                      ),
                                      if (secondaryLabel != null &&
                                          item.secondaryValue != null) ...[
                                        const SizedBox(width: 2),
                                        Flexible(
                                          child: Container(
                                            width: 10,
                                            height: sH,
                                            decoration: BoxDecoration(
                                              color: secondaryColor,
                                              borderRadius:
                                                  const BorderRadius.vertical(
                                                top: Radius.circular(5),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item.label.length > 6
                                ? item.label.substring(item.label.length - 5)
                                : item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

/// Ranked horizontal proportion bars for categories, payment methods, customers, etc.
class BreakdownBarList extends StatelessWidget {
  const BreakdownBarList({
    super.key,
    required this.items,
    required this.currency,
    this.barColor,
    this.emptyMessage = 'No breakdown data in this period',
  });

  final List<ChartBreakdownDatum> items;
  final String currency;
  final Color? barColor;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fill = barColor ?? theme.colorScheme.primary;
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Text(
          emptyMessage,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    var maxVal = 0.0;
    for (final item in items) {
      final v = double.tryParse(item.value.toString()) ?? 0.0;
      if (v > maxVal) maxVal = v;
    }
    if (maxVal <= 0) maxVal = 1.0;

    return Column(
      children: [
        for (final item in items) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      Formatters.money(item.value, currency: currency),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (item.percentage != null) ...[
                      const SizedBox(width: 6),
                      Text(
                        '(${Formatters.decimalPlain(item.percentage!, maxDecimals: 1)}%)',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
                if (item.subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      item.subtitle!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    minHeight: 7,
                    value: ((double.tryParse(item.value.toString()) ?? 0.0) / maxVal)
                        .clamp(0.0, 1.0),
                    backgroundColor:
                        theme.colorScheme.surfaceContainerHighest,
                    color: fill,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
