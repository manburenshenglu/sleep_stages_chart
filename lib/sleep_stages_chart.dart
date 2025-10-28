library sleep_stages_chart;

import 'package:flutter/material.dart';
export 'sleep_stages_utils.dart';

/// Unified sleep stage enum.
enum SleepStage { deep, light, rem, awake }

/// Represents a single continuous sleep segment.
class SleepSegment {
  final DateTime start;
  final DateTime end;
  final SleepStage stage;

  const SleepSegment({
    required this.start,
    required this.end,
    required this.stage,
  });
}

/// Type definitions for customization.
typedef SleepStageLabeler = String Function(SleepStage stage);
typedef DurationFormatter = String Function(Duration d);

/// Configurable visual style for the chart.
class SleepStagesStyle {
  final Map<SleepStage, Color> stageColors;
  final Color bandDividerColor;
  final Color verticalTickColor;
  final TextStyle labelTextStyle;
  final double barRadius;
  final double? bandHeight;
  final int verticalTickCount;
  final double barOpacity;
  final double legendSwatchSize;
  final List<SleepStage> stageOrder;

  const SleepStagesStyle({
    this.stageColors = const {
      SleepStage.deep: Color(0xFF2E7D32),
      SleepStage.light: Color(0xFF66BB6A),
      SleepStage.rem: Color(0xFF42A5F5),
      SleepStage.awake: Color(0xFFEF5350),
    },
    this.bandDividerColor = const Color(0xFFBDBDBD),
    this.verticalTickColor = const Color(0xFFE0E0E0),
    this.labelTextStyle =
        const TextStyle(fontSize: 12, color: Color(0xFF616161)),
    this.barRadius = 8.0,
    this.bandHeight,
    this.verticalTickCount = 4,
    this.barOpacity = .85,
    this.legendSwatchSize = 12,
    this.stageOrder = const [
      SleepStage.awake,
      SleepStage.rem,
      SleepStage.light,
      SleepStage.deep
    ],
  });
}

/// Main chart widget.
class SleepStagesChart extends StatelessWidget {
  final DateTime day;
  final List<SleepSegment> segments;
  final double height;
  final bool showStageLabels;
  final bool showVerticalTicks;
  final bool showLegend;
  final SleepStageLabeler? labeler;
  final String Function(DateTime t)? timeLabelerAtTick;
  final SleepStagesStyle style;

  const SleepStagesChart({
    super.key,
    required this.day,
    required this.segments,
    this.height = 240,
    this.showStageLabels = true,
    this.showVerticalTicks = true,
    this.showLegend = true,
    this.labeler,
    this.timeLabelerAtTick,
    this.style = const SleepStagesStyle(),
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showLegend) _Legend(style: style, labeler: labeler),
        SizedBox(
          height: height,
          child: CustomPaint(
            painter: _SleepStagesPainter(
              day: DateTime(day.year, day.month, day.day),
              segments: segments,
              style: style,
              showStageLabels: showStageLabels,
              showVerticalTicks: showVerticalTicks,
              labeler: labeler,
              timeLabelerAtTick: timeLabelerAtTick,
            ),
            size: Size.infinite,
          ),
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  final SleepStagesStyle style;
  final SleepStageLabeler? labeler;

  const _Legend({required this.style, this.labeler});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      children: style.stageOrder
          .map((s) => Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: style.legendSwatchSize,
                  height: style.legendSwatchSize,
                  decoration: BoxDecoration(
                      color: style.stageColors[s],
                      borderRadius: BorderRadius.circular(2)),
                ),
                const SizedBox(width: 6),
                Text(_label(s), style: style.labelTextStyle),
              ]))
          .toList(),
    );
  }

  String _label(SleepStage s) =>
      labeler?.call(s) ??
      switch (s) {
        SleepStage.deep => 'Deep sleep',
        SleepStage.light => 'Light/Core sleep',
        SleepStage.rem => 'REM',
        SleepStage.awake => 'Awake',
      };
}

class _SleepStagesPainter extends CustomPainter {
  final List<SleepSegment> segments;
  final DateTime day;
  final SleepStagesStyle style;
  final bool showStageLabels;
  final bool showVerticalTicks;
  final SleepStageLabeler? labeler;
  final String Function(DateTime t)? timeLabelerAtTick;

  _SleepStagesPainter({
    required this.segments,
    required this.day,
    required this.style,
    required this.showStageLabels,
    required this.showVerticalTicks,
    this.labeler,
    this.timeLabelerAtTick,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final start = day;
    final endOfDay = start.add(const Duration(days: 1));
    final end = segments.isNotEmpty
        ? (segments.map((s) => s.end).reduce((a, b) => a.isAfter(b) ? a : b))
        : endOfDay;
    final totalMs = end.millisecondsSinceEpoch - start.millisecondsSinceEpoch;
    if (totalMs <= 0) return;

    final bandHeight =
        style.bandHeight ?? size.height / style.stageOrder.length;
    final stageToY = <SleepStage, double>{
      for (var i = 0; i < style.stageOrder.length; i++)
        style.stageOrder[i]: i * bandHeight
    };

    // Draw background lines + labels
    for (var i = 0; i < style.stageOrder.length; i++) {
      final y = i * bandHeight;
      final linePaint = Paint()
        ..color = style.bandDividerColor
        ..strokeWidth = 0.5;
      canvas.drawLine(
          Offset(0, y + bandHeight), Offset(size.width, y + bandHeight), linePaint);

      if (showStageLabels) {
        final tp = TextPainter(
          text: TextSpan(
              text: _label(style.stageOrder[i]), style: style.labelTextStyle),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: 80);
        tp.paint(canvas, Offset(0, y + 4));
      }
    }

    // Draw sleep bars
    final paint = Paint();
    final radius = Radius.circular(style.barRadius);
    for (final s in segments) {
      final a = s.start.millisecondsSinceEpoch - start.millisecondsSinceEpoch;
      final b = s.end.millisecondsSinceEpoch - start.millisecondsSinceEpoch;
      final dx = (a / totalMs) * size.width;
      final dw = ((b - a) / totalMs) * size.width;
      final dy = stageToY[s.stage] ?? 0;

      paint.color =
          (style.stageColors[s.stage] ?? Colors.blue).withOpacity(style.barOpacity);
      final rect = Rect.fromLTWH(dx, dy, dw, bandHeight);
      final bar = RRect.fromRectAndCorners(rect,
          topLeft: radius, topRight: radius, bottomLeft: radius, bottomRight: radius);
      canvas.drawRRect(bar, paint);
    }

    // Draw vertical ticks
    if (showVerticalTicks && style.verticalTickCount > 0) {
      final tickPaint = Paint()
        ..color = style.verticalTickColor
        ..strokeWidth = 0.5;

      for (int i = 0; i <= style.verticalTickCount; i++) {
        final dx = (i / style.verticalTickCount) * size.width;
        canvas.drawLine(Offset(dx, 0), Offset(dx, size.height), tickPaint);

        if (i < style.verticalTickCount) {
          final tMs = start.millisecondsSinceEpoch +
              (totalMs / style.verticalTickCount * i).round();
          final t = DateTime.fromMillisecondsSinceEpoch(tMs);
          final text = timeLabelerAtTick?.call(t) ??
              '${t.hour.toString().padLeft(2, '0')}:00';
          final tp = TextPainter(
            text: TextSpan(text: text, style: style.labelTextStyle),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(canvas, Offset(dx + 2, size.height - tp.height));
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SleepStagesPainter old) {
    return old.segments != segments ||
        old.day != day ||
        old.style != style;
  }

  String _label(SleepStage s) =>
      labeler?.call(s) ??
      switch (s) {
        SleepStage.deep => 'Deep sleep',
        SleepStage.light => 'Light/Core sleep',
        SleepStage.rem => 'REM',
        SleepStage.awake => 'Awake',
      };
}
