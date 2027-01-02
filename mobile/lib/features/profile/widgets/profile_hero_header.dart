import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';

import '../../../core/config/app_config.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/press_scale.dart';
import 'profile_banner_templates.dart';
import 'profile_header_icon.dart';

/// Dynamic curved JobMatch Blue Profile hero card with gentle breathing aurora
/// orbs, animated profile completeness ring around the avatar, verified dot,
/// and centered user identity.
class ProfileHeroHeader extends StatefulWidget {
  final String fullName;
  final String subtitle; // email or phone
  final String? roleSummary; // e.g. "Junior Flutter Developer • Entry Level"
  final double completeness; // 0.0 to 1.0
  final List<Color>? gradientColors;
  final Color? accentColor;
  final String bannerTemplateKey;
  final Uint8List? customBannerBytes;
  final String? customBannerUrl;
  final String? gender;
  final String? avatarUrl;
  final String? email;
  final VoidCallback onEditTap;
  final VoidCallback? onAvatarTap;
  final VoidCallback? onBannerTap;

  const ProfileHeroHeader({
    super.key,
    required this.fullName,
    required this.subtitle,
    this.roleSummary,
    this.completeness = 1.0,
    this.gradientColors,
    this.accentColor,
    this.bannerTemplateKey = 'aurora',
    this.customBannerBytes,
    this.customBannerUrl,
    this.gender,
    this.avatarUrl,
    this.email,
    required this.onEditTap,
    this.onAvatarTap,
    this.onBannerTap,
  });

  @override
  State<ProfileHeroHeader> createState() => _ProfileHeroHeaderState();
}

class _ProfileHeroHeaderState extends State<ProfileHeroHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ambientController;

  @override
  void initState() {
    super.initState();
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ambientController.dispose();
    super.dispose();
  }

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'C';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  /// Resolves the best live avatar URL:
  /// 1. Explicit uploaded or OAuth photo URL (Telegram, Google, Facebook)
  /// 2. Gravatar fallback for email accounts (gracefully falls back to initials on 404)
  String? _resolvedAvatarUrl() {
    final raw = widget.avatarUrl?.trim() ?? '';
    if (raw.isNotEmpty) {
      if (raw.startsWith('http://') || raw.startsWith('https://')) {
        return raw;
      }
      if (raw.startsWith('/')) {
        final origin = AppConfig.apiBaseUrl.replaceFirst(
          RegExp(r'/api/v1/?$'),
          '',
        );
        return '$origin$raw';
      }
      return raw;
    }
    final cleanEmail = (widget.email ?? '').trim().toLowerCase();
    if (cleanEmail.isNotEmpty && cleanEmail.contains('@')) {
      final hash = md5.convert(utf8.encode(cleanEmail)).toString();
      return 'https://www.gravatar.com/avatar/$hash?d=404&s=256';
    }
    return null;
  }

  String? _resolvedBannerUrl() {
    final raw = widget.customBannerUrl?.trim() ?? '';
    if (raw.isEmpty) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return raw;
    }
    if (raw.startsWith('/')) {
      final origin = AppConfig.apiBaseUrl.replaceFirst(
        RegExp(r'/api/v1/?$'),
        '',
      );
      return '$origin$raw';
    }
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final displayName = widget.fullName.trim().isNotEmpty
        ? widget.fullName.trim()
        : 'Candidate';
    final pct = (widget.completeness.clamp(0.0, 1.0) * 100).round();
    final remoteBannerUrl = widget.customBannerBytes == null
        ? _resolvedBannerUrl()
        : null;
    final templateAssetPath = ProfileBannerTemplates.byKey(
      widget.bannerTemplateKey,
    ).assetPath;
    final hasPhotoBanner =
        widget.customBannerBytes != null ||
        remoteBannerUrl != null ||
        templateAssetPath != null;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(36)),
      child: Stack(
        children: [
          if (hasPhotoBanner) ...[
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 420),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  fit: StackFit.expand,
                  children: [...previousChildren, ?currentChild],
                ),
                child: widget.customBannerBytes != null
                    ? Image.memory(
                        widget.customBannerBytes!,
                        key: ValueKey(
                          'mem_${widget.customBannerBytes!.length}_${widget.accentColor?.toARGB32() ?? 0}',
                        ),
                        fit: BoxFit.cover,
                        cacheWidth: 1080,
                        gaplessPlayback: true,
                      )
                    : remoteBannerUrl != null
                    ? Image.network(
                        remoteBannerUrl,
                        key: ValueKey(remoteBannerUrl),
                        fit: BoxFit.cover,
                        cacheWidth: 1080,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      )
                    : Image.asset(
                        templateAssetPath!,
                        key: ValueKey(templateAssetPath),
                        fit: BoxFit.cover,
                        cacheWidth: 1080,
                        gaplessPlayback: true,
                        alignment: const Alignment(0, -0.15),
                      ),
              ),
            ),
            // Crisp dark readability scrim so white text & avatar stay sharp on any photo
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.24),
                      Colors.black.withValues(alpha: 0.46),
                    ],
                  ),
                ),
              ),
            ),
          ],
          AnimatedContainer(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(20, topInset + 12, 20, 28),
            decoration: hasPhotoBanner
                ? null
                : BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors:
                          widget.gradientColors ??
                          const [
                            Color(0xFF063BB0),
                            Color(0xFF0E5AE8),
                            Color(0xFF2B82FF),
                          ],
                    ),
                  ),
            child: AnimatedBuilder(
              animation: _ambientController,
              builder: (context, child) {
                final wave = Curves.easeInOutSine.transform(
                  _ambientController.value,
                );
                if (hasPhotoBanner) {
                  return child!;
                }
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Optional template pattern overlay (stars, waves, ribbons, grid)
                    if (widget.bannerTemplateKey != 'aurora')
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: ProfileBannerPatternPainter(
                              templateKey: widget.bannerTemplateKey,
                              wave: wave,
                              accentColor:
                                  widget.accentColor ?? const Color(0xFF0A66FF),
                            ),
                          ),
                        ),
                      ),
                    // Drifting soft aurora orb top-right
                    Positioned(
                      top: -42 + (wave * 10),
                      right: -28 - (wave * 8),
                      child: IgnorePointer(
                        child: Container(
                          width: 165,
                          height: 165,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                Colors.white.withValues(
                                  alpha: 0.14 + wave * 0.04,
                                ),
                                Colors.white.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Drifting soft aurora orb bottom-left
                    Positioned(
                      bottom: -64 - (wave * 8),
                      left: -36 + (wave * 10),
                      child: IgnorePointer(
                        child: Container(
                          width: 150,
                          height: 150,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                const Color(0xFF60A5FA)
                                    .withValues(alpha: 0.22 + wave * 0.06),
                                Colors.white.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    child!,
                  ],
                );
              },
              child: SizedBox(
                width: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Top bar: centered "Profile" title + subtle background template trigger
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ProfileHeaderIcon(
                                gender: widget.gender,
                                size: 22,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Profile',
                                style: AppTextStyles.h2.copyWith(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ],
                          ),
                          if (widget.onBannerTap != null)
                            Positioned(
                              right: 0,
                              child: PressScale(
                                onTap: widget.onBannerTap,
                                pressedScale: 0.90,
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(alpha: 0.16),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.24,
                                      ),
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: const ProfileBannerIcon(
                                    size: 18,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Avatar with animated profile completeness ring, live photo & camera badge
                    PressScale(
                      onTap: widget.onAvatarTap ?? widget.onEditTap,
                      pressedScale: 0.94,
                      child: SizedBox(
                        width: 120,
                        height: 120,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            TweenAnimationBuilder<double>(
                              tween: Tween<double>(
                                begin: 0,
                                end: widget.completeness.clamp(0.0, 1.0),
                              ),
                              duration: const Duration(milliseconds: 900),
                              curve: Curves.easeOutCubic,
                              builder: (context, progress, _) => CustomPaint(
                                size: const Size.square(118),
                                painter: _CompletenessRingPainter(
                                  progress: progress,
                                ),
                              ),
                            ),
                            Container(
                              width: 100,
                              height: 100,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white,
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF042266)
                                        .withValues(alpha: 0.24),
                                    blurRadius: 18,
                                    offset: const Offset(0, 7),
                                  ),
                                ],
                              ),
                              clipBehavior: Clip.antiAlias,
                              alignment: Alignment.center,
                              child: Builder(
                                builder: (context) {
                                  final url = _resolvedAvatarUrl();
                                  final fallback = Center(
                                    child: Text(
                                      _initials(displayName),
                                      style: AppTextStyles.h1.copyWith(
                                        color:
                                            widget.accentColor ??
                                            const Color(0xFF0A66FF),
                                        fontSize: 34,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  );
                                  if (url == null) return fallback;
                                  return Image.network(
                                    url,
                                    key: ValueKey(url),
                                    width: 100,
                                    height: 100,
                                    cacheWidth: 300,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => fallback,
                                    loadingBuilder: (context, child, progress) {
                                      if (progress == null) return child;
                                      return fallback;
                                    },
                                  );
                                },
                              ),
                            ),
                            Positioned(
                              right: 4,
                              bottom: 4,
                              child: Container(
                                padding: const EdgeInsets.all(6.5),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: widget.onAvatarTap != null
                                      ? (widget.accentColor ??
                                            const Color(0xFF0072FF))
                                      : (pct >= 80
                                            ? const Color(0xFF10B981)
                                            : const Color(0xFFF59E0B)),
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 2.5,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.22,
                                      ),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  widget.onAvatarTap != null
                                      ? Icons.camera_alt_rounded
                                      : Icons.check_rounded,
                                  size: 14.5,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Full Name with smooth animated switch on edit
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      child: Text(
                        displayName,
                        key: ValueKey(displayName),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.h2.copyWith(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    // Short Bio subtitle (optional, up to 2 lines)
                    if (widget.subtitle.trim().isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 240),
                          child: Text(
                            widget.subtitle.trim(),
                            key: ValueKey(widget.subtitle.trim()),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.body.copyWith(
                              color: Colors.white.withValues(alpha: 0.86),
                              fontSize: 13.5,
                              height: 1.35,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ],

                    // Crisp solid Role & Experience pill (non-glass)
                    if (widget.roleSummary != null &&
                        widget.roleSummary!.trim().isNotEmpty) ...[
                      const SizedBox(height: 12),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 260),
                        child: Container(
                          key: ValueKey(widget.roleSummary),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(999),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.14),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.work_outline_rounded,
                                size: 14,
                                color:
                                    widget.accentColor ??
                                    const Color(0xFF0072FF),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  widget.roleSummary!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.caption.copyWith(
                                    color: const Color(0xFF0F172A),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompletenessRingPainter extends CustomPainter {
  final double progress;

  _CompletenessRingPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.shortestSide / 2) - 2.5;

    final trackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..isAntiAlias = true;

    final arcPaint = Paint()
      ..shader = const SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: 3 * math.pi / 2,
        colors: [Color(0xFF6EE7B7), Color(0xFFFFFFFF), Color(0xFF93C5FD)],
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    canvas.drawCircle(center, radius, trackPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CompletenessRingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
