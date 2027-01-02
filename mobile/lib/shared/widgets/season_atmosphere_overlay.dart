import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';
import '../../data/models/app_theme_pack.dart';
import '../../features/home/widgets/home_theme_backdrop.dart';
import '../../features/profile/providers/preferences_provider.dart';
import '../models/season_atmosphere_mode.dart';
import 'season_atmosphere_painter.dart';

/// Shared lightweight animation clock driven by [SeasonAtmosphereOverlay]'s
/// single [Ticker] so surface effects (like dripping raindrops on [SnowCapOverlay])
/// animate in sync at 60/120fps without creating extra per-card Tickers.
class SeasonAtmosphereClock {
  static final ValueNotifier<double> elapsed = ValueNotifier<double>(0.0);
}

/// Shared GPU-repaint listenable holding live frame state for background
/// [SeasonAtmosphereBackdrop] painters. Using [ChangeNotifier] as `CustomPaint.repaint`
/// eliminates 60/120fps root widget rebuilds while supporting simultaneous
/// dual-layer cross-fading when switching seasons.
class _SeasonFrameController extends ChangeNotifier {
  double elapsedSeconds = 0.0;
  SeasonAtmosphereMode activeMode = SeasonAtmosphereMode.off;
  SeasonAtmosphereMode prevMode = SeasonAtmosphereMode.off;
  double activeAlpha = 0.0;
  double prevAlpha = 0.0;
  double keyboardDampen = 1.0;
  bool isDark = false;
  bool hasCulturalTheme = false;

  bool get hasVisibleLayer =>
      (activeMode != SeasonAtmosphereMode.off && activeAlpha > 0.005) ||
      (prevMode != SeasonAtmosphereMode.off && prevAlpha > 0.005);

  void emitFrame() => notifyListeners();
}

class _SeasonBackdropScope extends InheritedWidget {
  final _SeasonFrameController controller;
  final bool isSeasonVisible;
  final bool hasCulturalTheme;

  const _SeasonBackdropScope({
    required this.controller,
    required this.isSeasonVisible,
    required this.hasCulturalTheme,
    required super.child,
  });

  static _SeasonBackdropScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<_SeasonBackdropScope>();
  }

  @override
  bool updateShouldNotify(_SeasonBackdropScope oldWidget) {
    return oldWidget.isSeasonVisible != isSeasonVisible ||
        oldWidget.hasCulturalTheme != hasCulturalTheme ||
        oldWidget.controller != controller;
  }
}

/// Root controller for Cambodia seasonal live-wallpaper atmospheres.
///
/// - Runs a single 60/120fps [Ticker] ONLY while an atmosphere is active or
///   fading out (0% CPU/GPU usage when Off).
/// - Performs a smooth simultaneous cross-fade when switching between
///   Off, Auto (Cambodia), Rainy, Dry, and Snow.
/// - NEVER draws over foreground cards, text, buttons, or bottom navigation:
///   actual rendering happens strictly in the BACK layer via
///   [SeasonAtmosphereBackdrop].
class SeasonAtmosphereOverlay extends StatefulWidget {
  final Widget child;

  const SeasonAtmosphereOverlay({super.key, required this.child});

  /// Returns `Colors.transparent` when a live seasonal or cultural theme
  /// backdrop is mounted behind a tab/screen so the background layer shines
  /// cleanly behind cards, or [fallback] when neither is active.
  static Color scaffoldColor(BuildContext context, Color fallback) {
    final scope = _SeasonBackdropScope.maybeOf(context);
    return ((scope?.isSeasonVisible ?? false) ||
            (scope?.hasCulturalTheme ?? false))
        ? Colors.transparent
        : fallback;
  }

  static bool isVisible(BuildContext context) {
    return _SeasonBackdropScope.maybeOf(context)?.isSeasonVisible ?? false;
  }

  static bool hasCulturalTheme(BuildContext context) {
    return _SeasonBackdropScope.maybeOf(context)?.hasCulturalTheme ?? false;
  }

  @override
  State<SeasonAtmosphereOverlay> createState() =>
      _SeasonAtmosphereOverlayState();
}

class _SeasonAtmosphereOverlayState extends State<SeasonAtmosphereOverlay>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker;
  final _SeasonFrameController _frame = _SeasonFrameController();
  Duration _lastElapsed = Duration.zero;
  double _lastDropletClockEmit = 0.0;
  bool _isAppPaused = false;

  SeasonAtmosphereMode _targetMode = SeasonAtmosphereMode.off;
  bool _keyboardOpen = false;
  bool _reportedVisible = false;

  static const double _fadeInSpeed = 2.1; // ~0.48s smooth ease-in
  static const double _fadeOutSpeed = 2.4; // ~0.42s smooth ease-out
  // Throttle card-edge rain droplet repaints to ~30fps so ProMotion 120Hz
  // displays stay cool & battery-friendly while droplets glide smoothly.
  static const double _dropletEmitIntervalSec = 1.0 / 30.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_onTick);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _isAppPaused = true;
      _stopTicker();
    } else if (state == AppLifecycleState.resumed) {
      _isAppPaused = false;
      if (_targetMode != SeasonAtmosphereMode.off || _frame.hasVisibleLayer) {
        _ensureTickerRunning();
      }
    }
  }

  void _onTick(Duration elapsed) {
    final rawDt = _lastElapsed == Duration.zero
        ? 0.016
        : (elapsed - _lastElapsed).inMicroseconds / 1000000.0;
    _lastElapsed = elapsed;
    final dt = rawDt.clamp(0.001, 0.05);

    _frame.elapsedSeconds += dt;
    if (_frame.activeMode == SeasonAtmosphereMode.rainy ||
        _frame.prevMode == SeasonAtmosphereMode.rainy) {
      if (_frame.elapsedSeconds - _lastDropletClockEmit >=
          _dropletEmitIntervalSec) {
        _lastDropletClockEmit = _frame.elapsedSeconds;
        SeasonAtmosphereClock.elapsed.value = _frame.elapsedSeconds;
      }
    }

    // Simultaneous cross-fade: previous season fades out while new season fades in
    if (_frame.prevAlpha > 0.0) {
      _frame.prevAlpha = (_frame.prevAlpha - dt * _fadeOutSpeed).clamp(0.0, 1.0);
      if (_frame.prevAlpha <= 0.005) {
        _frame.prevAlpha = 0.0;
        _frame.prevMode = SeasonAtmosphereMode.off;
      }
    }

    if (_frame.activeMode != SeasonAtmosphereMode.off) {
      if (_frame.activeAlpha < 1.0) {
        _frame.activeAlpha =
            (_frame.activeAlpha + dt * _fadeInSpeed).clamp(0.0, 1.0);
      }
    } else if (_frame.activeAlpha > 0.0) {
      _frame.activeAlpha =
          (_frame.activeAlpha - dt * _fadeOutSpeed).clamp(0.0, 1.0);
    }

    // Smoothly soften weather effect while typing (Search / keyboard open)
    final targetDampen = _keyboardOpen ? 0.42 : 1.0;
    if ((_frame.keyboardDampen - targetDampen).abs() > 0.005) {
      _frame.keyboardDampen +=
          (targetDampen - _frame.keyboardDampen) * (dt * 7.5).clamp(0.0, 1.0);
    } else {
      _frame.keyboardDampen = targetDampen;
    }

    final nowVisible = _frame.hasVisibleLayer;
    _frame.emitFrame();

    if (!nowVisible && _targetMode == SeasonAtmosphereMode.off) {
      _stopTicker();
    }

    if (nowVisible != _reportedVisible && mounted) {
      _reportedVisible = nowVisible;
      setState(() {});
    }
  }

  void _ensureTickerRunning() {
    if (_isAppPaused) return;
    if (!_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    }
  }

  void _stopTicker() {
    if (_ticker.isActive) {
      _ticker.stop();
      _lastElapsed = Duration.zero;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    SeasonAtmosphereMode nextMode = SeasonAtmosphereMode.off;
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    bool hasCulturalTheme = false;
    try {
      final prefs = context.watch<PreferencesProvider>();
      nextMode = prefs.effectiveSeasonMode;
      isDark = prefs.isDarkMode;
      hasCulturalTheme = prefs.hasActiveCulturalTheme;
    } catch (_) {
      // Safe fallback in isolated widget tests without PreferencesProvider.
    }

    _keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 40.0;
    final frameStyleChanged =
        _frame.isDark != isDark || _frame.hasCulturalTheme != hasCulturalTheme;
    _frame.isDark = isDark;
    _frame.hasCulturalTheme = hasCulturalTheme;
    if (frameStyleChanged && _frame.hasVisibleLayer) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _frame.emitFrame();
      });
    }

    if (nextMode != _targetMode) {
      final outgoingMode = _frame.activeMode;
      final outgoingAlpha = _frame.activeAlpha;
      _targetMode = nextMode;

      // Move current visible layer to `prev` for simultaneous cross-fade
      if (outgoingMode != SeasonAtmosphereMode.off && outgoingAlpha > 0.01) {
        _frame.prevMode = outgoingMode;
        _frame.prevAlpha = outgoingAlpha;
      }
      _frame.activeMode = nextMode;
      _frame.activeAlpha = 0.0;

      if (nextMode != SeasonAtmosphereMode.off || _frame.hasVisibleLayer) {
        _reportedVisible = true;
        _ensureTickerRunning();
      }
    } else if (_frame.activeMode != SeasonAtmosphereMode.off &&
        !_ticker.isActive) {
      _reportedVisible = true;
      _ensureTickerRunning();
    }

    return _SeasonBackdropScope(
      controller: _frame,
      isSeasonVisible: _reportedVisible || _frame.hasVisibleLayer,
      hasCulturalTheme: hasCulturalTheme,
      child: widget.child,
    );
  }
}

/// Pure BACK-LAYER live seasonal & cultural theme wallpaper widget.
///
/// Place as the FIRST child inside a screen/shell [Stack] so cultural themes
/// (Khmer Heritage, Bon Om Touk, Pchum Ben, Golden Land, Khmer New Year, Retro,
/// Dots) and seasonal weather (Rainy, Dry, Snow) glide smoothly BEHIND every
/// card, search bar, chip, button, and bottom navigation bar without ever
/// overwriting the user's Accent Color or Dark/Light Mode.
class SeasonAtmosphereBackdrop extends StatelessWidget {
  const SeasonAtmosphereBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = _SeasonBackdropScope.maybeOf(context);
    AppThemePack? activePack;
    Uint8List? activeWallpaper;
    try {
      final prefs = context.watch<PreferencesProvider>();
      activePack = prefs.activeThemePack;
      activeWallpaper = prefs.activeThemeWallpaperBytes;
    } catch (_) {}

    final showSeason = scope != null && scope.isSeasonVisible;
    if (activePack == null && !showSeason) {
      return const SizedBox.shrink();
    }

    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (activePack != null)
              HomeThemeBackdrop(
                pack: activePack,
                wallpaperBytes: activeWallpaper,
              ),
            if (showSeason)
              RepaintBoundary(
                child: CustomPaint(
                  painter: _DualSeasonBackdropPainter(scope.controller),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DualSeasonBackdropPainter extends CustomPainter {
  final _SeasonFrameController controller;

  _DualSeasonBackdropPainter(this.controller) : super(repaint: controller);

  @override
  void paint(Canvas canvas, Size size) {
    final dampen = controller.keyboardDampen;

    // 1. Outgoing season layer (smooth ease-out curve)
    if (controller.prevMode != SeasonAtmosphereMode.off &&
        controller.prevAlpha > 0.005) {
      final easedPrev = Curves.easeOutCubic.transform(controller.prevAlpha);
      SeasonAtmospherePainter(
        mode: controller.prevMode,
        elapsedSeconds: controller.elapsedSeconds,
        intensity: (easedPrev * dampen).clamp(0.0, 1.0),
        isDark: controller.isDark,
        hasCulturalTheme: controller.hasCulturalTheme,
      ).paint(canvas, size);
    }

    // 2. Incoming / active season layer (smooth ease-out curve)
    if (controller.activeMode != SeasonAtmosphereMode.off &&
        controller.activeAlpha > 0.005) {
      final easedActive = Curves.easeOutCubic.transform(controller.activeAlpha);
      SeasonAtmospherePainter(
        mode: controller.activeMode,
        elapsedSeconds: controller.elapsedSeconds,
        intensity: (easedActive * dampen).clamp(0.0, 1.0),
        isDark: controller.isDark,
        hasCulturalTheme: controller.hasCulturalTheme,
      ).paint(canvas, size);
    }
  }

  @override
  bool shouldRepaint(covariant _DualSeasonBackdropPainter oldDelegate) {
    return oldDelegate.controller != controller;
  }
}
