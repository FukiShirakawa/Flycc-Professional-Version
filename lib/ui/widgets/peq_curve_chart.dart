import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../protocol/peq_engine.dart';

/// Interactive 20 Hz – 20 kHz logarithmic Parametric EQ frequency response chart.
/// Supports dragging band nodes directly on the canvas to adjust Frequency (X) and Gain (Y).
class PeqCurveChart extends StatelessWidget {
  final List<EqBand> bands;
  final int selectedIndex;
  final double headroomDb;
  final void Function(int index) onSelectBand;
  final void Function(int index, double newFreq, double newGain) onDragBand;

  const PeqCurveChart({
    super.key,
    required this.bands,
    required this.selectedIndex,
    required this.headroomDb,
    required this.onSelectBand,
    required this.onDragBand,
  });

  static const double minFreq = 20.0;
  static const double maxFreq = 20000.0;
  static const double maxAbsDb = 14.0;

  static double freqToNormX(double freq) {
    final clamped = freq.clamp(minFreq, maxFreq);
    return math.log(clamped / minFreq) / math.log(maxFreq / minFreq);
  }

  static double normXToFreq(double normX) {
    final clamped = normX.clamp(0.0, 1.0);
    return minFreq * math.pow(maxFreq / minFreq, clamped);
  }

  static double dbToNormY(double db) {
    final clamped = db.clamp(-maxAbsDb, maxAbsDb);
    return 0.5 - (clamped / (2.0 * maxAbsDb));
  }

  static double normYToDb(double normY) {
    final clamped = normY.clamp(0.0, 1.0);
    return ((0.5 - clamped) * 2.0 * maxAbsDb).clamp(-12.0, 12.0);
  }

  void _handleTouch(Offset localPos, Size size, {required bool isStart}) {
    const padLeft = 36.0;
    const padRight = 14.0;
    const padTop = 14.0;
    const padBottom = 26.0;
    final plotW = math.max(1.0, size.width - padLeft - padRight);
    final plotH = math.max(1.0, size.height - padTop - padBottom);

    int target = selectedIndex;
    if (isStart) {
      double bestDist = 36.0;
      for (int i = 0; i < bands.length; i++) {
        final bx = padLeft + freqToNormX(bands[i].freq) * plotW;
        final by = padTop + dbToNormY(bands[i].gain) * plotH;
        final d = (Offset(bx, by) - localPos).distance;
        if (d < bestDist) {
          bestDist = d;
          target = i;
        }
      }
      onSelectBand(target);
    }

    final nx = (localPos.dx - padLeft) / plotW;
    final ny = (localPos.dy - padTop) / plotH;
    final newFreq = normXToFreq(nx).roundToDouble().clamp(20.0, 20000.0);
    final newGain = ((normYToDb(ny) * 10).round() / 10.0).clamp(-12.0, 12.0);
    onDragBand(target, newFreq, newGain);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        return GestureDetector(
          onPanStart: (d) => _handleTouch(d.localPosition, size, isStart: true),
          onPanUpdate: (d) => _handleTouch(d.localPosition, size, isStart: false),
          onTapDown: (d) => _handleTouch(d.localPosition, size, isStart: true),
          child: CustomPaint(
            size: size,
            painter: _PeqChartPainter(
              bands: bands,
              selectedIndex: selectedIndex,
              headroomDb: headroomDb,
            ),
          ),
        );
      },
    );
  }
}

class _PeqChartPainter extends CustomPainter {
  final List<EqBand> bands;
  final int selectedIndex;
  final double headroomDb;

  _PeqChartPainter({
    required this.bands,
    required this.selectedIndex,
    required this.headroomDb,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const padLeft = 36.0;
    const padRight = 14.0;
    const padTop = 14.0;
    const padBottom = 26.0;
    final plotRect = Rect.fromLTWH(
      padLeft,
      padTop,
      math.max(1.0, size.width - padLeft - padRight),
      math.max(1.0, size.height - padTop - padBottom),
    );

    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF131A26), Color(0xFF0C1018)],
      ).createShader(Offset.zero & size);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(16)),
      bgPaint,
    );

    final gridPaint = Paint()
      ..color = const Color(0xFF232E42)
      ..strokeWidth = 0.8;

    final zeroPaint = Paint()
      ..color = const Color(0xFF3E5275)
      ..strokeWidth = 1.2;

    const textStyle = TextStyle(
      color: Color(0xFF7C8CA8),
      fontSize: 10,
      fontFeatures: [FontFeature.tabularFigures()],
    );

    // Horizontal dB grid lines (-12, -6, 0, +6, +12)
    for (final db in const [-12.0, -6.0, 0.0, 6.0, 12.0]) {
      final y = plotRect.top + PeqCurveChart.dbToNormY(db) * plotRect.height;
      canvas.drawLine(
        Offset(plotRect.left, y),
        Offset(plotRect.right, y),
        db == 0 ? zeroPaint : gridPaint,
      );
      final label = db > 0 ? '+${db.toInt()}' : '${db.toInt()}';
      final tp = TextPainter(
        text: TextSpan(text: label, style: textStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(plotRect.left - tp.width - 6, y - tp.height / 2));
    }

    // Vertical logarithmic frequency markers
    const freqTicks = [
      (hz: 32.0, label: '32'),
      (hz: 64.0, label: '64'),
      (hz: 125.0, label: '125'),
      (hz: 250.0, label: '250'),
      (hz: 500.0, label: '500'),
      (hz: 1000.0, label: '1k'),
      (hz: 2000.0, label: '2k'),
      (hz: 4000.0, label: '4k'),
      (hz: 8000.0, label: '8k'),
      (hz: 16000.0, label: '16k'),
    ];
    for (final tick in freqTicks) {
      final x = plotRect.left + PeqCurveChart.freqToNormX(tick.hz) * plotRect.width;
      canvas.drawLine(Offset(x, plotRect.top), Offset(x, plotRect.bottom), gridPaint);
      final tp = TextPainter(
        text: TextSpan(text: tick.label, style: textStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x - tp.width / 2, plotRect.bottom + 6));
    }

    // Sample 180 log-spaced points for smooth curve
    const sampleCount = 180;
    final sampleFreqs = List<double>.generate(
      sampleCount,
      (i) => PeqCurveChart.normXToFreq(i / (sampleCount - 1)),
    );

    // Draw selected individual band response highlight
    if (selectedIndex >= 0 && selectedIndex < bands.length && bands[selectedIndex].enabled) {
      final singleCurve = computeFrequencyResponse([bands[selectedIndex]], sampleFreqs);
      final singlePath = Path();
      final zeroY = plotRect.top + PeqCurveChart.dbToNormY(0) * plotRect.height;
      singlePath.moveTo(plotRect.left, zeroY);
      for (int i = 0; i < sampleCount; i++) {
        final x = plotRect.left + (i / (sampleCount - 1)) * plotRect.width;
        final y = plotRect.top + PeqCurveChart.dbToNormY(singleCurve[i]) * plotRect.height;
        singlePath.lineTo(x, y);
      }
      singlePath.lineTo(plotRect.right, zeroY);
      singlePath.close();
      canvas.drawPath(
        singlePath,
        Paint()..color = const Color(0xFF38BDF8).withValues(alpha: 0.14),
      );
    }

    // Draw combined 10-band response curve
    final combinedDb = computeFrequencyResponse(bands, sampleFreqs);
    final curvePath = Path();
    final fillPath = Path();
    final zeroY = plotRect.top + PeqCurveChart.dbToNormY(0) * plotRect.height;
    fillPath.moveTo(plotRect.left, zeroY);

    for (int i = 0; i < sampleCount; i++) {
      final x = plotRect.left + (i / (sampleCount - 1)) * plotRect.width;
      final y = plotRect.top + PeqCurveChart.dbToNormY(combinedDb[i]) * plotRect.height;
      if (i == 0) {
        curvePath.moveTo(x, y);
      } else {
        curvePath.lineTo(x, y);
      }
      fillPath.lineTo(x, y);
    }
    fillPath.lineTo(plotRect.right, zeroY);
    fillPath.close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF22D3EE).withValues(alpha: 0.28),
            const Color(0xFF6366F1).withValues(alpha: 0.05),
            const Color(0xFFF43F5E).withValues(alpha: 0.20),
          ],
        ).createShader(plotRect),
    );

    canvas.drawPath(
      curvePath,
      Paint()
        ..color = const Color(0xFF38BDF8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    // Draw interactive control handles for each band
    for (int i = 0; i < bands.length; i++) {
      final b = bands[i];
      final x = plotRect.left + PeqCurveChart.freqToNormX(b.freq) * plotRect.width;
      final y = plotRect.top + PeqCurveChart.dbToNormY(b.gain) * plotRect.height;
      final isSelected = i == selectedIndex;

      if (isSelected) {
        canvas.drawCircle(
          Offset(x, y),
          13,
          Paint()..color = const Color(0xFF38BDF8).withValues(alpha: 0.25),
        );
      }
      canvas.drawCircle(
        Offset(x, y),
        isSelected ? 7.5 : 5.5,
        Paint()
          ..color = !b.enabled
              ? const Color(0xFF475569)
              : (isSelected ? const Color(0xFF22D3EE) : const Color(0xFF1E293B)),
      );
      canvas.drawCircle(
        Offset(x, y),
        isSelected ? 7.5 : 5.5,
        Paint()
          ..color = !b.enabled
              ? const Color(0xFF64748B)
              : (isSelected ? Colors.white : const Color(0xFF38BDF8))
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSelected ? 2.0 : 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PeqChartPainter oldDelegate) {
    return oldDelegate.bands != bands ||
        oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.headroomDb != headroomDb;
  }
}
