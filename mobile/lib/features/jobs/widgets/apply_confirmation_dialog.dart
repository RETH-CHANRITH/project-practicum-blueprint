import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../core/utils/job_formatters.dart';
import '../../../data/models/job_model.dart';
import '../../../shared/widgets/company_avatar.dart';
import '../../../shared/widgets/press_scale.dart';

/// Executive return-to-app confirmation floating card (LinkedIn / Apple UX)
/// presented when the candidate switches back from an external job portal.
///
/// Features:
/// - 120fps spring scale + rise + fade dialog transition (zero BackdropFilter blur)
/// - Choreographed staggered entrance for title, job preview card, badge, and actions
/// - Interactive drag-down-to-dismiss with elastic spring snap-back
/// - Fully dynamic across Accent Color, Light/Dark Mode, and Khmer/English
///
/// Returns `true` when the user confirms they submitted an application,
/// `false` when they were only viewing, or `null` when dismissed.
class ApplyConfirmationDialog extends StatefulWidget {
  final JobModel job;

  const ApplyConfirmationDialog({
    super.key,
    required this.job,
  });

  /// Shows the silky floating confirmation card with fluid spring physics.
  static Future<bool?> show(
    BuildContext context, {
    required JobModel job,
  }) {
    HapticFeedback.lightImpact();
    return showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Confirm Application',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 380),
      pageBuilder: (dialogContext, _, _) {
        final size = MediaQuery.of(dialogContext).size;
        final cardWidth = math.min(size.width - 32, 384.0);
        return SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: cardWidth,
                  maxHeight: size.height * 0.86,
                ),
                child: ApplyConfirmationDialog(job: job),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, _, child) {
        final spring = CurvedAnimation(
          parent: animation,
          curve: const Cubic(0.16, 1.0, 0.30, 1.0),
          reverseCurve: const Cubic(0.40, 0.0, 0.20, 1.0),
        );
        final fade = CurvedAnimation(
          parent: animation,
          curve: const Interval(0.0, 0.68, curve: Curves.easeOut),
          reverseCurve: Curves.easeIn,
        );
        return AnimatedBuilder(
          animation: animation,
          child: RepaintBoundary(child: child),
          builder: (context, cachedChild) {
            final t = spring.value.clamp(0.0, 1.0);
            final opacity = fade.value.clamp(0.0, 1.0);
            final scale = 0.90 + (0.10 * t);
            final dy = 26.0 * (1.0 - t);
            return Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(context).maybePop(false),
                    child: Container(
                      color: const Color(0xFF060C18)
                          .withValues(alpha: 0.52 * opacity),
                    ),
                  ),
                ),
                Transform.translate(
                  offset: Offset(0, dy),
                  child: Transform.scale(
                    scale: scale,
                    alignment: Alignment.center,
                    child: Opacity(
                      opacity: opacity,
                      child: cachedChild,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  State<ApplyConfirmationDialog> createState() =>
      _ApplyConfirmationDialogState();
}

class _ApplyConfirmationDialogState extends State<ApplyConfirmationDialog>
    with TickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final AnimationController _snapController;
  late final Animation<double> _titleAnim;
  late final Animation<double> _previewAnim;
  late final Animation<double> _badgeAnim;
  late final Animation<double> _actionsAnim;
  late final Animation<double> _sheenAnim;

  Animation<double>? _snapAnim;
  double _dragOffsetY = 0.0;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    );
    _titleAnim = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.04, 0.48, curve: Cubic(0.18, 1.0, 0.30, 1.0)),
    );
    _previewAnim = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.14, 0.62, curve: Cubic(0.18, 1.0, 0.30, 1.0)),
    );
    _badgeAnim = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.26, 0.74, curve: Curves.easeOutBack),
    );
    _actionsAnim = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.28, 0.80, curve: Cubic(0.18, 1.0, 0.30, 1.0)),
    );
    _sheenAnim = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.42, 1.0, curve: Curves.easeInOutCubic),
    );
    _entranceController.forward();

    _snapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    )..addListener(() {
        if (_snapAnim != null && mounted) {
          setState(() => _dragOffsetY = _snapAnim!.value);
        }
      });
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _snapController.dispose();
    super.dispose();
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    final next = _dragOffsetY + details.delta.dy;
    // Silky resistance upward, free natural glide downward to dismiss.
    setState(() {
      _dragOffsetY = next >= 0 ? next : next * 0.16;
    });
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0.0;
    if (_dragOffsetY > 78 || velocity > 520) {
      HapticFeedback.selectionClick();
      Navigator.of(context).maybePop(false);
      return;
    }
    _snapAnim = Tween<double>(begin: _dragOffsetY, end: 0.0).animate(
      CurvedAnimation(
        parent: _snapController,
        curve: const Cubic(0.18, 1.0, 0.30, 1.0),
      ),
    );
    _snapController.forward(from: 0.0);
  }

  Widget _staggerSlide({
    required Animation<double> anim,
    required Widget child,
    double startDy = 10.0,
    double startScale = 1.0,
  }) {
    return AnimatedBuilder(
      animation: anim,
      child: child,
      builder: (context, cached) {
        final t = anim.value.clamp(0.0, 1.0);
        Widget result = Opacity(opacity: t, child: cached);
        if (startScale != 1.0) {
          result = Transform.scale(
            scale: startScale + ((1.0 - startScale) * t),
            alignment: Alignment.center,
            child: result,
          );
        }
        return Transform.translate(
          offset: Offset(0, startDy * (1.0 - t)),
          child: result,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    final p = context.palette;
    final l10n = context.l10n;
    final company = job.company.trim().isNotEmpty
        ? job.company.trim()
        : l10n.t('Cambodia Employer', 'ក្រុមហ៊ុននៅកម្ពុជា');
    final location = (job.normalizedLocation?.trim().isNotEmpty == true)
        ? job.normalizedLocation!.trim()
        : job.location.trim();
    final jobType = formatJobType(job.jobType) ?? '';

    final cardBg = p.isDark ? const Color(0xFF101B2E) : Colors.white;
    final headerTint = p.accent.withValues(alpha: p.isDark ? 0.12 : 0.06);
    final previewBg =
        p.isDark ? const Color(0xFF16243B) : const Color(0xFFF7F9FC);
    final secondaryBg =
        p.isDark ? const Color(0xFF17253D) : const Color(0xFFF1F5F9);
    final closeBg = p.isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.05);
    final cardBorder = p.isDark
        ? Colors.white.withValues(alpha: 0.10)
        : Colors.black.withValues(alpha: 0.07);
    final previewBorder = p.isDark
        ? Colors.white.withValues(alpha: 0.07)
        : const Color(0xFFE2E8F0);
    final accentDarker = Color.lerp(p.accent, Colors.black, 0.10)!;

    final dragRatio = (_dragOffsetY.clamp(0.0, 220.0) / 220.0);
    final dragScale = 1.0 - (dragRatio * 0.055);
    final dragOpacity = (1.0 - (dragRatio * 0.30)).clamp(0.65, 1.0);

    return GestureDetector(
      onVerticalDragUpdate: _onVerticalDragUpdate,
      onVerticalDragEnd: _onVerticalDragEnd,
      child: Transform.translate(
        offset: Offset(0, _dragOffsetY),
        child: Transform.scale(
          scale: dragScale,
          child: Opacity(
            opacity: dragOpacity,
            child: Material(
              color: Colors.transparent,
              child: Container(
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: cardBorder),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF040B1A)
                          .withValues(alpha: p.isDark ? 0.62 : 0.22),
                      blurRadius: 36,
                      offset: const Offset(0, 18),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // ── Top Executive Accent Band ────────────────────────
                        Container(
                          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                headerTint,
                                p.accent.withValues(alpha: 0.0),
                              ],
                            ),
                            border: Border(
                              bottom: BorderSide(
                                color: p.isDark
                                    ? Colors.white.withValues(alpha: 0.06)
                                    : const Color(0xFFF1F5F9),
                              ),
                            ),
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 38),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.accent.withValues(
                                      alpha: p.isDark ? 0.22 : 0.11,
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          color: p.accent,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          l10n.t(
                                            'APPLICATION CHECK',
                                            'បញ្ជាក់ការដាក់ពាក្យ',
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTextStyles.caption.copyWith(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.7,
                                            color: p.accent,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: PressScale(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    Navigator.of(context).pop(false);
                                  },
                                  pressedScale: 0.90,
                                  child: Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      color: closeBg,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 16,
                                      color: p.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // ── Main Content Body (Centered Editorial Layout) ────
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              _staggerSlide(
                                anim: _titleAnim,
                                startDy: 8,
                                child: Column(
                                  children: [
                                    Text(
                                      l10n.t(
                                        'Did you apply to this job?',
                                        'តើអ្នកបានដាក់ពាក្យការងារនេះហើយឬនៅ?',
                                      ),
                                      textAlign: TextAlign.center,
                                      style: AppTextStyles.h3.copyWith(
                                        fontSize: 19,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.4,
                                        height: 1.22,
                                        color: p.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      l10n.t(
                                        'Confirm to save this role to Apply History and receive updates.',
                                        'បញ្ជាក់ដើម្បីរក្សាទុកក្នុងប្រវត្តិដាក់ពាក្យ និងទទួលការជូនដំណឹង។',
                                      ),
                                      textAlign: TextAlign.center,
                                      style: AppTextStyles.body.copyWith(
                                        fontSize: 12.8,
                                        height: 1.38,
                                        color: p.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 13),

                              // ── Centered Executive Job Preview Card ────────
                              _staggerSlide(
                                anim: _previewAnim,
                                startDy: 12,
                                startScale: 0.965,
                                child: Container(
                                  width: double.infinity,
                                  padding:
                                      const EdgeInsets.fromLTRB(14, 13, 14, 12),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Color.alphaBlend(
                                          p.accent.withValues(
                                            alpha: p.isDark ? 0.14 : 0.07,
                                          ),
                                          previewBg,
                                        ),
                                        previewBg,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: p.accent.withValues(
                                        alpha: p.isDark ? 0.34 : 0.26,
                                      ),
                                      width: 1.2,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      _JobBadgeEmblem(
                                        company: company,
                                        logoUrl: job.companyLogoUrl,
                                        accent: p.accent,
                                        surfaceBg: previewBg,
                                        isDark: p.isDark,
                                        badgeAnimation: _badgeAnim,
                                      ),
                                      const SizedBox(height: 9),
                                      Text(
                                        job.title,
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            AppTextStyles.bodyMedium.copyWith(
                                          fontSize: 18.5,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -0.5,
                                          height: 1.2,
                                          color: p.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        company,
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTextStyles.caption.copyWith(
                                          fontSize: 13.2,
                                          fontWeight: FontWeight.w700,
                                          color: p.accent,
                                        ),
                                      ),
                                      if (location.isNotEmpty ||
                                          jobType.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Wrap(
                                          alignment: WrapAlignment.center,
                                          spacing: 6,
                                          runSpacing: 5,
                                          children: [
                                            if (location.isNotEmpty)
                                              _MetaMiniChip(
                                                icon: Icons.location_on_outlined,
                                                label: location,
                                                isDark: p.isDark,
                                                textColor: p.textSecondary,
                                              ),
                                            if (jobType.isNotEmpty)
                                              _MetaMiniChip(
                                                icon:
                                                    Icons.work_outline_rounded,
                                                label: jobType,
                                                isDark: p.isDark,
                                                textColor: p.textSecondary,
                                              ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),

                              // ── Staggered Action Buttons ──────────────────
                              _staggerSlide(
                                anim: _actionsAnim,
                                startDy: 10,
                                child: Column(
                                  children: [
                                    // Primary CTA: Yes, I Applied (with subtle 1-shot luminous sheen)
                                    PressScale(
                                      onTap: () {
                                        HapticFeedback.mediumImpact();
                                        Navigator.of(context).pop(true);
                                      },
                                      pressedScale: 0.97,
                                      child: Container(
                                        width: double.infinity,
                                        height: 48,
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [p.accent, accentDarker],
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: p.accent.withValues(
                                                alpha: p.isDark ? 0.28 : 0.20,
                                              ),
                                              blurRadius: 12,
                                              offset: const Offset(0, 5),
                                            ),
                                          ],
                                        ),
                                        child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          child: Stack(
                                            alignment: Alignment.center,
                                            children: [
                                              // Subtle 1-shot diagonal sheen sweep on open
                                              Positioned.fill(
                                                child: AnimatedBuilder(
                                                  animation: _sheenAnim,
                                                  builder: (context, _) {
                                                    final s = _sheenAnim.value;
                                                    if (s <= 0.01 ||
                                                        s >= 0.99) {
                                                      return const SizedBox
                                                          .shrink();
                                                    }
                                                    final dx = -1.4 + (2.8 * s);
                                                    return FractionalTranslation(
                                                      translation:
                                                          Offset(dx, 0),
                                                      child: DecoratedBox(
                                                        decoration:
                                                            BoxDecoration(
                                                          gradient:
                                                              LinearGradient(
                                                            begin: Alignment
                                                                .topLeft,
                                                            end: Alignment
                                                                .bottomRight,
                                                            stops: const [
                                                              0.25,
                                                              0.5,
                                                              0.75,
                                                            ],
                                                            colors: [
                                                              Colors.white
                                                                  .withValues(
                                                                alpha: 0.0,
                                                              ),
                                                              Colors.white
                                                                  .withValues(
                                                                alpha: 0.22,
                                                              ),
                                                              Colors.white
                                                                  .withValues(
                                                                alpha: 0.0,
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                    );
                                                  },
                                                ),
                                              ),
                                              Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  const Icon(
                                                    Icons.check_circle_rounded,
                                                    size: 18,
                                                    color: Colors.white,
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    l10n.t(
                                                      'Yes, I Applied',
                                                      'បាទ/ចាស បានដាក់ពាក្យ',
                                                    ),
                                                    style: AppTextStyles
                                                        .bodyMedium
                                                        .copyWith(
                                                      fontSize: 14.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      letterSpacing: -0.1,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 9),

                                    // Secondary CTA: No, Just Viewing
                                    PressScale(
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        Navigator.of(context).pop(false);
                                      },
                                      pressedScale: 0.97,
                                      child: Container(
                                        width: double.infinity,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          color: secondaryBg,
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          border:
                                              Border.all(color: previewBorder),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.visibility_outlined,
                                              size: 16.5,
                                              color: p.textSecondary,
                                            ),
                                            const SizedBox(width: 7),
                                            Text(
                                              l10n.t(
                                                'No, Just Viewing',
                                                'ទេ គ្រាន់តែចូលមើល',
                                              ),
                                              style: AppTextStyles.bodyMedium
                                                  .copyWith(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                                letterSpacing: -0.1,
                                                color: p.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _JobBadgeEmblem extends StatelessWidget {
  final String company;
  final String? logoUrl;
  final Color accent;
  final Color surfaceBg;
  final bool isDark;
  final Animation<double> badgeAnimation;

  const _JobBadgeEmblem({
    required this.company,
    required this.logoUrl,
    required this.accent,
    required this.surfaceBg,
    required this.isDark,
    required this.badgeAnimation,
  });

  @override
  Widget build(BuildContext context) {
    final hasLogo = logoUrl != null && logoUrl!.trim().isNotEmpty;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (hasLogo)
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.12)
                    : const Color(0xFFE2E8F0),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: CompanyAvatar(
                company: company,
                logoUrl: logoUrl,
                size: 58,
                onDark: false,
                trailingSpacing: 0,
              ),
            ),
          )
        else
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.20 : 0.11),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: accent.withValues(alpha: 0.24),
              ),
            ),
            child: Icon(
              Icons.work_outline_rounded,
              size: 24,
              color: accent,
            ),
          ),
        Positioned(
          right: -4,
          bottom: -4,
          child: AnimatedBuilder(
            animation: badgeAnimation,
            builder: (context, child) {
              final scale = (0.55 + (0.45 * badgeAnimation.value))
                  .clamp(0.0, 1.15);
              return Transform.scale(scale: scale, child: child);
            },
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: accent,
                shape: BoxShape.circle,
                border: Border.all(color: surfaceBg, width: 2.2),
              ),
              child: const Icon(
                Icons.fact_check_rounded,
                size: 11.5,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MetaMiniChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isDark;
  final Color textColor;

  const _MetaMiniChip({
    required this.icon,
    required this.label,
    required this.isDark,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: context.palette.accent.withValues(alpha: isDark ? 0.16 : 0.09),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: context.palette.accent.withValues(alpha: isDark ? 0.30 : 0.22),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: context.palette.accent),
          const SizedBox(width: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : context.palette.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
