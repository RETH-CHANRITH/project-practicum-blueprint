import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Curated Profile Hero background template definition.
class ProfileBannerTemplate {
  final String key;
  final String labelEn;
  final String labelKm;
  final List<Color>? fixedColors; // null => uses active AccentColorOption
  final String? assetPath; // optional bundled photographic cover asset

  const ProfileBannerTemplate({
    required this.key,
    required this.labelEn,
    required this.labelKm,
    this.fixedColors,
    this.assetPath,
  });

  bool get isPhotoAsset => assetPath != null;

  List<Color> resolveColors(List<Color> accentGradient) =>
      fixedColors ?? accentGradient;
}

/// Catalog of 12 modern & JobMatch Cambodia career-themed Profile Hero templates.
class ProfileBannerTemplates {
  ProfileBannerTemplates._();

  static const List<ProfileBannerTemplate> all = [
    ProfileBannerTemplate(
      key: 'aurora',
      labelEn: 'Aurora',
      labelKm: 'ពន្លឺអូរ៉ូរ៉ា',
      fixedColors: null, // follows active Accent Color
    ),
    ProfileBannerTemplate(
      key: 'angkor_sunrise',
      labelEn: 'Angkor Sunrise',
      labelKm: 'អង្គរថ្ងៃរះ',
      assetPath: 'assets/images/banner_angkor_sunrise.jpg',
      fixedColors: [
        Color(0xFF423C6E),
        Color(0xFF9C4D65),
        Color(0xFFE07A5F),
      ],
    ),
    ProfileBannerTemplate(
      key: 'angkor_twilight',
      labelEn: 'Angkor Twilight',
      labelKm: 'អង្គរព្រលប់',
      assetPath: 'assets/images/banner_angkor_twilight.jpg',
      fixedColors: [
        Color(0xFF101D3D),
        Color(0xFF23345C),
        Color(0xFF475569),
      ],
    ),
    ProfileBannerTemplate(
      key: 'ai_neural',
      labelEn: 'AI Match',
      labelKm: 'AI ផ្គូផ្គង',
      fixedColors: [
        Color(0xFF0B1340),
        Color(0xFF1D4ED8),
        Color(0xFF6D28D9),
      ],
    ),
    ProfileBannerTemplate(
      key: 'career_tech',
      labelEn: 'Career Tech',
      labelKm: 'បច្ចេកវិទ្យា',
      fixedColors: [
        Color(0xFF0A192F),
        Color(0xFF0D47A1),
        Color(0xFF0284C7),
      ],
    ),
    ProfileBannerTemplate(
      key: 'cambodia_skyline',
      labelEn: 'Phnom Penh',
      labelKm: 'ភ្នំពេញ',
      fixedColors: [
        Color(0xFF0F172A),
        Color(0xFF1E3A8A),
        Color(0xFFD97706),
      ],
    ),
    ProfileBannerTemplate(
      key: 'executive_gold',
      labelEn: 'Executive',
      labelKm: 'ប្រណីត',
      fixedColors: [
        Color(0xFF111827),
        Color(0xFF1F2937),
        Color(0xFF78350F),
      ],
    ),
    ProfileBannerTemplate(
      key: 'midnight_stars',
      labelEn: 'Midnight',
      labelKm: 'រាត្រីផ្កាយ',
      fixedColors: [
        Color(0xFF07112B),
        Color(0xFF12285C),
        Color(0xFF1D4ED8),
      ],
    ),
    ProfileBannerTemplate(
      key: 'ocean_waves',
      labelEn: 'Ocean Wave',
      labelKm: 'រលកសមុទ្រ',
      fixedColors: [
        Color(0xFF042F4B),
        Color(0xFF0369A1),
        Color(0xFF0D9488),
      ],
    ),
    ProfileBannerTemplate(
      key: 'sunset_glow',
      labelEn: 'Twilight',
      labelKm: 'ថ្ងៃលិច',
      fixedColors: [
        Color(0xFF1E1B4B),
        Color(0xFF6D28D9),
        Color(0xFFEA580C),
      ],
    ),
    ProfileBannerTemplate(
      key: 'emerald_silk',
      labelEn: 'Emerald',
      labelKm: 'មរកត',
      fixedColors: [
        Color(0xFF064E3B),
        Color(0xFF047857),
        Color(0xFF10B981),
      ],
    ),
    ProfileBannerTemplate(
      key: 'obsidian_grid',
      labelEn: 'Obsidian',
      labelKm: 'ខ្មៅប្រណីត',
      fixedColors: [
        Color(0xFF090E1A),
        Color(0xFF141E33),
        Color(0xFF1E293B),
      ],
    ),
  ];

  static ProfileBannerTemplate byKey(String key) {
    return all.firstWhere(
      (t) => t.key == key,
      orElse: () => all.first,
    );
  }
}

/// Crisp monitor-with-profile-silhouette icon for the Profile Background
/// trigger button and sheet header.
class ProfileBannerIcon extends StatelessWidget {
  final double size;
  final Color color;

  const ProfileBannerIcon({
    super.key,
    this.size = 18,
    this.color = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _ProfileMonitorIconPainter(color: color),
    );
  }
}

class _ProfileMonitorIconPainter extends CustomPainter {
  final Color color;

  _ProfileMonitorIconPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = math.max(1.4, w * 0.095);

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fillPaint = Paint()
      ..color = color.withValues(alpha: 0.22)
      ..style = PaintingStyle.fill;

    // Outer monitor frame
    final frameRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.08, h * 0.10, w * 0.84, h * 0.64),
      Radius.circular(w * 0.12),
    );
    canvas.drawRRect(frameRect, fillPaint);
    canvas.drawRRect(frameRect, strokePaint);

    // Subtle divider bar near bottom of monitor
    canvas.drawLine(
      Offset(w * 0.10, h * 0.61),
      Offset(w * 0.90, h * 0.61),
      strokePaint..strokeWidth = stroke * 0.75,
    );

    // Monitor stand + base
    strokePaint.strokeWidth = stroke;
    canvas.drawLine(
      Offset(w * 0.50, h * 0.74),
      Offset(w * 0.50, h * 0.88),
      strokePaint,
    );
    canvas.drawLine(
      Offset(w * 0.30, h * 0.88),
      Offset(w * 0.70, h * 0.88),
      strokePaint,
    );

    // User head & shoulders inside monitor
    final personFill = Paint()..color = color;
    canvas.drawCircle(Offset(w * 0.50, h * 0.31), w * 0.105, personFill);

    final shoulders = Path()
      ..addArc(
        Rect.fromCenter(
          center: Offset(w * 0.50, h * 0.60),
          width: w * 0.42,
          height: h * 0.34,
        ),
        math.pi,
        math.pi,
      )
      ..close();
    canvas.drawPath(shoulders, personFill);
  }

  @override
  bool shouldRepaint(covariant _ProfileMonitorIconPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Decorative animated pattern layer rendered inside the Profile Hero
/// (and inside miniature template preview cards) for each banner template.
class ProfileBannerPatternPainter extends CustomPainter {
  final String templateKey;
  final double wave; // 0.0..1.0 ambient breathing value
  final Color accentColor;

  ProfileBannerPatternPainter({
    required this.templateKey,
    required this.wave,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    switch (templateKey) {
      case 'ai_neural':
        _paintNeuralConstellation(canvas, size);
      case 'career_tech':
        _paintCareerTechGrid(canvas, size);
      case 'cambodia_skyline':
        _paintCambodiaSkyline(canvas, size);
      case 'executive_gold':
        _paintExecutiveSheen(canvas, size);
      case 'midnight_stars':
        _paintStars(canvas, size);
      case 'ocean_waves':
        _paintWaves(canvas, size);
      case 'sunset_glow':
        _paintSunsetArcs(canvas, size);
      case 'emerald_silk':
        _paintSilkRibbons(canvas, size);
      case 'obsidian_grid':
        _paintObsidianGrid(canvas, size);
      case 'aurora':
      default:
        break;
    }
  }

  void _paintNeuralConstellation(Canvas canvas, Size size) {
    final nodes = [
      Offset(size.width * 0.14, size.height * 0.24),
      Offset(size.width * 0.30, size.height * 0.14),
      Offset(size.width * 0.22, size.height * 0.64),
      Offset(size.width * 0.78, size.height * 0.20),
      Offset(size.width * 0.88, size.height * 0.54),
      Offset(size.width * 0.70, size.height * 0.76),
    ];
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..strokeWidth = 1.0;
    const edges = [(0, 1), (0, 2), (3, 4), (4, 5), (3, 5)];
    for (final (a, b) in edges) {
      canvas.drawLine(nodes[a], nodes[b], linePaint);
    }
    for (var i = 0; i < nodes.length; i++) {
      final pulse = 0.4 + 0.5 * ((math.sin(wave * math.pi * 2 + i) + 1) / 2);
      canvas.drawCircle(
        nodes[i],
        2.4,
        Paint()..color = Colors.white.withValues(alpha: pulse),
      );
      canvas.drawCircle(
        nodes[i],
        6.0,
        Paint()..color = const Color(0xFF93C5FD).withValues(alpha: pulse * 0.25),
      );
    }
  }

  void _paintCareerTechGrid(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1.0;
    // Crisp architectural diagonal blueprint lines
    for (double x = -size.height; x < size.width + size.height; x += 36) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x + size.height * 0.55, size.height),
        linePaint,
      );
    }
    // Subtle glowing circuit rings
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.18 + wave * 0.08);
    canvas.drawCircle(
      Offset(size.width * 0.86, size.height * 0.24),
      size.width * 0.14,
      ringPaint,
    );
    canvas.drawCircle(
      Offset(size.width * 0.14, size.height * 0.78),
      size.width * 0.11,
      ringPaint,
    );
  }

  void _paintCambodiaSkyline(Canvas canvas, Size size) {
    final silhouette = Paint()
      ..color = Colors.black.withValues(alpha: 0.18)
      ..style = PaintingStyle.fill;
    final h = size.height;
    final w = size.width;
    final path = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.80)
      ..lineTo(w * 0.09, h * 0.80)
      ..lineTo(w * 0.09, h * 0.68)
      ..lineTo(w * 0.17, h * 0.68)
      ..lineTo(w * 0.17, h * 0.77)
      // Subtle lotus/pagoda spire silhouette on left-center
      ..lineTo(w * 0.26, h * 0.77)
      ..lineTo(w * 0.29, h * 0.62)
      ..lineTo(w * 0.32, h * 0.77)
      ..lineTo(w * 0.68, h * 0.77)
      // Modern Phnom Penh tower silhouette on right
      ..lineTo(w * 0.72, h * 0.58)
      ..lineTo(w * 0.78, h * 0.58)
      ..lineTo(w * 0.78, h * 0.72)
      ..lineTo(w * 0.86, h * 0.72)
      ..lineTo(w * 0.86, h * 0.64)
      ..lineTo(w * 0.94, h * 0.64)
      ..lineTo(w * 0.94, h * 0.78)
      ..lineTo(w, h * 0.78)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(path, silhouette);

    // Warm golden horizon glow
    final glowRect = Rect.fromCenter(
      center: Offset(w * 0.5, h * 0.84),
      width: w * 0.9,
      height: h * 0.45,
    );
    canvas.drawOval(
      glowRect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFBBF24).withValues(alpha: 0.20 + wave * 0.06),
            const Color(0xFFFBBF24).withValues(alpha: 0.0),
          ],
        ).createShader(glowRect),
    );
  }

  void _paintExecutiveSheen(Canvas canvas, Size size) {
    final sheen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFFFDE68A).withValues(alpha: 0.14);
    for (var i = 0; i < 4; i++) {
      final offset = (i * 28.0) + (wave * 8);
      canvas.drawLine(
        Offset(size.width * 0.55 + offset, 0),
        Offset(size.width * 0.15 + offset, size.height),
        sheen,
      );
    }
  }

  void _paintStars(Canvas canvas, Size size) {
    const stars = [
      (0.12, 0.22, 1.8),
      (0.26, 0.14, 1.3),
      (0.42, 0.28, 1.5),
      (0.68, 0.16, 2.0),
      (0.84, 0.26, 1.4),
      (0.91, 0.48, 1.7),
      (0.16, 0.62, 1.4),
      (0.78, 0.68, 1.9),
      (0.32, 0.78, 1.2),
      (0.60, 0.82, 1.5),
      (0.08, 0.44, 1.2),
      (0.54, 0.12, 1.3),
    ];
    for (var i = 0; i < stars.length; i++) {
      final (fx, fy, r) = stars[i];
      final twinkle = 0.35 + 0.55 * ((math.sin(wave * math.pi * 2 + i) + 1) / 2);
      final paint = Paint()..color = Colors.white.withValues(alpha: twinkle);
      canvas.drawCircle(Offset(size.width * fx, size.height * fy), r, paint);
    }
  }

  void _paintWaves(Canvas canvas, Size size) {
    for (var layer = 0; layer < 2; layer++) {
      final path = Path();
      final baseY = size.height * (0.64 + layer * 0.14);
      final amp = 10.0 + layer * 5.0;
      final phase = wave * math.pi * 2 + layer * 1.4;
      path.moveTo(0, size.height);
      path.lineTo(0, baseY);
      for (double x = 0; x <= size.width; x += 12) {
        final y = baseY +
            math.sin((x / size.width) * math.pi * 2.2 + phase) * amp;
        path.lineTo(x, y);
      }
      path.lineTo(size.width, size.height);
      path.close();
      final paint = Paint()
        ..color = Colors.white.withValues(alpha: 0.08 + layer * 0.05);
      canvas.drawPath(path, paint);
    }
  }

  void _paintSunsetArcs(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.96);
    for (var i = 1; i <= 3; i++) {
      final radius = size.width * (0.28 * i) + (wave * 6);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.white.withValues(alpha: 0.14 - i * 0.03);
      canvas.drawCircle(center, radius, paint);
    }
  }

  void _paintSilkRibbons(Canvas canvas, Size size) {
    for (var i = 0; i < 3; i++) {
      final path = Path();
      final startY = size.height * (0.18 + i * 0.24) + (wave * 6 - 3);
      path.moveTo(-20, startY);
      path.quadraticBezierTo(
        size.width * 0.45,
        startY - 26,
        size.width + 20,
        startY + 24,
      );
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18.0 - i * 3.0
        ..color = Colors.white.withValues(alpha: 0.065);
      canvas.drawPath(path, paint);
    }
  }

  void _paintObsidianGrid(Canvas canvas, Size size) {
    const spacing = 22.0;
    final dotPaint = Paint()..color = Colors.white.withValues(alpha: 0.10);
    for (double x = 12; x < size.width; x += spacing) {
      for (double y = 12; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 1.15, dotPaint);
      }
    }
    final glowRect = Rect.fromCenter(
      center: Offset(size.width * 0.5, size.height * 0.92),
      width: size.width * 0.85,
      height: size.height * 0.55,
    );
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          accentColor.withValues(alpha: 0.24 + wave * 0.08),
          accentColor.withValues(alpha: 0.0),
        ],
      ).createShader(glowRect);
    canvas.drawOval(glowRect, glowPaint);
  }

  @override
  bool shouldRepaint(covariant ProfileBannerPatternPainter oldDelegate) {
    return oldDelegate.templateKey != templateKey ||
        oldDelegate.wave != wave ||
        oldDelegate.accentColor != accentColor;
  }
}
