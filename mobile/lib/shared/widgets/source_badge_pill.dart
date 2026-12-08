import 'package:flutter/material.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/app_theme_colors.dart';

/// Clean branded source pill matching the exact visual style of modern job
/// aggregators:
/// - Telegram -> circular `#26A5E4` Telegram paper-plane logo + "Telegram"
/// - LinkedIn -> `#0A66C2` LinkedIn "in" logo + "LinkedIn"
/// - BongThom / CamHR / Khmer24 / JobNet / Web -> distinct portal badge / web globe icon + source name
class SourceBadgePill extends StatelessWidget {
  final String source;
  final String? sourceUrl;
  final bool compact;

  const SourceBadgePill({
    super.key,
    required this.source,
    this.sourceUrl,
    this.compact = false,
  });

  _SourceBrand _resolveBrand() {
    final raw = source.trim();
    final lower = raw.toLowerCase();
    final urlLower = (sourceUrl ?? '').toLowerCase();

    if (lower.contains('telegram') ||
        lower.startsWith('@') ||
        urlLower.contains('t.me/')) {
      return const _SourceBrand(
        label: 'Telegram',
        kind: _BrandKind.telegram,
        color: Color(0xFF26A5E4),
      );
    }
    if (lower.contains('linkedin') || urlLower.contains('linkedin.com')) {
      return const _SourceBrand(
        label: 'LinkedIn',
        kind: _BrandKind.linkedin,
        color: Color(0xFF0A66C2),
      );
    }
    if (lower.contains('bongthom') || urlLower.contains('bongthom')) {
      return const _SourceBrand(
        label: 'BongThom',
        kind: _BrandKind.web,
        color: Color(0xFFEA580C),
      );
    }
    if (lower.contains('camhr') || urlLower.contains('camhr')) {
      return const _SourceBrand(
        label: 'CamHR',
        kind: _BrandKind.web,
        color: Color(0xFF059669),
      );
    }
    if (lower.contains('khmer24') || urlLower.contains('khmer24')) {
      return const _SourceBrand(
        label: 'Khmer24',
        kind: _BrandKind.web,
        color: Color(0xFF0284C7),
      );
    }
    if (lower.contains('jobnet') || urlLower.contains('jobnet')) {
      return const _SourceBrand(
        label: 'JobNet',
        kind: _BrandKind.web,
        color: Color(0xFF4F46E5),
      );
    }
    if (lower.contains('jobify') || urlLower.contains('jobify')) {
      return const _SourceBrand(
        label: 'Jobify',
        kind: _BrandKind.web,
        color: Color(0xFF0D9488),
      );
    }
    if (lower.contains('pelprek') || urlLower.contains('pelprek')) {
      return const _SourceBrand(
        label: 'Pelprek',
        kind: _BrandKind.web,
        color: Color(0xFF7C3AED),
      );
    }
    return _SourceBrand(
      label: raw.isNotEmpty ? raw : 'Web',
      kind: _BrandKind.web,
      color: const Color(0xFF2563EB),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final brand = _resolveBrand();
    final iconSize = compact ? 16.0 : 18.0;

    return Container(
      padding: EdgeInsets.fromLTRB(
        compact ? 4 : 5,
        compact ? 3 : 3.5,
        compact ? 8 : 9.5,
        compact ? 3 : 3.5,
      ),
      decoration: BoxDecoration(
        color: p.isDark ? p.chipBg : const Color(0xFFEDF2F7),
        borderRadius: BorderRadius.circular(999),
        border: p.isDark ? Border.all(color: p.border, width: 0.8) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _BrandLogoIcon(brand: brand, size: iconSize),
          SizedBox(width: compact ? 5 : 6),
          Flexible(
            child: Text(
              brand.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.caption.copyWith(
                fontSize: compact ? 11.2 : 12,
                fontWeight: FontWeight.w600,
                color: p.textPrimary,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _BrandKind { telegram, linkedin, web }

class _SourceBrand {
  final String label;
  final _BrandKind kind;
  final Color color;

  const _SourceBrand({
    required this.label,
    required this.kind,
    required this.color,
  });
}

class _BrandLogoIcon extends StatelessWidget {
  final _SourceBrand brand;
  final double size;

  const _BrandLogoIcon({
    required this.brand,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    switch (brand.kind) {
      case _BrandKind.telegram:
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: brand.color,
            shape: BoxShape.circle,
          ),
          child: CustomPaint(
            painter: _TelegramPlanePainter(),
          ),
        );
      case _BrandKind.linkedin:
        return Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: brand.color,
            borderRadius: BorderRadius.circular(size * 0.24),
          ),
          child: Text(
            'in',
            style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.62,
              fontWeight: FontWeight.w900,
              height: 1.0,
              letterSpacing: -0.5,
            ),
          ),
        );
      case _BrandKind.web:
        return Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: brand.color,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.language_rounded,
            size: size * 0.66,
            color: Colors.white,
          ),
        );
    }
  }
}

/// Crisp vector Telegram paper-plane silhouette centered inside the `#26A5E4` circle.
class _TelegramPlanePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final planePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final wingPath = Path()
      ..moveTo(w * 0.77, h * 0.26)
      ..lineTo(w * 0.20, h * 0.49)
      ..lineTo(w * 0.39, h * 0.56)
      ..lineTo(w * 0.68, h * 0.36)
      ..lineTo(w * 0.46, h * 0.60)
      ..lineTo(w * 0.66, h * 0.75)
      ..close();

    canvas.drawPath(wingPath, planePaint);

    // Subtle fold tail for authentic Telegram paper-plane shape
    final foldPaint = Paint()
      ..color = const Color(0xFFD2EBF9)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final foldPath = Path()
      ..moveTo(w * 0.39, h * 0.56)
      ..lineTo(w * 0.43, h * 0.74)
      ..lineTo(w * 0.51, h * 0.64)
      ..close();

    canvas.drawPath(foldPath, foldPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
