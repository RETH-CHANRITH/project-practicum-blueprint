import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jobmatch_app/features/profile/providers/preferences_provider.dart';
import 'package:jobmatch_app/shared/models/season_atmosphere_mode.dart';

class _InMemorySecureStorage extends FlutterSecureStorage {
  final Map<String, String> _data = {};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      _data[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      _data.remove(key);
    } else {
      _data[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _data.remove(key);
  }
}

void main() {
  test('all preferences follow each userId strictly with zero cross-account bleed',
      () async {
    final storage = _InMemorySecureStorage();
    final prefs = PreferencesProvider(storage: storage);
    await prefs.load();

    // User 1 customizes ALL settings (Dark, Snow, Khmer, Emerald, Large, Notif OFF, Angkor Twilight)
    await prefs.loadForUser(101);
    await prefs.setThemeMode(ThemeMode.dark);
    await prefs.setSeasonMode(SeasonAtmosphereMode.snow);
    await prefs.setLanguage('km');
    await prefs.setAccentColor('emerald');
    await prefs.setTextScale(1.10);
    await prefs.setJobNotifications(false);
    await prefs.setProfileBanner('angkor_twilight');

    expect(prefs.themeMode, ThemeMode.dark);
    expect(prefs.seasonMode, SeasonAtmosphereMode.snow);
    expect(prefs.languageCode, 'km');
    expect(prefs.accentOption.key, 'emerald');
    expect(prefs.textScale, 1.10);
    expect(prefs.jobNotificationsEnabled, isFalse);
    expect(prefs.profileBannerKey, 'angkor_twilight');

    // User 1 logs out -> clean neutral defaults for Login/Register
    prefs.syncWithUserId(null);
    expect(prefs.themeMode, ThemeMode.light);
    expect(prefs.seasonMode, SeasonAtmosphereMode.off);
    expect(prefs.languageCode, 'en');
    expect(prefs.accentOption.key, 'blue');
    expect(prefs.textScale, 1.00);
    expect(prefs.jobNotificationsEnabled, isTrue);
    expect(prefs.profileBannerKey, 'aurora');

    // Brand-new User 2 registers -> 100% clean defaults, zero bleed from User 1
    await prefs.loadForUser(202);
    expect(prefs.themeMode, ThemeMode.light);
    expect(prefs.seasonMode, SeasonAtmosphereMode.off);
    expect(prefs.languageCode, 'en');
    expect(prefs.accentOption.key, 'blue');
    expect(prefs.textScale, 1.00);
    expect(prefs.jobNotificationsEnabled, isTrue);
    expect(prefs.profileBannerKey, 'aurora');

    // User 1 logs back in -> every single preference restores cleanly
    prefs.syncWithUserId(null);
    await prefs.loadForUser(101);
    expect(prefs.themeMode, ThemeMode.dark);
    expect(prefs.seasonMode, SeasonAtmosphereMode.snow);
    expect(prefs.languageCode, 'km');
    expect(prefs.accentOption.key, 'emerald');
    expect(prefs.textScale, 1.10);
    expect(prefs.jobNotificationsEnabled, isFalse);
    expect(prefs.profileBannerKey, 'angkor_twilight');
  });
}
