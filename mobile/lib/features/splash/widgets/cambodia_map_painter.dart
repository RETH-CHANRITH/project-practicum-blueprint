import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/cambodia_map_data.dart';

/// Paints a high-detail cartographic Cambodia map using real OSM national,
/// coastal island, and 25-province boundaries, Natural Earth Tonlé Sap Lake,
/// Mekong/Bassac rivers, radial network arcs, GPS pins, and major city labels.
class CambodiaMapRenderer {
  CambodiaMapRenderer._();

  // Harmonious topographic relief tones across Cambodia's provinces.
  static const Map<String, Color> _provinceTerrain = {
    'Koh Kong': Color(0xFF0C5F5B),
    'Pursat': Color(0xFF0E6860),
    'Mondulkiri': Color(0xFF0C6358),
    'Ratanakiri Province': Color(0xFF0D685B),
    'Preah Vihear': Color(0xFF0E6C5F),
    'Stung Treng': Color(0xFF0D695E),
    'Kratie': Color(0xFF107264),
    'Kampong Speu': Color(0xFF0F6B5F),
    'Kampot': Color(0xFF0F7266),
    'Preah Sihanouk': Color(0xFF117A6D),
    'Kep': Color(0xFF148577),
    'Oddar Meanchey': Color(0xFF0F6F62),
    'Bantey Meanchey': Color(0xFF117667),
    'Battambang': Color(0xFF137C6C),
    'Pailin': Color(0xFF0E655A),
    'Siem Reap': Color(0xFF127D6D),
    'Kampong Thom': Color(0xFF117768),
    'Kampong Chhnang': Color(0xFF137F6F),
    'Kampong Cham': Color(0xFF138472),
    'Tbong Khmum': Color(0xFF117B6B),
    'Kandal': Color(0xFF158774),
    'Phnom Penh': Color(0xFF17927D),
    'Prey Veng': Color(0xFF13806F),
    'Svay Rieng': Color(0xFF117968),
    'Takeo': Color(0xFF127C6B),
  };

  static const Set<String> _labeledHubs = {
    'Phnom Penh',
    'Siem Reap',
    'Battambang',
    'Sihanoukville',
  };

  static void paint({
    required Canvas canvas,
    required Size size,
    required double mapOpacity,
    required double mapScale,
    required double provinceReveal,
    required double arcsProgress,
    required double pinsProgress,
    required double pulseClock,
  }) {
    if (mapOpacity <= 0.01) return;

    final center = Offset(size.width / 2, size.height / 2);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(mapScale);
    canvas.translate(-center.dx, -center.dy);

    final mainlandPath = CambodiaMapData.getMainlandPath(size);
    final islandPaths = CambodiaMapData.getIslandPaths(size);
    final provincePaths = CambodiaMapData.getProvincePaths(size);
    final tonleSapPath = CambodiaMapData.getTonleSapPath(size);
    final mekongPath = CambodiaMapData.getMekongPath(size);
    final bassacPath = CambodiaMapData.getBassacPath(size);
    final rect = Offset.zero & size;

    // 1. Soft atmospheric drop shadow + coastal aura under Cambodia.
    canvas.drawPath(
      mainlandPath.shift(const Offset(0, 4)),
      Paint()
        ..color = const Color(0xFF020C1B).withValues(alpha: 0.65 * mapOpacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    canvas.drawPath(
      mainlandPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5
        ..color = const Color(0xFF14B8A6).withValues(alpha: 0.22 * mapOpacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );

    // 2. Render each of the 25 real provinces + subtle inner borders.
    final provinceBorderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.62
      ..color = const Color(0xFF99F6E4)
          .withValues(alpha: (0.24 + 0.14 * provinceReveal) * mapOpacity);

    for (final entry in provincePaths.entries) {
      final baseColor =
          _provinceTerrain[entry.key] ?? const Color(0xFF0F766E);
      canvas.drawPath(
        entry.value,
        Paint()..color = baseColor.withValues(alpha: 0.96 * mapOpacity),
      );
      canvas.drawPath(entry.value, provinceBorderPaint);
    }

    // Coastal islands (Koh Kong, Koh Rong, Koh Rong Sanloem, etc.).
    final islandFill = Paint()
      ..color = const Color(0xFF117A6D).withValues(alpha: 0.96 * mapOpacity);
    final islandStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..color = const Color(0xFF99F6E4).withValues(alpha: 0.85 * mapOpacity);
    for (final island in islandPaths) {
      canvas.drawPath(island, islandFill);
      canvas.drawPath(island, islandStroke);
    }

    // 3. Clip inside Cambodia mainland for relief sheen, Tonlé Sap & Mekong.
    canvas.save();
    canvas.clipPath(mainlandPath);

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF6EE7B7).withValues(alpha: 0.10 * mapOpacity),
            Colors.transparent,
            const Color(0xFF021627).withValues(alpha: 0.24 * mapOpacity),
          ],
        ).createShader(rect),
    );

    // Natural Earth Tonlé Sap Great Lake.
    canvas.drawPath(
      tonleSapPath,
      Paint()..color = const Color(0xFF0B3D6B).withValues(alpha: 0.95 * mapOpacity),
    );
    canvas.drawPath(
      tonleSapPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85
        ..color = const Color(0xFF7DD3FC).withValues(alpha: 0.62 * mapOpacity),
    );

    // Mekong & Bassac rivers.
    canvas.drawPath(
      mekongPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.4
        ..color = const Color(0xFF38BDF8).withValues(alpha: 0.62 * mapOpacity),
    );
    canvas.drawPath(
      bassacPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.1
        ..color = const Color(0xFF38BDF8).withValues(alpha: 0.52 * mapOpacity),
    );

    canvas.restore();

    // 4. Crisp outer national border.
    canvas.drawPath(
      mainlandPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 1.35
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFFBAE6FD).withValues(alpha: 0.88 * mapOpacity),
            const Color(0xFF5EEAD4).withValues(alpha: 0.85 * mapOpacity),
          ],
        ).createShader(rect),
    );

    // 5. Job-matching arcs radiating across Cambodia from Phnom Penh.
    final pins = CambodiaMapData.pins;
    final hubOrigin = _scale(pins.first.normalizedPoint, size);

    if (arcsProgress > 0.01) {
      for (int i = 1; i < pins.length; i++) {
        final target = _scale(pins[i].normalizedPoint, size);
        final arcDelay = pins[i].delayFactor * 0.42;
        final localT =
            ((arcsProgress - arcDelay) / (1.0 - arcDelay)).clamp(0.0, 1.0);
        if (localT <= 0.01) continue;

        final arcPath = _buildArcPath(hubOrigin, target);
        for (final metric in arcPath.computeMetrics()) {
          final partial = metric.extractPath(0.0, metric.length * localT);
          canvas.drawPath(
            partial,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = 1.05
              ..color = const Color(0xFF99F6E4)
                  .withValues(alpha: 0.44 * mapOpacity * localT),
          );
        }
      }
    }

    // 6. Real GPS location pins + subtle hub labels.
    if (pinsProgress > 0.01) {
      for (int i = pins.length - 1; i >= 0; i--) {
        final pin = pins[i];
        final start = pin.delayFactor * 0.52;
        final rawT = ((pinsProgress - start) / 0.40).clamp(0.0, 1.0);
        if (rawT <= 0.01) continue;

        final bounceScale = Curves.easeOutBack.transform(rawT);
        final pinOpacity = (rawT * 2.2).clamp(0.0, 1.0) * mapOpacity;
        final pos = _scale(pin.normalizedPoint, size);

        final wavePhase =
            ((pulseClock * 1.3 - pin.delayFactor * 0.6) % 1.0 + 1.0) % 1.0;
        final waveRadius =
            (pin.isPrimary ? 19.0 : 12.0) * (0.4 + 0.9 * wavePhase);
        final waveAlpha =
            ((1.0 - wavePhase) * 0.52 * pinOpacity).clamp(0.0, 1.0);

        canvas.drawCircle(
          pos,
          waveRadius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = pin.isPrimary ? 1.55 : 1.1
            ..color = (pin.isPrimary
                    ? const Color(0xFFFDE68A)
                    : const Color(0xFFA7F3D0))
                .withValues(alpha: waveAlpha),
        );

        _drawTeardropPin(
          canvas: canvas,
          tip: pos,
          scale: bounceScale,
          opacity: pinOpacity,
          isPrimary: pin.isPrimary,
        );

        if (_labeledHubs.contains(pin.name) && rawT > 0.55) {
          final labelAlpha =
              (((rawT - 0.55) / 0.45).clamp(0.0, 1.0) * pinOpacity);
          _drawCityLabel(canvas, pos, pin.name, pin.isPrimary, labelAlpha);
        }
      }
    }

    canvas.restore();
  }

  static void _drawCityLabel(
    Canvas canvas,
    Offset pos,
    String label,
    bool isPrimary,
    double alpha,
  ) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontSize: isPrimary ? 9.4 : 7.8,
          fontWeight: isPrimary ? FontWeight.w700 : FontWeight.w600,
          color: (isPrimary
                  ? const Color(0xFFFEF3C7)
                  : const Color(0xFFE2FBF5))
              .withValues(alpha: alpha),
          letterSpacing: 0.1,
          shadows: [
            Shadow(
              color: const Color(0xFF020C1B).withValues(alpha: 0.90 * alpha),
              blurRadius: 4,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final offset = label == 'Battambang'
        ? Offset(pos.dx - textPainter.width - 7, pos.dy - 9)
        : label == 'Sihanoukville'
            ? Offset(pos.dx - textPainter.width * 0.5, pos.dy + 4)
            : Offset(pos.dx + 7, pos.dy - 10);

    textPainter.paint(canvas, offset);
  }

  static Path _buildArcPath(Offset from, Offset to) {
    final mid = Offset((from.dx + to.dx) / 2, (from.dy + to.dy) / 2);
    final dist = (to - from).distance;
    final control = Offset(mid.dx, mid.dy - math.max(9.0, dist * 0.22));
    return Path()
      ..moveTo(from.dx, from.dy)
      ..quadraticBezierTo(control.dx, control.dy, to.dx, to.dy);
  }

  static void _drawTeardropPin({
    required Canvas canvas,
    required Offset tip,
    required double scale,
    required double opacity,
    required bool isPrimary,
  }) {
    final pinHeight = isPrimary ? 19.0 : 12.8;
    final headRadius = isPrimary ? 5.8 : 4.0;

    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    canvas.scale(scale);

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: headRadius * 1.35,
        height: headRadius * 0.55,
      ),
      Paint()
        ..color = const Color(0xFF021627).withValues(alpha: 0.45 * opacity),
    );

    final headCenterY = -pinHeight + headRadius;
    final pinPath = Path()
      ..moveTo(0, 0)
      ..cubicTo(
        -headRadius * 0.95,
        -pinHeight * 0.36,
        -headRadius,
        headCenterY + headRadius * 0.15,
        -headRadius,
        headCenterY,
      )
      ..arcToPoint(
        Offset(headRadius, headCenterY),
        radius: Radius.circular(headRadius),
        clockwise: true,
      )
      ..cubicTo(
        headRadius,
        headCenterY + headRadius * 0.15,
        headRadius * 0.95,
        -pinHeight * 0.36,
        0,
        0,
      )
      ..close();

    final fillColor = isPrimary
        ? const Color(0xFFF59E0B)
        : const Color(0xFF34F5A4);
    final rimColor =
        isPrimary ? const Color(0xFFFEF3C7) : Colors.white;

    canvas.drawPath(
      pinPath,
      Paint()
        ..color = fillColor.withValues(alpha: 0.35 * opacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(
      pinPath,
      Paint()..color = fillColor.withValues(alpha: opacity),
    );
    canvas.drawPath(
      pinPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = rimColor.withValues(alpha: 0.92 * opacity),
    );
    canvas.drawCircle(
      Offset(0, headCenterY),
      headRadius * 0.42,
      Paint()..color = Colors.white.withValues(alpha: opacity),
    );

    canvas.restore();
  }

  static Offset _scale(Offset norm, Size size) =>
      Offset(norm.dx * size.width, norm.dy * size.height);
}
