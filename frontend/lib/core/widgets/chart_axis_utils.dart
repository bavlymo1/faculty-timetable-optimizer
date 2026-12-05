import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';

typedef IntegerYAxisScale = ({
  double maxY,
  double interval,
  double reservedSize,
});

typedef XAxisScale = ({
  double minX,
  double maxX,
  double interval,
  bool isSinglePoint,
});

/// Computes integer-friendly Y-axis bounds and adaptive left label width.
IntegerYAxisScale computeIntegerYAxis(double rawMaxY) {
  final effectiveMax = math.max(1.0, rawMaxY);
  final interval = math.max(1.0, (effectiveMax / 4).ceilToDouble());
  final maxY = interval * 4;
  final digits = maxY.round().toString().length;
  final reservedSize = math.max(32.0, (digits * 8.0) + 14.0);
  return (maxY: maxY, interval: interval, reservedSize: reservedSize);
}

/// Computes non-zero-span X bounds, centering single-point charts symmetrically.
XAxisScale computeXAxisBounds(double rawMinX, double rawMaxX) {
  if ((rawMaxX - rawMinX).abs() < 1e-6) {
    return (
      minX: rawMinX - 1,
      maxX: rawMaxX + 1,
      interval: 1.0,
      isSinglePoint: true,
    );
  }
  final span = rawMaxX - rawMinX;
  final interval = math.max(1.0, (span / 4).ceilToDouble());
  return (
    minX: rawMinX,
    maxX: rawMaxX,
    interval: interval,
    isSinglePoint: false,
  );
}

/// Filters edge-colliding or non-integer X ticks returned by fl_chart.
bool shouldShowXAxisTick({
  required double value,
  required double min,
  required double max,
  required double interval,
  required bool isSinglePoint,
}) {
  if ((value - value.roundToDouble()).abs() > 1e-6) {
    return false;
  }
  if (isSinglePoint) {
    final center = (min + max) / 2;
    return (value - center).abs() < 1e-6;
  }
  if ((value - min).abs() < 1e-6 || (max - value).abs() < 1e-6) {
    return true;
  }
  return (value - min) >= interval * 0.55 && (max - value) >= interval * 0.55;
}

/// Formats integer tick numbers cleanly with compact suffixes for large counts.
String formatCompactTick(num value, {String prefix = ''}) {
  final rounded = value.round();
  if (rounded >= 1000000) {
    final m = rounded / 1000000;
    final formatted = m == m.roundToDouble()
        ? '${m.round()}'
        : m.toStringAsFixed(1);
    return '$prefix${formatted}M';
  }
  if (rounded >= 10000) {
    final k = rounded / 1000;
    final formatted = k == k.roundToDouble()
        ? '${k.round()}'
        : k.toStringAsFixed(1);
    return '$prefix${formatted}k';
  }
  return '$prefix$rounded';
}

/// Downsamples large histories while preserving the first and final samples.
List<FlSpot> decimateSpots(List<FlSpot> spots, {int maxPoints = 160}) {
  if (spots.length <= maxPoints || maxPoints < 3) {
    return spots;
  }
  final step = (spots.length - 1) / (maxPoints - 1);
  return <FlSpot>[
    for (var i = 0; i < maxPoints - 1; i++) spots[(i * step).round()],
    spots.last,
  ];
}
