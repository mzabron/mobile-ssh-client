import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

class ChartSeries {
  const ChartSeries(this.label, this.color, this.values);

  final String label;
  final Color color;
  final List<double?> values;
}

const _tickStyle = TextStyle(
  fontFamily: 'JetBrainsMono',
  fontSize: 10,
  color: AppColors.textSecondary,
);

class TimeSeriesChart extends StatefulWidget {
  const TimeSeriesChart({
    super.key,
    required this.times,
    required this.series,
    required this.window,
    required this.format,
    required this.semanticLabel,
    this.maxY,
    this.threshold,
    this.height = 120,
    this.maxGap = const Duration(seconds: 90),
    this.binaryUnits = false,
  });

  final List<DateTime> times;
  final List<ChartSeries> series;
  final Duration window;
  final String Function(double) format;
  final String semanticLabel;
  final double? maxY;
  final double? threshold;
  final double height;
  final Duration maxGap;
  final bool binaryUnits;

  @override
  State<TimeSeriesChart> createState() => _TimeSeriesChartState();
}

class _TimeSeriesChartState extends State<TimeSeriesChart> {
  int? _selected;

  DateTime get _end => widget.times.last;

  double get _gutter {
    var widest = 0.0;
    for (final v in [0.0, _maxY / 2, _maxY]) {
      final painter = TextPainter(
        text: TextSpan(text: widget.format(v), style: _tickStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      widest = math.max(widest, painter.width);
    }
    return widest + 8;
  }

  double _x(DateTime t, double width) {
    final age =
        _end.difference(t).inMilliseconds / widget.window.inMilliseconds;
    return _gutter + (width - _gutter) * (1 - age).clamp(0.0, 1.0);
  }

  void _select(Offset local, double width) {
    var best = 0;
    var bestDistance = double.infinity;
    for (var i = 0; i < widget.times.length; i++) {
      final hasValue = widget.series.any((s) => s.values[i] != null);
      if (!hasValue) continue;
      final d = (_x(widget.times[i], width) - local.dx).abs();
      if (d < bestDistance) {
        bestDistance = d;
        best = i;
      }
    }
    if (bestDistance.isFinite && best != _selected) {
      setState(() => _selected = best);
    }
  }

  void _clear() {
    if (_selected != null) setState(() => _selected = null);
  }

  double get _maxY {
    if (widget.maxY != null) return widget.maxY!;
    var max = 0.0;
    for (final s in widget.series) {
      for (final v in s.values) {
        if (v != null && v > max) max = v;
      }
    }
    return _niceCeil(max * 1.15, binary: widget.binaryUnits);
  }

  @override
  Widget build(BuildContext context) {
    final hasData = widget.times.length >= 2;
    return Semantics(
      label: widget.semanticLabel,
      child: Column(
        children: [
          SizedBox(
            height: widget.height,
            child: !hasData
                ? const Center(
                    child: Text('Collecting data…', style: AppText.caption))
                : LayoutBuilder(builder: (context, box) {
                    final width = box.maxWidth;
                    return MouseRegion(
                      onHover: (e) => _select(e.localPosition, width),
                      onExit: (_) => _clear(),
                      child: Listener(
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: (e) => _select(e.localPosition, width),
                        onPointerUp: (_) => _clear(),
                        onPointerCancel: (_) => _clear(),
                        child: GestureDetector(
                          onHorizontalDragStart: (d) =>
                              _select(d.localPosition, width),
                          onHorizontalDragUpdate: (d) =>
                              _select(d.localPosition, width),
                          onHorizontalDragEnd: (_) => _clear(),
                          onHorizontalDragCancel: _clear,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fill(
                                child: CustomPaint(
                                  painter: _ChartPainter(
                                    times: widget.times,
                                    end: _end,
                                    gutter: _gutter,
                                    series: widget.series,
                                    window: widget.window,
                                    maxY: _maxY,
                                    threshold: widget.threshold,
                                    format: widget.format,
                                    selected: _selected,
                                    maxGap: widget.maxGap,
                                  ),
                                ),
                              ),
                              if (_selected != null) _tooltip(width),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: EdgeInsets.only(left: _gutter),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('−15m', style: _tickStyle),
                Text('−10m', style: _tickStyle),
                Text('−5m', style: _tickStyle),
                Text('now', style: _tickStyle),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tooltip(double width) {
    final i = _selected!;
    const tooltipWidth = 132.0;
    final x = _x(widget.times[i], width);
    final left =
        (x + 10 + tooltipWidth > width) ? x - 10 - tooltipWidth : x + 10;
    return Positioned(
      left: left.clamp(0.0, math.max(0.0, width - tooltipWidth)),
      top: 0,
      width: tooltipWidth,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.surfaceRaised,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final s in widget.series)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Row(
                    children: [
                      Container(width: 10, height: 2, color: s.color),
                      const SizedBox(width: 6),
                      Text(
                        s.values[i] == null ? '–' : widget.format(s.values[i]!),
                        style: AppText.mono12.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (widget.series.length > 1) ...[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(s.label,
                              style: AppText.small
                                  .copyWith(color: AppColors.textSecondary),
                              overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ],
                  ),
                ),
              Text(_ago(_end.difference(widget.times[i])), style: _tickStyle),
            ],
          ),
        ),
      ),
    );
  }

  static String _ago(Duration d) {
    if (d.inSeconds < 5) return 'now';
    if (d.inMinutes == 0) return '${d.inSeconds}s ago';
    final s = d.inSeconds % 60;
    return s == 0 ? '${d.inMinutes}m ago' : '${d.inMinutes}m ${s}s ago';
  }
}

double _niceCeil(double v, {bool binary = false}) {
  if (v <= 0) return 1;
  if (binary) {
    var scale = 1.0;
    while (v / scale >= 1024) {
      scale *= 1024;
    }
    return _niceCeil(v / scale) * scale;
  }
  final magnitude = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
  for (final step in [1.0, 2.0, 2.5, 5.0, 10.0]) {
    if (step * magnitude >= v) return step * magnitude;
  }
  return 10 * magnitude;
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.times,
    required this.end,
    required this.gutter,
    required this.series,
    required this.window,
    required this.maxY,
    required this.threshold,
    required this.format,
    required this.selected,
    required this.maxGap,
  });

  final List<DateTime> times;
  final DateTime end;
  final double gutter;
  final List<ChartSeries> series;
  final Duration window;
  final double maxY;
  final double? threshold;
  final String Function(double) format;
  final int? selected;
  final Duration maxGap;

  static const _topPad = 14.0;

  @override
  void paint(Canvas canvas, Size size) {
    double x(DateTime t) {
      final age = end.difference(t).inMilliseconds / window.inMilliseconds;
      return gutter + (size.width - gutter) * (1 - age).clamp(0.0, 1.0);
    }

    final plotHeight = size.height - _topPad;
    double y(double v) =>
        _topPad + plotHeight * (1 - (v / maxY).clamp(0.0, 1.0));

    _paintGrid(canvas, size, y);
    if (threshold != null && threshold! <= maxY) {
      _paintThreshold(canvas, size, y(threshold!));
    }

    for (final s in series) {
      _paintLine(canvas, size, s, x, y, wash: series.length == 1);
    }
    _paintTickLabels(canvas, y);

    if (selected != null) {
      final sx = x(times[selected!]);
      canvas.drawLine(
        Offset(sx, _topPad),
        Offset(sx, size.height),
        Paint()
          ..color = AppColors.textSecondary
          ..strokeWidth = 1,
      );
      for (final s in series) {
        final v = s.values[selected!];
        if (v != null) _dot(canvas, Offset(sx, y(v)), s.color);
      }
    }
  }

  void _paintGrid(Canvas canvas, Size size, double Function(double) y) {
    final grid = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1;
    for (final v in [0.0, maxY / 2, maxY]) {
      final gy = y(v).roundToDouble() + 0.5;
      canvas.drawLine(Offset(gutter, gy), Offset(size.width, gy), grid);
    }
  }

  void _paintTickLabels(Canvas canvas, double Function(double) y) {
    for (final v in [0.0, maxY / 2, maxY]) {
      final painter = _layout(format(v));
      painter.paint(canvas, Offset(0, y(v) - painter.height / 2));
    }
  }

  void _paintThreshold(Canvas canvas, Size size, double ty) {
    canvas.drawLine(
      Offset(gutter, ty),
      Offset(size.width, ty),
      Paint()
        ..color = AppColors.warn.withValues(alpha: 0.7)
        ..strokeWidth = 1,
    );
  }

  void _paintLine(
    Canvas canvas,
    Size size,
    ChartSeries s,
    double Function(DateTime) x,
    double Function(double) y, {
    required bool wash,
  }) {
    final segments = <List<Offset>>[];
    var current = <Offset>[];
    DateTime? lastTime;
    for (var i = 0; i < times.length; i++) {
      final v = s.values[i];
      final gap = lastTime != null && times[i].difference(lastTime) > maxGap;
      if (v == null || gap) {
        if (current.isNotEmpty) segments.add(current);
        current = [];
      }
      if (v != null) {
        current.add(Offset(x(times[i]), y(v)));
        lastTime = times[i];
      }
    }
    if (current.isNotEmpty) segments.add(current);

    final stroke = Paint()
      ..color = s.color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    for (final points in segments) {
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (final p in points.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      if (wash && points.length > 1) {
        final area = Path.from(path)
          ..lineTo(points.last.dx, size.height)
          ..lineTo(points.first.dx, size.height)
          ..close();
        canvas.drawPath(area, Paint()..color = s.color.withValues(alpha: 0.1));
      }
      canvas.drawPath(path, stroke);
    }
    if (selected == null && segments.isNotEmpty) {
      _dot(canvas, segments.last.last, s.color);
    }
  }

  void _dot(Canvas canvas, Offset c, Color color) {
    canvas.drawCircle(c, 6, Paint()..color = AppColors.bg);
    canvas.drawCircle(c, 4, Paint()..color = color);
  }

  TextPainter _layout(String text) => TextPainter(
        text: TextSpan(text: text, style: _tickStyle),
        textDirection: TextDirection.ltr,
      )..layout();

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.times != times ||
      old.series != series ||
      old.selected != selected ||
      old.threshold != threshold ||
      old.maxY != maxY;
}

class ChartLegend extends StatelessWidget {
  const ChartLegend({super.key, required this.entries});

  final List<(Color, String, String)> entries;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 16,
      runSpacing: 4,
      children: [
        for (final (color, label, value) in entries)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 12, height: 2, color: color),
              const SizedBox(width: 6),
              Text(label,
                  style:
                      AppText.small.copyWith(color: AppColors.textSecondary)),
              const SizedBox(width: 6),
              Text(value,
                  style: AppText.mono11.copyWith(color: AppColors.textPrimary)),
            ],
          ),
      ],
    );
  }
}

class RankedBarItem {
  const RankedBarItem(this.label, this.value, this.valueLabel, this.trailing);

  final String label;
  final double value;
  final String valueLabel;
  final String trailing;
}

class RankedBars extends StatelessWidget {
  const RankedBars({
    super.key,
    required this.items,
    required this.max,
    required this.valueHeader,
    required this.trailingHeader,
  });

  final List<RankedBarItem> items;
  final double max;
  final String valueHeader;
  final String trailingHeader;

  static const _header = TextStyle(
    fontFamily: 'Inter',
    fontSize: 11,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  @override
  Widget build(BuildContext context) {
    final sorted = [...items]..sort((a, b) => b.value.compareTo(a.value));
    Widget row(Widget name, Widget bar, Widget trailing, double vertical) =>
        Container(
          padding: EdgeInsets.symmetric(vertical: vertical),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: Row(
            children: [
              Expanded(flex: 4, child: name),
              const SizedBox(width: 12),
              Expanded(flex: 5, child: bar),
              SizedBox(width: 52, child: trailing),
            ],
          ),
        );

    return Column(
      children: [
        row(
          const Text('Command', style: _header),
          Text(valueHeader, style: _header),
          Text(trailingHeader, style: _header, textAlign: TextAlign.right),
          6,
        ),
        for (final item in sorted)
          row(
            Text(item.label,
                style: AppText.mono12.copyWith(color: AppColors.textPrimary),
                overflow: TextOverflow.ellipsis),
            LayoutBuilder(builder: (context, box) {
              const labelWidth = 44.0;
              final track = math.max(0.0, box.maxWidth - labelWidth);
              final fraction =
                  max <= 0 ? 0.0 : (item.value / max).clamp(0.0, 1.0);
              return Row(
                children: [
                  Container(
                    width: math.max(2.0, track * fraction),
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AppColors.textPrimary,
                      borderRadius:
                          BorderRadius.horizontal(right: Radius.circular(4)),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(item.valueLabel, style: AppText.mono11),
                ],
              );
            }),
            Text(item.trailing,
                style: AppText.mono12, textAlign: TextAlign.right),
            11,
          ),
      ],
    );
  }
}
