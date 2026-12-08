import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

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
  static const _scaleKey = 'pref_text_scale';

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
  bool _isDarkMode = false;
  String _accentColorKey = 'blue';
  double _textScale = 1.00;
  bool _loaded = false;

  PreferencesProvider({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  bool get jobNotificationsEnabled => _jobNotificationsEnabled;
  String get languageCode => _languageCode;
  bool get isKhmer => _languageCode == 'km';
  String get languageLabel => isKhmer ? 'ភាសាខ្មែរ' : 'English';
  bool get isDarkMode => _isDarkMode;
  ThemeMode get themeMode => _isDarkMode ? ThemeMode.dark : ThemeMode.light;

  AccentColorOption get accentOption => accentOptions.firstWhere(
        (o) => o.key == _accentColorKey,
        orElse: () => accentOptions.first,
      );
  Color get accentColor => accentOption.color;
  double get textScale => _textScale;

  String get fontSizeLabel {
    for (final opt in fontSizeOptions) {
      if ((opt.scale - _textScale).abs() < 0.02) return opt.label;
    }
    return 'Default';
  }

  String get appearanceSummary =>
      '${_isDarkMode ? 'Dark' : 'Light'} • ${accentOption.label} • $fontSizeLabel';

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final notifRaw = await _storage.read(key: _notifKey);
      if (notifRaw != null) _jobNotificationsEnabled = notifRaw == 'true';

      final langRaw = await _storage.read(key: _langKey);
      if (langRaw == 'en' || langRaw == 'km') _languageCode = langRaw!;

      final themeRaw = await _storage.read(key: _themeKey);
      if (themeRaw != null) _isDarkMode = themeRaw == 'dark';

      final accentRaw = await _storage.read(key: _accentKey);
      if (accentRaw != null && accentOptions.any((o) => o.key == accentRaw)) {
        _accentColorKey = accentRaw;
      }

      final scaleRaw = await _storage.read(key: _scaleKey);
      final parsedScale = double.tryParse(scaleRaw ?? '');
      if (parsedScale != null && parsedScale >= 0.85 && parsedScale <= 1.30) {
        _textScale = parsedScale;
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

  Future<void> setDarkMode(bool enabled) async {
    if (_isDarkMode == enabled) return;
    _isDarkMode = enabled;
    notifyListeners();
    try {
      await _storage.write(key: _themeKey, value: enabled ? 'dark' : 'light');
    } catch (_) {}
  }

  Future<void> setAccentColor(String key) async {
    if (!accentOptions.any((o) => o.key == key)) return;
    if (_accentColorKey == key) return;
    _accentColorKey = key;
    notifyListeners();
    try {
      await _storage.write(key: _accentKey, value: key);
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
}
