import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../core/utils/job_formatters.dart';
import '../../../data/models/job_model.dart';
import '../../../shared/widgets/company_avatar.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/snow_cap_overlay.dart';
import 'suggested_card_notch_clipper.dart';

enum _SwipeIntent { undecided, horizontal, down, reverseUp }

/// Interactive circular stacked deck covering all scraped jobs:
/// smoothly auto-rotates top-to-down with subtle 3D perspective and supports
/// silky-smooth up, down, left, and right swipes inside a scroll view.
class SuggestedJobsDeck extends StatefulWidget {
  final List<({JobModel job, int? matchScore})> items;
  final bool Function(int jobId) isBookmarked;
  final ValueChanged<JobModel> onViewJob;
  final ValueChanged<JobModel> onBookmarkToggle;
  final ValueChanged<int>? onIndexChanged;
  final bool autoRotate;
  final Duration autoRotateInterval;

  const SuggestedJobsDeck({
    super.key,
    required this.items,
    required this.isBookmarked,
    required this.onViewJob,
    required this.onBookmarkToggle,
    this.onIndexChanged,
    this.autoRotate = true,
    this.autoRotateInterval = const Duration(milliseconds: 3000),
  });

  @override
  State<SuggestedJobsDeck> createState() => _SuggestedJobsDeckState();
}

class _SuggestedJobsDeckState extends State<SuggestedJobsDeck>
    with SingleTickerProviderStateMixin {
  static const double _verticalLoopDistance = 95.0;
  static const double _reverseUpDistance = 95.0;
  static const double _horizontalThrowX = 410.0;

  late final AnimationController _animController;
  Animation<Offset>? _offsetAnimation;
  VoidCallback? _onAnimComplete;
  Timer? _autoTimer;

  int _activeIndex = 0;
  Offset _dragOffset = Offset.zero;
  Offset _gestureDelta = Offset.zero;
  _SwipeIntent _intent = _SwipeIntent.undecided;
  bool _isDragging = false;
  bool _tickerActive = true;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(vsync: this)
      ..addListener(() {
        if (_offsetAnimation != null && mounted) {
          setState(() => _dragOffset = _offsetAnimation!.value);
        }
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && _onAnimComplete != null) {
          final callback = _onAnimComplete!;
          _onAnimComplete = null;
          callback();
        }
      });
    _scheduleAutoRotate();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.valuesOf(context).enabled;
    if (enabled != _tickerActive) {
      _tickerActive = enabled;
      if (_tickerActive) {
        _scheduleAutoRotate();
      } else {
        _autoTimer?.cancel();
      }
    }
  }

  @override
  void didUpdateWidget(covariant SuggestedJobsDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_activeIndex >= widget.items.length && widget.items.isNotEmpty) {
      _activeIndex = 0;
      _dragOffset = Offset.zero;
      _gestureDelta = Offset.zero;
      _intent = _SwipeIntent.undecided;
    }
    if (oldWidget.items.length != widget.items.length ||
        oldWidget.autoRotate != widget.autoRotate) {
      _scheduleAutoRotate();
    }
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _animController.dispose();
    super.dispose();
  }

  void _scheduleAutoRotate() {
    _autoTimer?.cancel();
    if (!widget.autoRotate ||
        widget.items.length <= 1 ||
        _isDragging ||
        !_tickerActive) {
      return;
    }
    _autoTimer = Timer(widget.autoRotateInterval, _runAutoRotateStep);
  }

  void _runAutoRotateStep() {
    if (!mounted ||
        !widget.autoRotate ||
        widget.items.length <= 1 ||
        _isDragging ||
        !_tickerActive) {
      return;
    }
    setState(() {
      _intent = _SwipeIntent.down;
    });
    _animateAdvance(
      targetOffset: const Offset(0, _verticalLoopDistance),
      duration: const Duration(milliseconds: 760),
      curve: const Cubic(0.22, 1.0, 0.36, 1.0),
    );
  }

  void _handleDragStart(DragStartDetails details) {
    _autoTimer?.cancel();
    _animController.stop();
    _onAnimComplete = null;
    setState(() {
      _isDragging = true;
      _dragOffset = Offset.zero;
      _gestureDelta = Offset.zero;
      _intent = _SwipeIntent.undecided;
    });
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    setState(() {
      _dragOffset += details.delta;
      _gestureDelta += details.delta;

      if (_intent == _SwipeIntent.undecided && _gestureDelta.distance >= 8.0) {
        if (_gestureDelta.dx.abs() >= _gestureDelta.dy.abs() * 0.85) {
          _intent = _SwipeIntent.horizontal;
        } else if (_gestureDelta.dy < 0) {
          _intent = _SwipeIntent.reverseUp;
        } else {
          _intent = _SwipeIntent.down;
        }
      }
    });
  }

  void _handleDragEnd(DragEndDetails details) {
    if (widget.items.length <= 1) {
      _springBack();
      return;
    }

    final velocity = details.velocity.pixelsPerSecond;
    final resolvedIntent = _intent != _SwipeIntent.undecided
        ? _intent
        : (_dragOffset.dx.abs() >= _dragOffset.dy.abs() * 0.85
            ? _SwipeIntent.horizontal
            : (_dragOffset.dy < -4
                ? _SwipeIntent.reverseUp
                : _SwipeIntent.down));

    setState(() {
      _isDragging = false;
      _intent = resolvedIntent;
    });

    if (resolvedIntent == _SwipeIntent.horizontal) {
      if (_dragOffset.dx.abs() > 52 || velocity.dx.abs() > 340) {
        HapticFeedback.lightImpact();
        final dirSign = _dragOffset.dx.abs() > 4
            ? _dragOffset.dx.sign
            : (velocity.dx != 0 ? velocity.dx.sign : 1.0);
        _animateAdvance(
          targetOffset: Offset(dirSign * _horizontalThrowX, _dragOffset.dy * 0.5),
          duration: const Duration(milliseconds: 310),
          curve: const Cubic(0.20, 0.90, 0.25, 1.0),
        );
      } else {
        _springBack();
      }
      return;
    }

    if (resolvedIntent == _SwipeIntent.reverseUp) {
      if (-_dragOffset.dy > 60 || velocity.dy < -420) {
        HapticFeedback.lightImpact();
        _animateReverseToPrevious();
      } else {
        _springBack();
      }
      return;
    }

    // Downward swipe
    if (_dragOffset.dy > 60 || velocity.dy > 420) {
      HapticFeedback.lightImpact();
      _animateAdvance(
        targetOffset: const Offset(0, _verticalLoopDistance),
        duration: const Duration(milliseconds: 360),
        curve: const Cubic(0.22, 1.0, 0.36, 1.0),
      );
    } else {
      _springBack();
    }
  }

  void _handleDragCancel() {
    _isDragging = false;
    if (_dragOffset != Offset.zero) {
      _springBack();
    } else {
      _intent = _SwipeIntent.undecided;
      _scheduleAutoRotate();
    }
  }

  void _animateAdvance({
    required Offset targetOffset,
    required Duration duration,
    required Curve curve,
  }) {
    _animController.duration = duration;
    _offsetAnimation = Tween<Offset>(
      begin: _dragOffset,
      end: targetOffset,
    ).animate(CurvedAnimation(parent: _animController, curve: curve));
    _onAnimComplete = () {
      if (!mounted || widget.items.isEmpty) return;
      final nextIndex = (_activeIndex + 1) % widget.items.length;
      setState(() {
        _activeIndex = nextIndex;
        _dragOffset = Offset.zero;
        _gestureDelta = Offset.zero;
        _isDragging = false;
        _intent = _SwipeIntent.undecided;
      });
      widget.onIndexChanged?.call(nextIndex);
      _scheduleAutoRotate();
    };
    _animController.forward(from: 0);
  }

  void _animateReverseToPrevious() {
    final count = widget.items.length;
    final prevIndex = (_activeIndex - 1 + count) % count;
    _animController.duration = const Duration(milliseconds: 300);
    _offsetAnimation = Tween<Offset>(
      begin: _dragOffset,
      end: const Offset(0, -_reverseUpDistance),
    ).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );
    _onAnimComplete = () {
      if (!mounted || widget.items.isEmpty) return;
      setState(() {
        _activeIndex = prevIndex;
        _dragOffset = Offset.zero;
        _gestureDelta = Offset.zero;
        _isDragging = false;
        _intent = _SwipeIntent.undecided;
      });
      widget.onIndexChanged?.call(prevIndex);
      _scheduleAutoRotate();
    };
    _animController.forward(from: 0);
  }

  void _springBack() {
    _animController.duration = const Duration(milliseconds: 300);
    _offsetAnimation = Tween<Offset>(
      begin: _dragOffset,
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutBack),
    );
    _onAnimComplete = () {
      if (!mounted) return;
      setState(() {
        _dragOffset = Offset.zero;
        _gestureDelta = Offset.zero;
        _isDragging = false;
        _intent = _SwipeIntent.undecided;
      });
      _scheduleAutoRotate();
    };
    _animController.forward(from: 0);
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  Widget _buildBackgroundLayer({
    required int itemIndex,
    required double scale,
    required double translateY,
    required Color tintColor,
    required double tintOpacity,
    double cardOpacity = 1.0,
    double viewJobPillOpacity = 0.0,
  }) {
    final entry = widget.items[itemIndex];
    return Positioned(
      top: 24,
      left: 20,
      right: 20,
      height: 210,
      child: IgnorePointer(
        child: Opacity(
          opacity: cardOpacity.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, translateY),
            child: Transform.scale(
              scale: scale,
              alignment: Alignment.topCenter,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _SuggestedJobCard(
                    key: ValueKey('suggested_bg_${entry.job.id}_$itemIndex'),
                    job: entry.job,
                    matchScore: entry.matchScore,
                    bookmarked: widget.isBookmarked(entry.job.id),
                    viewJobPillOpacity: viewJobPillOpacity,
                    showSnowCap: false,
                    onViewJob: () {},
                    onBookmarkToggle: () {},
                  ),
                  if (tintOpacity > 0.01)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      bottom: 20,
                      child: Opacity(
                        opacity: tintOpacity.clamp(0.0, 1.0),
                        child: ClipPath(
                          clipper: const SuggestedCardNotchClipper(),
                          child: ColoredBox(color: tintColor),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.items.length;
    if (count == 0) return const SizedBox.shrink();

    final isHorizontal = _intent == _SwipeIntent.horizontal ||
        (_intent == _SwipeIntent.undecided &&
            _dragOffset.dx.abs() >= _dragOffset.dy.abs() * 0.85);
    final isReverseUp = _intent == _SwipeIntent.reverseUp ||
        (!isHorizontal &&
            _intent == _SwipeIntent.undecided &&
            _dragOffset.dy < -4);

    final List<Widget> stackChildren;

    if (isReverseUp && count > 1) {
      final p = (-_dragOffset.dy / _reverseUpDistance).clamp(0.0, 1.0);
      final incomingOffsetY =
          _lerp(_reverseUpDistance, 0.0, Curves.easeOutCubic.transform(p));
      final incomingScale = _lerp(0.94, 1.0, p);
      final incomingOpacity = Curves.easeOut.transform(p);
      final prevIndex = (_activeIndex - 1 + count) % count;
      final prevEntry = widget.items[prevIndex];

      final incomingTransform = Matrix4.identity()
        ..setEntry(3, 2, 0.0011)
        ..rotateX(0.14 * (1 - p));

      stackChildren = [
        if (count >= 3)
          _buildBackgroundLayer(
            itemIndex: (_activeIndex + 2) % count,
            scale: _lerp(0.86, 0.80, p),
            translateY: _lerp(-22.0, -28.0, p),
            tintColor: const Color(0xFFC5DEFF),
            tintOpacity: 0.85,
            cardOpacity: 1.0 - p,
          ),
        _buildBackgroundLayer(
          itemIndex: (_activeIndex + 1) % count,
          scale: _lerp(0.93, 0.86, p),
          translateY: _lerp(-12.0, -22.0, p),
          tintColor: const Color(0xFF91C2FF),
          tintOpacity: _lerp(0.65, 0.85, p),
        ),
        _buildBackgroundLayer(
          itemIndex: _activeIndex,
          scale: _lerp(1.0, 0.93, p),
          translateY: _lerp(0.0, -12.0, p),
          tintColor: const Color(0xFF91C2FF),
          tintOpacity: _lerp(0.0, 0.65, p),
        ),
        Positioned(
          top: 24,
          left: 20,
          right: 20,
          height: 210,
          child: Opacity(
            opacity: incomingOpacity.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, incomingOffsetY),
              child: Transform(
                alignment: Alignment.center,
                transform: incomingTransform,
                child: Transform.scale(
                  scale: incomingScale,
                  child: _SuggestedJobCard(
                    key: ValueKey('suggested_rev_${prevEntry.job.id}_$prevIndex'),
                    job: prevEntry.job,
                    matchScore: prevEntry.matchScore,
                    bookmarked: widget.isBookmarked(prevEntry.job.id),
                    onViewJob: () => widget.onViewJob(prevEntry.job),
                    onBookmarkToggle: () =>
                        widget.onBookmarkToggle(prevEntry.job),
                  ),
                ),
              ),
            ),
          ),
        ),
      ];
    } else {
      final p = isHorizontal
          ? (_dragOffset.dx.abs() / 155.0).clamp(0.0, 1.0)
          : (_dragOffset.dy.abs() / _verticalLoopDistance).clamp(0.0, 1.0);

      final double frontOpacity;
      if (isHorizontal) {
        final dxAbs = _dragOffset.dx.abs();
        frontOpacity =
            dxAbs <= 160 ? 1.0 : (1.0 - ((dxAbs - 160) / 250)).clamp(0.0, 1.0);
      } else {
        frontOpacity =
            (1.0 - Curves.easeInOut.transform((p / 0.85).clamp(0.0, 1.0)))
                .clamp(0.0, 1.0);
      }

      final frontScale = isHorizontal ? 1.0 : _lerp(1.0, 0.93, p);
      final frontVisualOffset = isHorizontal
          ? Offset(_dragOffset.dx, _dragOffset.dy * 0.45)
          : _dragOffset;
      final frontTransform = Matrix4.identity()..setEntry(3, 2, 0.0011);
      if (isHorizontal) {
        final zTilt = ((_dragOffset.dx / 340.0) * 0.17).clamp(-0.18, 0.18);
        final yTilt = ((_dragOffset.dx / 340.0) * 0.10).clamp(-0.12, 0.12);
        frontTransform
          ..rotateZ(zTilt)
          ..rotateY(yTilt);
      } else {
        frontTransform.rotateX(-0.16 * p);
      }

      final frontEntry = widget.items[_activeIndex];

      stackChildren = [
        if (count >= 3 && p > 0.01)
          _buildBackgroundLayer(
            itemIndex: (_activeIndex + 3) % count,
            scale: _lerp(0.80, 0.86, p),
            translateY: _lerp(-28.0, -22.0, p),
            tintColor: const Color(0xFFC5DEFF),
            tintOpacity: _lerp(0.92, 0.85, p),
            cardOpacity: p,
          ),
        if (count >= 3)
          _buildBackgroundLayer(
            itemIndex: (_activeIndex + 2) % count,
            scale: _lerp(0.86, 0.93, p),
            translateY: _lerp(-22.0, -12.0, p),
            tintColor: const Color(0xFFC5DEFF),
            tintOpacity: _lerp(0.85, 0.65, p),
          ),
        if (count >= 2)
          _buildBackgroundLayer(
            itemIndex: (_activeIndex + 1) % count,
            scale: _lerp(0.93, 1.0, p),
            translateY: _lerp(-12.0, 0.0, p),
            tintColor: const Color(0xFF91C2FF),
            tintOpacity: _lerp(0.65, 0.0, p),
            viewJobPillOpacity: p,
          ),
        Positioned(
          top: 24,
          left: 20,
          right: 20,
          height: 210,
          child: Opacity(
            opacity: frontOpacity,
            child: Transform.translate(
              offset: frontVisualOffset,
              child: Transform(
                alignment: Alignment.center,
                transform: frontTransform,
                child: Transform.scale(
                  scale: frontScale,
                  child: _SuggestedJobCard(
                    key: ValueKey(
                      'suggested_front_${frontEntry.job.id}_$_activeIndex',
                    ),
                    job: frontEntry.job,
                    matchScore: frontEntry.matchScore,
                    bookmarked: widget.isBookmarked(frontEntry.job.id),
                    onViewJob: () => widget.onViewJob(frontEntry.job),
                    onBookmarkToggle: () =>
                        widget.onBookmarkToggle(frontEntry.job),
                  ),
                ),
              ),
            ),
          ),
        ),
      ];
    }

    final deck = SizedBox(
      height: 244,
      child: Stack(
        clipBehavior: Clip.none,
        children: stackChildren,
      ),
    );

    if (count <= 1) return deck;

    // Single persistent outer RawGestureDetector ensures PanGestureRecognizer
    // never unmounts or cancels mid-swipe when cards advance or change modes.
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        PanGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
          () => PanGestureRecognizer()
            ..gestureSettings = const DeviceGestureSettings(touchSlop: 5.0),
          (instance) {
            instance
              ..onStart = _handleDragStart
              ..onUpdate = _handleDragUpdate
              ..onEnd = _handleDragEnd
              ..onCancel = _handleDragCancel;
          },
        ),
      },
      child: deck,
    );
  }
}

class _SuggestedJobCard extends StatelessWidget {
  final JobModel job;
  final int? matchScore;
  final bool bookmarked;
  final double viewJobPillOpacity;
  final bool showSnowCap;
  final VoidCallback onViewJob;
  final VoidCallback onBookmarkToggle;

  const _SuggestedJobCard({
    super.key,
    required this.job,
    required this.matchScore,
    required this.bookmarked,
    this.viewJobPillOpacity = 1.0,
    this.showSnowCap = true,
    required this.onViewJob,
    required this.onBookmarkToggle,
  });

  List<String> get _tags {
    final skills = job.skills.take(2).toList();
    return <String?>[
      ...skills,
      if (skills.isEmpty) cleanJobCategory(job.jobCategory),
      formatJobType(job.jobType),
      formatWorkArrangement(job.workArrangement) ?? job.location,
    ].whereType<String>().take(3).toList();
  }

  bool get _hasDisclosedSalary =>
      job.salaryMin != null || job.salaryMax != null;

  String get _periodSuffix {
    if (!_hasDisclosedSalary) return '';
    final period = job.salaryPeriod;
    return '/ ${period == null || period == 'monthly' ? 'month' : period}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tags = _tags;
    final cardTop = p.accent;
    final cardBottom = Color.lerp(p.accent, const Color(0xFF0A1628), 0.24)!;
    final tagFill = Colors.white.withValues(alpha: 0.18);

    final notchedCard = CustomPaint(
      painter: SuggestedCardNotchShadowPainter(
        shadowColor: p.accent.withValues(alpha: p.isDark ? 0.22 : 0.28),
        blurSigma: 12,
        offset: const Offset(0, 8),
      ),
      child: ClipPath(
        clipper: const SuggestedCardNotchClipper(),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [cardTop, cardBottom],
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CompanyAvatar(
                            company: job.company,
                            logoUrl: job.companyLogoUrl,
                            size: 50,
                            onDark: true,
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  job.company,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.caption.copyWith(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white.withValues(alpha: 0.86),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  job.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.bodyMedium.copyWith(
                                    fontSize: 16.5,
                                    height: 1.2,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (matchScore != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.secondary,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '$matchScore%',
                                    style: AppTextStyles.caption.copyWith(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 4),
                              PressScale(
                                onTap: onBookmarkToggle,
                                pressedScale: 0.85,
                                child: Padding(
                                  padding: const EdgeInsets.all(2),
                                  child: Icon(
                                    bookmarked
                                        ? Icons.favorite_rounded
                                        : Icons.favorite_border_rounded,
                                    size: 21,
                                    color: Colors.white.withValues(alpha: 0.92),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          for (int i = 0; i < tags.length; i++)
                            Flexible(
                              fit: FlexFit.loose,
                              child: Container(
                                margin: EdgeInsets.only(
                                  right: i < tags.length - 1 ? 7 : 0,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: tagFill,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  tags[i],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.caption.copyWith(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const Spacer(),
                      Padding(
                        padding: const EdgeInsets.only(right: 164),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Flexible(
                              child: Text(
                                _hasDisclosedSalary
                                    ? job.formattedSalary
                                    : context.l10n.salaryNegotiable,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.h3.copyWith(
                                  fontSize: _hasDisclosedSalary ? 17.5 : 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            if (_periodSuffix.isNotEmpty) ...[
                              const SizedBox(width: 4),
                              Text(
                                _periodSuffix,
                                style: AppTextStyles.caption.copyWith(
                                  fontSize: 11.5,
                                  color: Colors.white.withValues(alpha: 0.82),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );

    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.90,
      maxScaleFactor: 1.12,
      child: GestureDetector(
      onTap: onViewJob,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Notched vibrant accent card body with matching contour shadow
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            bottom: 20,
            child: showSnowCap
                ? SnowCapOverlay(
                    borderRadius: 24,
                    thickness: 4.8,
                    horizontalInset: 16,
                    seed: job.id + 41,
                    child: notchedCard,
                  )
                : notchedCard,
          ),
          // Floating `View Job` pill nested inside the bottom-right cutout
          if (viewJobPillOpacity > 0.01)
            Positioned(
              right: 40,
              bottom: 0,
              width: 130,
              height: 40,
              child: Opacity(
                opacity: viewJobPillOpacity.clamp(0.0, 1.0),
                child: PressScale(
                  onTap: onViewJob,
                  pressedScale: 0.94,
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.border),
                      boxShadow: [
                        BoxShadow(
                          color: p.shadowColor,
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          context.l10n.viewJob,
                          style: AppTextStyles.bodyMedium.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: p.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.north_east_rounded,
                          size: 15,
                          color: p.textPrimary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
    );
  }
}
