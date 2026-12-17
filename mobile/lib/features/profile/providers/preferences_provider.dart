import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../shared/models/season_atmosphere_mode.dart';

/// Preset accent color option for JobMatch appearance customization.
class AccentColorOption {
  final String key;
  final String label;
  final Color color;
  final Color deepColor;
  final Color lightColor;

  const AccentColorOption({
    required this.key,
    required this.label,
    required this.color,
    required this.deepColor,
    required this.lightColor,
  });
}

/// Manages and persists candidate app preferences:
///   - Job Notifications toggle (ON / OFF)
///   - App Language preference ('en' English / 'km' ភាសាខ្មែរ)
///   - Theme Mode ('light' / 'dark')
///   - Accent Color ('blue', 'emerald', 'indigo', 'coral', 'amber')
///   - Font Size scale (0.90 Small, 1.00 Default, 1.12 Large, 1.22 Extra Large)
class PreferencesProvider extends ChangeNotifier {
  static const _notifKey = 'pref_job_notifications';
  static const _langKey = 'pref_language_code';
  static const _themeKey = 'pref_theme_mode';
  static const _accentKey = 'pref_accent_color';
  static const _bannerKey = 'pref_profile_banner';
  static const _bannerCustomKey = 'pref_profile_banner_custom_b64';
  static const _scaleKey = 'pref_text_scale';
  static const _seasonKey = 'pref_season_atmosphere';

  static const List<AccentColorOption> accentOptions = [
    AccentColorOption(
      key: 'blue',
      label: 'Blue',
      color: Color(0xFF0072FF),
      deepColor: Color(0xFF063BB0),
      lightColor: Color(0xFF2B82FF),
    ),
    AccentColorOption(
      key: 'sky',
      label: 'Sky',
      color: Color(0xFF0EA5E9),
      deepColor: Color(0xFF0369A1),
      lightColor: Color(0xFF38BDF8),
    ),
    AccentColorOption(
      key: 'teal',
      label: 'Teal',
      color: Color(0xFF14B8A6),
      deepColor: Color(0xFF0F766E),
      lightColor: Color(0xFF2DD4BF),
    ),
    AccentColorOption(
      key: 'emerald',
      label: 'Emerald',
      color: Color(0xFF10B981),
      deepColor: Color(0xFF047857),
      lightColor: Color(0xFF34D399),
    ),
    AccentColorOption(
      key: 'indigo',
      label: 'Indigo',
      color: Color(0xFF6366F1),
      deepColor: Color(0xFF3730A3),
      lightColor: Color(0xFF818CF8),
    ),
    AccentColorOption(
      key: 'violet',
      label: 'Violet',
      color: Color(0xFF8B5CF6),
      deepColor: Color(0xFF5B21B6),
      lightColor: Color(0xFFA78BFA),
    ),
    AccentColorOption(
      key: 'magenta',
      label: 'Orchid',
      color: Color(0xFFD946EF),
      deepColor: Color(0xFF9D174D),
      lightColor: Color(0xFFE879F9),
    ),
    AccentColorOption(
      key: 'coral',
      label: 'Coral',
      color: Color(0xFFF43F5E),
      deepColor: Color(0xFFBE123C),
      lightColor: Color(0xFFFB7185),
    ),
    AccentColorOption(
      key: 'orange',
      label: 'Sunset',
      color: Color(0xFFF97316),
      deepColor: Color(0xFFC2410C),
      lightColor: Color(0xFFFB923C),
    ),
    AccentColorOption(
      key: 'amber',
      label: 'Amber',
      color: Color(0xFFF59E0B),
      deepColor: Color(0xFFB45309),
      lightColor: Color(0xFFFBBF24),
    ),
  ];

  static const List<({double scale, String label})> fontSizeOptions = [
    (scale: 0.90, label: 'Small'),
    (scale: 1.00, label: 'Default'),
    (scale: 1.10, label: 'Large'),
    (scale: 1.20, label: 'XL'),
  ];

  final FlutterSecureStorage _storage;

  bool _jobNotificationsEnabled = true;
  String _languageCode = 'en';
  ThemeMode _themeMode = ThemeMode.light;
  String _accentColorKey = 'blue';
  String _profileBannerKey = 'aurora';
  Uint8List? _customBannerBytes;
  int? _activeBannerUserId;
  double _textScale = 1.00;
  SeasonAtmosphereMode _seasonMode = SeasonAtmosphereMode.off;
  SeasonAtmosphereMode? _previewSeasonMode;
  bool _loaded = false;
  Timer? _autoThemeTimer;
  bool _lastAutoNight = isCambodiaNight();

  /// Returns true during Cambodia nighttime (6:00 PM – 5:59 AM ICT, UTC+7).
  static bool isCambodiaNight({DateTime? utcNow}) {
    final ict = (utcNow ?? DateTime.now().toUtc()).add(const Duration(hours: 7));
    return ict.hour < 6 || ict.hour >= 18;
  }

  PreferencesProvider({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  bool get jobNotificationsEnabled => _jobNotificationsEnabled;
  String get languageCode => _languageCode;
  bool get isKhmer => _languageCode == 'km';
  String get languageLabel => isKhmer ? 'ភាសាខ្មែរ' : 'English';
  bool get isDarkMode => effectiveThemeMode == ThemeMode.dark;
  bool get isSystemMode => _themeMode == ThemeMode.system;
  ThemeMode get themeMode => _themeMode;

  /// Resolved theme mode applied to MaterialApp:
  /// - Light / Dark: fixed user choice
  /// - System (Auto): real-time Cambodia time (Light 6 AM–6 PM, Dark 6 PM–6 AM ICT)
  ThemeMode get effectiveThemeMode {
    if (_themeMode == ThemeMode.system) {
      return isCambodiaNight() ? ThemeMode.dark : ThemeMode.light;
    }
    return _themeMode;
  }

  void _syncAutoThemeTimer() {
    _autoThemeTimer?.cancel();
    _autoThemeTimer = null;
    if (_themeMode != ThemeMode.system) return;
    _lastAutoNight = isCambodiaNight();
    _autoThemeTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      final nowNight = isCambodiaNight();
      if (nowNight != _lastAutoNight) {
        _lastAutoNight = nowNight;
        notifyListeners();
      }
    });
  }

  @override
  void dispose() {
    _autoThemeTimer?.cancel();
    super.dispose();
  }

  AccentColorOption get accentOption => accentOptions.firstWhere(
        (o) => o.key == _accentColorKey,
        orElse: () => accentOptions.first,
      );
  Color get accentColor => accentOption.color;
  String get profileBannerKey => _profileBannerKey;
  Uint8List? get customBannerBytes =>
      _profileBannerKey == 'custom' ? _customBannerBytes : null;
  bool get hasCustomBanner =>
      _profileBannerKey == 'custom' && _customBannerBytes != null;
  double get textScale => _textScale;
  SeasonAtmosphereMode get seasonMode => _seasonMode;
  SeasonAtmosphereMode get effectiveSeasonMode =>
      (_previewSeasonMode ?? _seasonMode).resolveEffective();

  String get seasonModeLabel => switch (_seasonMode) {
        SeasonAtmosphereMode.auto => 'Auto',
        SeasonAtmosphereMode.rainy => 'Rainy',
        SeasonAtmosphereMode.dry => 'Dry',
        SeasonAtmosphereMode.snow => 'Snow',
        SeasonAtmosphereMode.off => 'Off',
      };

  String get fontSizeLabel {
    for (final opt in fontSizeOptions) {
      if ((opt.scale - _textScale).abs() < 0.02) return opt.label;
    }
    return 'Default';
  }

  String get themeModeLabel => switch (_themeMode) {
        ThemeMode.dark => 'Dark',
        ThemeMode.system => 'Auto',
        ThemeMode.light => 'Light',
      };

  String get appearanceSummary =>
      '$themeModeLabel • ${accentOption.label} • $fontSizeLabel';

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final notifRaw = await _storage.read(key: _notifKey);
      if (notifRaw != null) _jobNotificationsEnabled = notifRaw == 'true';

      final langRaw = await _storage.read(key: _langKey);
      if (langRaw == 'en' || langRaw == 'km') _languageCode = langRaw!;

      final themeRaw = await _storage.read(key: _themeKey);
      if (themeRaw == 'dark') {
        _themeMode = ThemeMode.dark;
      } else if (themeRaw == 'system') {
        _themeMode = ThemeMode.system;
      } else if (themeRaw == 'light') {
        _themeMode = ThemeMode.light;
      }
      _syncAutoThemeTimer();

      final accentRaw = await _storage.read(key: _accentKey);
      if (accentRaw != null && accentOptions.any((o) => o.key == accentRaw)) {
        _accentColorKey = accentRaw;
      }

      final scaleRaw = await _storage.read(key: _scaleKey);
      final parsedScale = double.tryParse(scaleRaw ?? '');
      if (parsedScale != null && parsedScale >= 0.85 && parsedScale <= 1.30) {
        _textScale = parsedScale;
      }

      final seasonRaw = await _storage.read(key: _seasonKey);
      if (seasonRaw != null) {
        _seasonMode = SeasonAtmosphereMode.fromKey(seasonRaw);
      }
      notifyListeners();
    } catch (_) {
      // Safe fallback in isolated widget tests.
    }
  }

  Future<void> setJobNotifications(bool enabled) async {
    if (_jobNotificationsEnabled == enabled) return;
    _jobNotificationsEnabled = enabled;
    notifyListeners();
    try {
      await _storage.write(key: _notifKey, value: enabled.toString());
    } catch (_) {}
  }

  Future<void> setLanguage(String code) async {
    if (code != 'en' && code != 'km') return;
    if (_languageCode == code) return;
    _languageCode = code;
    notifyListeners();
    try {
      await _storage.write(key: _langKey, value: code);
    } catch (_) {}
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    _syncAutoThemeTimer();
    notifyListeners();
    final value = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
    };
    try {
      await _storage.write(key: _themeKey, value: value);
    } catch (_) {}
  }

  Future<void> setDarkMode(bool enabled) =>
      setThemeMode(enabled ? ThemeMode.dark : ThemeMode.light);

  Future<void> setAccentColor(String key) async {
    if (!accentOptions.any((o) => o.key == key)) return;
    if (_accentColorKey == key) return;
    _accentColorKey = key;
    notifyListeners();
    try {
      await _storage.write(key: _accentKey, value: key);
    } catch (_) {}
  }

  String _bannerKeyFor(int? userId) =>
      userId != null && userId > 0 ? '${_bannerKey}_user_$userId' : _bannerKey;

  String _customBannerKeyFor(int? userId) => userId != null && userId > 0
      ? '${_bannerCustomKey}_user_$userId'
      : _bannerCustomKey;

  String _seasonKeyFor(int? userId) =>
      userId != null && userId > 0 ? '${_seasonKey}_user_$userId' : _seasonKey;

  /// Loads the Profile Background (template + optional custom photo) strictly
  /// for [userId], preventing any banner bleed across different accounts.
  Future<void> loadBannerForUser(int userId) async {
    if (userId <= 0 || _activeBannerUserId == userId) return;
    _activeBannerUserId = userId;
    _profileBannerKey = 'aurora';
    _customBannerBytes = null;
    notifyListeners();

    try {
      final bannerRaw = await _storage.read(key: _bannerKeyFor(userId));
      final customB64 = await _storage.read(key: _customBannerKeyFor(userId));
      final userSeasonRaw = await _storage.read(key: _seasonKeyFor(userId));
      if (_activeBannerUserId != userId) return;

      if (userSeasonRaw != null && userSeasonRaw.isNotEmpty) {
        _seasonMode = SeasonAtmosphereMode.fromKey(userSeasonRaw);
      }

      _profileBannerKey =
          (bannerRaw != null && bannerRaw.isNotEmpty) ? bannerRaw : 'aurora';
      if (customB64 != null && customB64.isNotEmpty) {
        try {
          _customBannerBytes = base64Decode(customB64);
        } catch (_) {
          _customBannerBytes = null;
        }
      } else {
        _customBannerBytes = null;
      }
      notifyListeners();
    } catch (_) {}
  }

  /// Clears in-memory Profile Background on logout while keeping each user's
  /// saved background safely persisted under their own userId key.
  void clearBannerMemory() {
    _activeBannerUserId = null;
    _profileBannerKey = 'aurora';
    _customBannerBytes = null;
    notifyListeners();
  }

  Future<void> setProfileBanner(String key) async {
    if (_profileBannerKey == key) return;
    _profileBannerKey = key;
    notifyListeners();
    try {
      await _storage.write(
        key: _bannerKeyFor(_activeBannerUserId),
        value: key,
      );
    } catch (_) {}
  }

  Future<void> setCustomBannerBytes(Uint8List bytes) async {
    _customBannerBytes = bytes;
    _profileBannerKey = 'custom';
    notifyListeners();
    try {
      await Future.wait([
        _storage.write(
          key: _customBannerKeyFor(_activeBannerUserId),
          value: base64Encode(bytes),
        ),
        _storage.write(
          key: _bannerKeyFor(_activeBannerUserId),
          value: 'custom',
        ),
      ]);
    } catch (_) {}
  }

  Future<void> clearCustomBanner() async {
    _customBannerBytes = null;
    if (_profileBannerKey == 'custom') {
      _profileBannerKey = 'aurora';
    }
    notifyListeners();
    try {
      await Future.wait([
        _storage.delete(key: _customBannerKeyFor(_activeBannerUserId)),
        _storage.write(
          key: _bannerKeyFor(_activeBannerUserId),
          value: _profileBannerKey,
        ),
      ]);
    } catch (_) {}
  }

  /// Updates text scale in memory immediately for smooth real-time preview
  /// across the entire app while the user drags the Font Size slider.
  void previewTextScale(double scale) {
    final clamped = scale.clamp(0.90, 1.20);
    if ((_textScale - clamped).abs() < 0.005) return;
    _textScale = clamped;
    notifyListeners();
  }

  Future<void> setTextScale(double scale) async {
    final clamped = scale.clamp(0.90, 1.20);
    final changed = (_textScale - clamped).abs() >= 0.005;
    _textScale = clamped;
    if (changed) notifyListeners();
    try {
      await _storage.write(key: _scaleKey, value: clamped.toStringAsFixed(2));
    } catch (_) {}
  }

  /// Temporarily previews a season live across the app while the Season picker
  /// sheet is open, before the user taps Apply.
  void previewSeasonMode(SeasonAtmosphereMode? mode) {
    if (_previewSeasonMode == mode) return;
    _previewSeasonMode = mode;
    notifyListeners();
  }

  Future<void> setSeasonMode(SeasonAtmosphereMode mode) async {
    _previewSeasonMode = null;
    if (_seasonMode == mode) {
      notifyListeners();
      return;
    }
    _seasonMode = mode;
    notifyListeners();
    try {
      await Future.wait([
        _storage.write(
          key: _seasonKeyFor(_activeBannerUserId),
          value: mode.key,
        ),
        _storage.write(key: _seasonKey, value: mode.key),
      ]);
    } catch (_) {}
  }
}
