import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../data/models/app_theme_pack.dart';
import '../../../data/services/theme_pack_cache_service.dart';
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
  static const _themePackKey = 'pref_theme_pack_id';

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
  final ThemePackCacheService _themePackService;

  bool _jobNotificationsEnabled = true;
  String _languageCode = 'en';
  ThemeMode _themeMode = ThemeMode.light;
  String _accentColorKey = 'blue';
  String _activeThemePackId = 'classic';
  List<AppThemePack> _themePacks = List<AppThemePack>.from(
    AppThemePack.defaultCatalog,
  );
  final Set<String> _downloadedThemeIds = {'classic', 'dots'};
  final Map<String, Uint8List> _cachedThemeWallpapers = {};
  final Map<String, double> _themeDownloadProgress = {};
  bool _themeCatalogLoaded = false;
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
    final ict = (utcNow ?? DateTime.now().toUtc()).add(
      const Duration(hours: 7),
    );
    return ict.hour < 6 || ict.hour >= 18;
  }

  PreferencesProvider({
    FlutterSecureStorage? storage,
    ThemePackCacheService? themePackService,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _themePackService = themePackService ?? ThemePackCacheService();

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

  AccentColorOption get accentOption {
    return accentOptions.firstWhere(
      (o) => o.key == _accentColorKey,
      orElse: () => accentOptions.first,
    );
  }

  Color get accentColor => accentOption.color;
  String get activeThemePackId => _activeThemePackId;
  AppThemePack get activeThemePack =>
      AppThemePack.byId(_activeThemePackId, _themePacks);
  List<AppThemePack> get themePacks => List.unmodifiable(_themePacks);
  bool isThemePackDownloaded(String id) {
    final pack = AppThemePack.byId(id, _themePacks);
    return pack.builtIn ||
        pack.hasLocalAsset ||
        _downloadedThemeIds.contains(id);
  }

  double? themeDownloadProgress(String id) => _themeDownloadProgress[id];
  Uint8List? cachedWallpaperFor(String id) => _cachedThemeWallpapers[id];
  Uint8List? get activeThemeWallpaperBytes => _activeThemePackId == 'classic'
      ? null
      : _cachedThemeWallpapers[_activeThemePackId];
  bool get hasActiveCulturalTheme => _activeThemePackId != 'classic';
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
    // Clean neutral defaults before any account is authenticated.
    // Every preference is strictly user-scoped via [loadForUser(userId)].
    _syncAutoThemeTimer();
  }

  String _notifKeyFor(int? userId) =>
      userId != null && userId > 0 ? '${_notifKey}_user_$userId' : _notifKey;

  String _langKeyFor(int? userId) =>
      userId != null && userId > 0 ? '${_langKey}_user_$userId' : _langKey;

  String _scaleKeyFor(int? userId) =>
      userId != null && userId > 0 ? '${_scaleKey}_user_$userId' : _scaleKey;

  Future<void> setJobNotifications(bool enabled) async {
    if (_jobNotificationsEnabled == enabled) return;
    _jobNotificationsEnabled = enabled;
    notifyListeners();
    if (_activeBannerUserId == null || _activeBannerUserId! <= 0) return;
    unawaited(
      _storage
          .write(
            key: _notifKeyFor(_activeBannerUserId),
            value: enabled.toString(),
          )
          .catchError((_) {}),
    );
  }

  Future<void> setLanguage(String code) async {
    if (code != 'en' && code != 'km') return;
    if (_languageCode == code) return;
    _languageCode = code;
    notifyListeners();
    if (_activeBannerUserId == null || _activeBannerUserId! <= 0) return;
    unawaited(
      _storage
          .write(key: _langKeyFor(_activeBannerUserId), value: code)
          .catchError((_) {}),
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    _syncAutoThemeTimer();
    notifyListeners();
    if (_activeBannerUserId == null || _activeBannerUserId! <= 0) return;
    final value = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
    };
    unawaited(
      _storage
          .write(key: _themeKeyFor(_activeBannerUserId), value: value)
          .catchError((_) {}),
    );
  }

  Future<void> setDarkMode(bool enabled) =>
      setThemeMode(enabled ? ThemeMode.dark : ThemeMode.light);

  Future<void> setAccentColor(String key) async {
    if (!accentOptions.any((o) => o.key == key)) return;
    if (_accentColorKey == key) return;
    _accentColorKey = key;
    notifyListeners();
    if (_activeBannerUserId == null || _activeBannerUserId! <= 0) return;
    unawaited(
      _storage
          .write(key: _accentKeyFor(_activeBannerUserId), value: key)
          .catchError((_) {}),
    );
  }

  String _themePackKeyFor(int? userId) => userId != null && userId > 0
      ? '${_themePackKey}_user_$userId'
      : _themePackKey;

  /// Fetches remote theme pack metadata from FastAPI `GET /api/v1/themes` and
  /// scans local disk cache so already-downloaded themes show instant Ready state.
  Future<void> fetchThemeCatalog({bool force = false}) async {
    if (_themeCatalogLoaded && !force) return;
    _themeCatalogLoaded = true;
    final catalog = await _themePackService.fetchCatalog();
    _themePacks = catalog;
    for (final pack in catalog) {
      if (pack.builtIn) {
        _downloadedThemeIds.add(pack.id);
      } else {
        final bytes = await _themePackService.readCachedWallpaper(pack.id);
        if (bytes != null) {
          _downloadedThemeIds.add(pack.id);
          _cachedThemeWallpapers[pack.id] = bytes;
        }
      }
    }
    notifyListeners();
  }

  /// Downloads [pack]'s wallpaper from FastAPI with live progress updates, caches
  /// it locally for offline reuse, and applies the theme strictly for the current user.
  Future<bool> downloadAndApplyThemePack(
    AppThemePack pack, {
    bool applyImmediately = true,
  }) async {
    if (_themeDownloadProgress.containsKey(pack.id)) return false;

    if (!pack.builtIn && !_downloadedThemeIds.contains(pack.id)) {
      _themeDownloadProgress[pack.id] = 0.08;
      notifyListeners();

      final bytes = await _themePackService.downloadWallpaper(
        pack,
        onProgress: (p) {
          _themeDownloadProgress[pack.id] = p;
          notifyListeners();
        },
      );
      _themeDownloadProgress.remove(pack.id);

      if (bytes == null) {
        notifyListeners();
        return false;
      }
      _cachedThemeWallpapers[pack.id] = bytes;
      _downloadedThemeIds.add(pack.id);
      if (!applyImmediately) {
        notifyListeners();
        return true;
      }
    }

    if (applyImmediately) {
      await selectThemePack(pack);
    }
    return true;
  }

  /// Applies a built-in or already-downloaded [pack] immediately for the active
  /// user, keeping Light/Dark/Auto mode and Accent Color strictly independent.
  Future<void> selectThemePack(AppThemePack pack) async {
    _activeThemePackId = pack.id;

    if (!pack.builtIn && _cachedThemeWallpapers[pack.id] == null) {
      final cached = await _themePackService.readCachedWallpaper(pack.id);
      if (cached != null) {
        _cachedThemeWallpapers[pack.id] = cached;
        _downloadedThemeIds.add(pack.id);
      }
    }

    notifyListeners();

    if (_activeBannerUserId == null || _activeBannerUserId! <= 0) return;
    unawaited(
      _storage
          .write(key: _themePackKeyFor(_activeBannerUserId), value: pack.id)
          .catchError((_) {}),
    );
  }

  String _themeKeyFor(int? userId) =>
      userId != null && userId > 0 ? '${_themeKey}_user_$userId' : _themeKey;

  String _accentKeyFor(int? userId) =>
      userId != null && userId > 0 ? '${_accentKey}_user_$userId' : _accentKey;

  String _bannerKeyFor(int? userId) =>
      userId != null && userId > 0 ? '${_bannerKey}_user_$userId' : _bannerKey;

  String _customBannerKeyFor(int? userId) => userId != null && userId > 0
      ? '${_bannerCustomKey}_user_$userId'
      : _bannerCustomKey;

  String _seasonKeyFor(int? userId) =>
      userId != null && userId > 0 ? '${_seasonKey}_user_$userId' : _seasonKey;

  /// Syncs preferences whenever the authenticated user changes (login,
  /// registration, session restore, or logout).
  void syncWithUserId(int? userId) {
    if (userId == null || userId <= 0) {
      if (_activeBannerUserId != null) {
        clearBannerMemory();
      }
      return;
    }
    if (_activeBannerUserId != userId) {
      loadForUser(userId);
    }
  }

  /// Backward-compatible alias for [loadForUser].
  Future<void> loadBannerForUser(int userId) => loadForUser(userId);

  /// Loads ALL per-user preferences strictly for [userId]:
  /// notifications, language, theme, accent color, font scale, season, and
  /// profile cover. Brand-new accounts always start with clean defaults
  /// (Light Mode, Blue, Off, English, 1.0x, Notifications ON, Aurora) with
  /// zero bleed from any prior account on the device.
  Future<void> loadForUser(int userId) async {
    if (userId <= 0 || _activeBannerUserId == userId) return;
    _activeBannerUserId = userId;
    _jobNotificationsEnabled = true;
    _languageCode = 'en';
    _themeMode = ThemeMode.light;
    _accentColorKey = 'blue';
    _activeThemePackId = 'classic';
    _textScale = 1.00;
    _seasonMode = SeasonAtmosphereMode.off;
    _previewSeasonMode = null;
    _profileBannerKey = 'aurora';
    _customBannerBytes = null;
    _syncAutoThemeTimer();
    notifyListeners();

    try {
      final results = await Future.wait([
        _storage.read(key: _notifKeyFor(userId)),
        _storage.read(key: _langKeyFor(userId)),
        _storage.read(key: _themeKeyFor(userId)),
        _storage.read(key: _accentKeyFor(userId)),
        _storage.read(key: _scaleKeyFor(userId)),
        _storage.read(key: _seasonKeyFor(userId)),
        _storage.read(key: _bannerKeyFor(userId)),
        _storage.read(key: _customBannerKeyFor(userId)),
        _storage.read(key: _themePackKeyFor(userId)),
      ]);
      if (_activeBannerUserId != userId) return;

      final notifRaw = results[0];
      _jobNotificationsEnabled = notifRaw == null ? true : notifRaw == 'true';

      final langRaw = results[1];
      _languageCode = (langRaw == 'en' || langRaw == 'km') ? langRaw! : 'en';

      final userThemeRaw = results[2];
      if (userThemeRaw == 'dark') {
        _themeMode = ThemeMode.dark;
      } else if (userThemeRaw == 'system') {
        _themeMode = ThemeMode.system;
      } else {
        _themeMode = ThemeMode.light;
      }
      _syncAutoThemeTimer();

      final userAccentRaw = results[3];
      _accentColorKey =
          (userAccentRaw != null &&
              accentOptions.any((o) => o.key == userAccentRaw))
          ? userAccentRaw
          : 'blue';

      final scaleRaw = results[4];
      final parsedScale = double.tryParse(scaleRaw ?? '');
      _textScale =
          (parsedScale != null && parsedScale >= 0.85 && parsedScale <= 1.30)
          ? parsedScale
          : 1.00;

      final userSeasonRaw = results[5];
      _seasonMode = (userSeasonRaw != null && userSeasonRaw.isNotEmpty)
          ? SeasonAtmosphereMode.fromKey(userSeasonRaw)
          : SeasonAtmosphereMode.off;

      final bannerRaw = results[6];
      _profileBannerKey = (bannerRaw != null && bannerRaw.isNotEmpty)
          ? bannerRaw
          : 'aurora';

      final customB64 = results[7];
      if (customB64 != null && customB64.isNotEmpty) {
        try {
          _customBannerBytes = base64Decode(customB64);
        } catch (_) {
          _customBannerBytes = null;
        }
      } else {
        _customBannerBytes = null;
      }

      final savedPackId = results[8];
      if (savedPackId != null && savedPackId.isNotEmpty) {
        _activeThemePackId = savedPackId;
        final pack = AppThemePack.byId(savedPackId, _themePacks);
        if (savedPackId != 'classic' &&
            !pack.hasLocalAsset &&
            _cachedThemeWallpapers[savedPackId] == null) {
          final cached = await _themePackService.readCachedWallpaper(
            savedPackId,
          );
          if (_activeBannerUserId != userId) return;
          if (cached != null) {
            _cachedThemeWallpapers[savedPackId] = cached;
            _downloadedThemeIds.add(savedPackId);
          } else if (!pack.builtIn) {
            unawaited(
              _themePackService.downloadWallpaper(pack).then((bytes) {
                if (bytes != null && _activeBannerUserId == userId) {
                  _cachedThemeWallpapers[savedPackId] = bytes;
                  _downloadedThemeIds.add(savedPackId);
                  notifyListeners();
                }
              }),
            );
          }
        }
      }
      notifyListeners();
    } catch (_) {}
  }

  /// Clears in-memory user preferences on logout (resetting back to clean
  /// defaults for Login/Register & any new account) while preserving each
  /// user's saved preferences under their own `userId` keys.
  void clearBannerMemory() {
    _activeBannerUserId = null;
    _jobNotificationsEnabled = true;
    _languageCode = 'en';
    _themeMode = ThemeMode.light;
    _accentColorKey = 'blue';
    _activeThemePackId = 'classic';
    _textScale = 1.00;
    _seasonMode = SeasonAtmosphereMode.off;
    _previewSeasonMode = null;
    _profileBannerKey = 'aurora';
    _customBannerBytes = null;
    _syncAutoThemeTimer();
    notifyListeners();
  }

  Future<void> setProfileBanner(String key) async {
    if (_profileBannerKey == key) return;
    _profileBannerKey = key;
    notifyListeners();
    try {
      await _storage.write(key: _bannerKeyFor(_activeBannerUserId), value: key);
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
    if (_activeBannerUserId == null || _activeBannerUserId! <= 0) return;
    unawaited(
      _storage
          .write(
            key: _scaleKeyFor(_activeBannerUserId),
            value: clamped.toStringAsFixed(2),
          )
          .catchError((_) {}),
    );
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
    if (_activeBannerUserId == null || _activeBannerUserId! <= 0) return;
    unawaited(
      _storage
          .write(key: _seasonKeyFor(_activeBannerUserId), value: mode.key)
          .catchError((_) {}),
    );
  }
}
