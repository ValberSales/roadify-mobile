import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:roadify_app/core/theme/theme_extensions.dart';
import 'package:roadify_app/features/sensores/viewmodel/nivel_bolha_viewmodel.dart';
import 'package:roadify_app/l10n/app_localizations_catalog.dart';

class WaveformSeries {
  final String label;
  final Color color;
  final List<double> values;

  const WaveformSeries({
    required this.label,
    required this.color,
    required this.values,
  });
}

/// Osciloscópio multicanal com janela contínua de 1 minuto renderizado via [CustomPaint].
class LiveWaveformChart extends StatelessWidget {
  final List<WaveformSeries> series;
  final int sampleTick;
  final double minValue;
  final double maxValue;
  final String unitLabel;
  final double height;

  const LiveWaveformChart({
    super.key,
    required this.series,
    required this.sampleTick,
    required this.minValue,
    required this.maxValue,
    required this.unitLabel,
    this.height = 110,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final l10n = AppLocalizations.of(context);

    return Semantics(
      label:
          'Osciloscópio ao vivo (${series.map((s) => s.label).join(', ')})',
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: colors.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (var i = 0; i < series.length; i++)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: series[i].color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          series[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                Text(
                  '${minValue.toStringAsFixed(0)}$unitLabel a +${maxValue.toStringAsFixed(0)}$unitLabel',
                  style: TextStyle(
                    fontSize: 10,
                    color: colors.onSurfaceVariant.withValues(alpha: 0.75),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: height,
              width: double.infinity,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _LiveWaveformPainter(
                      series: series,
                      sampleTick: sampleTick,
                      windowCapacity: NivelBolhaViewModel.maxHistoryPoints,
                      minValue: minValue,
                      maxValue: maxValue,
                      gridColor: colors.outlineVariant.withValues(alpha: 0.45),
                      zeroLineColor: colors.onSurfaceVariant.withValues(
                        alpha: 0.4,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '-60s',
                  style: TextStyle(
                    fontSize: 9.5,
                    color: colors.onSurfaceVariant.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '-30s',
                  style: TextStyle(
                    fontSize: 9.5,
                    color: colors.onSurfaceVariant.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    l10n.text('timeWindow1MinLabel'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant.withValues(alpha: 0.9),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '0s',
                  style: TextStyle(
                    fontSize: 9.5,
                    color: colors.onSurfaceVariant.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveWaveformPainter extends CustomPainter {
  final List<WaveformSeries> series;
  final int sampleTick;
  final int windowCapacity;
  final double minValue;
  final double maxValue;
  final Color gridColor;
  final Color zeroLineColor;

  const _LiveWaveformPainter({
    required this.series,
    required this.sampleTick,
    this.windowCapacity = NivelBolhaViewModel.maxHistoryPoints,
    required this.minValue,
    required this.maxValue,
    required this.gridColor,
    required this.zeroLineColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.8;

    for (final ratio in const [0.2, 0.5, 0.8]) {
      final y = size.height * ratio;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        ratio == 0.5
            ? (Paint()
                ..color = zeroLineColor
                ..strokeWidth = 1.1)
            : gridPaint,
      );
    }

    const verticalDivisions = 6;
    final stepX = size.width / verticalDivisions;
    final samplesPerDivision = math.max(
      1,
      windowCapacity ~/ verticalDivisions,
    );
    final shift =
        (sampleTick % samplesPerDivision) / samplesPerDivision * stepX;
    for (var i = 0; i <= verticalDivisions + 1; i++) {
      final x = (i * stepX) - shift;
      if (x >= 0 && x <= size.width) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
      }
    }

    var effectiveMin = minValue;
    var effectiveMax = maxValue;
    for (final s in series) {
      for (final v in s.values) {
        if (v < effectiveMin) effectiveMin = v - 2.0;
        if (v > effectiveMax) effectiveMax = v + 2.0;
      }
    }
    final range = math.max(1e-3, effectiveMax - effectiveMin);

    double mapY(double value) {
      final normalized = (value - effectiveMin) / range;
      return (size.height - 6) -
          (normalized.clamp(0.0, 1.0) * (size.height - 12));
    }

    for (final s in series) {
      if (s.values.isEmpty) continue;

      final linePaint = Paint()
        ..color = s.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      final path = Path();
      final count = s.values.length;
      final effectiveWindow = math.max(2, math.max(windowCapacity, count));
      Offset lastPoint = Offset.zero;

      for (var i = 0; i < count; i++) {
        final x = count == 1
            ? size.width
            : (i / (effectiveWindow - 1)) * (size.width - 6);
        final y = mapY(s.values[i]);
        final pt = Offset(x, y);
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
        lastPoint = pt;
      }

      canvas.drawPath(path, linePaint);

      final glowPaint = Paint()
        ..color = s.color.withValues(alpha: 0.28)
        ..style = PaintingStyle.fill;
      final dotPaint = Paint()
        ..color = s.color
        ..style = PaintingStyle.fill;

      canvas.drawCircle(lastPoint, 6.0, glowPaint);
      canvas.drawCircle(lastPoint, 3.2, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _LiveWaveformPainter oldDelegate) {
    return oldDelegate.sampleTick != sampleTick ||
        oldDelegate.windowCapacity != windowCapacity ||
        oldDelegate.series != series ||
        oldDelegate.minValue != minValue ||
        oldDelegate.maxValue != maxValue;
  }
}

/// Badge compacto de leitura instantânea por eixo.
class AxisPillBadge extends StatelessWidget {
  final String label;
  final String value;
  final String unit;
  final Color color;

  const AxisPillBadge({
    super.key,
    required this.label,
    required this.value,
    required this.unit,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                  TextSpan(
                    text: '$value $unit',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
