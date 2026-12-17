import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';
import '../../features/profile/providers/preferences_provider.dart';
import '../models/season_atmosphere_mode.dart';
import 'season_atmosphere_painter.dart';

/// Shared lightweight animation clock driven by [SeasonAtmosphereOverlay]'s
/// single [Ticker] so surface effects (like dripping raindrops) animate in sync
/// at 60/120fps without creating extra per-card Tickers.
class SeasonAtmosphereClock {
  static final ValueNotifier<double> elapsed = ValueNotifier<double>(0.0);
}

/// Full-app live-wallpaper seasonal atmosphere overlay.
///
/// - Smoothly cross-fades when switching between Off, Auto (Cambodia), Rainy,
///   Dry, and Snow.
/// - Runs a 60/120fps [Ticker] ONLY while an atmosphere is visible (stops
///   completely when Off for 0% CPU/GPU usage).
/// - Automatically softens intensity while the keyboard is open (e.g., Search)
///   so text input and results stay crisp and readable.
/// - Wrapped in [IgnorePointer] + [RepaintBoundary] so touches and scrolling
///   are never blocked and the app UI underneath never repaints unnecessarily.
class SeasonAtmosphereOverlay extends StatefulWidget {
  final Widget child;

  const SeasonAtmosphereOverlay({super.key, required this.child});

  @override
  State<SeasonAtmosphereOverlay> createState() =>
      _SeasonAtmosphereOverlayState();
}

class _SeasonAtmosphereOverlayState extends State<SeasonAtmosphereOverlay>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _elapsedSeconds = 0.0;
  Duration _lastElapsed = Duration.zero;

  SeasonAtmosphereMode _renderedMode = SeasonAtmosphereMode.off;
  SeasonAtmosphereMode _targetMode = SeasonAtmosphereMode.off;
  double _fadeValue = 0.0;
  double _keyboardDampen = 1.0;
  bool _keyboardOpen = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
  }

  void _onTick(Duration elapsed) {
    final rawDt = _lastElapsed == Duration.zero
        ? 0.016
        : (elapsed - _lastElapsed).inMicroseconds / 1000000.0;
    _lastElapsed = elapsed;
    final dt = rawDt.clamp(0.001, 0.05);

    _elapsedSeconds += dt;
    if (_renderedMode == SeasonAtmosphereMode.rainy) {
      SeasonAtmosphereClock.elapsed.value = _elapsedSeconds;
    }

    // Smooth cross-fade when switching modes or toggling off
    if (_renderedMode != _targetMode) {
      // Fade out current mode first, then swap and fade in target mode
      _fadeValue = (_fadeValue - dt * 3.4).clamp(0.0, 1.0);
      if (_fadeValue <= 0.005) {
        _renderedMode = _targetMode;
        if (_renderedMode == SeasonAtmosphereMode.off) {
          _stopTicker();
          setState(() {});
          return;
        }
      }
    } else if (_renderedMode != SeasonAtmosphereMode.off) {
      if (_fadeValue < 1.0) {
        _fadeValue = (_fadeValue + dt * 2.2).clamp(0.0, 1.0);
      }
    }

    // Smoothly soften weather effect while typing (Search / keyboard open)
    final targetDampen = _keyboardOpen ? 0.36 : 1.0;
    if ((_keyboardDampen - targetDampen).abs() > 0.005) {
      _keyboardDampen +=
          (targetDampen - _keyboardDampen) * (dt * 7.5).clamp(0.0, 1.0);
    } else {
      _keyboardDampen = targetDampen;
    }

    if (mounted) {
      setState(() {});
    }
  }

  void _ensureTickerRunning() {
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
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    SeasonAtmosphereMode nextMode = SeasonAtmosphereMode.off;
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    try {
      final prefs = context.watch<PreferencesProvider>();
      nextMode = prefs.effectiveSeasonMode;
      isDark = prefs.isDarkMode;
    } catch (_) {
      // Safe fallback in isolated widget tests without PreferencesProvider.
    }

    _keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 40.0;

    if (nextMode != _targetMode) {
      _targetMode = nextMode;
      if (_renderedMode == SeasonAtmosphereMode.off &&
          _targetMode != SeasonAtmosphereMode.off) {
        _renderedMode = _targetMode;
        _fadeValue = 0.0;
      }
      if (_targetMode != SeasonAtmosphereMode.off || _fadeValue > 0.005) {
        _ensureTickerRunning();
      }
    } else if (_renderedMode != SeasonAtmosphereMode.off && !_ticker.isActive) {
      _ensureTickerRunning();
    }

    final activeIntensity = (_fadeValue * _keyboardDampen).clamp(0.0, 1.0);
    final shouldPaint =
        _renderedMode != SeasonAtmosphereMode.off && activeIntensity > 0.005;

    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (shouldPaint)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: SeasonAtmospherePainter(
                    mode: _renderedMode,
                    elapsedSeconds: _elapsedSeconds,
                    intensity: activeIntensity,
                    isDark: isDark,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
