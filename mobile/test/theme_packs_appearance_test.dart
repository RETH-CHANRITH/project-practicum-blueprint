import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:jobmatch_app/data/models/app_theme_pack.dart';
import 'package:jobmatch_app/data/services/theme_pack_cache_service.dart';
import 'package:jobmatch_app/features/profile/providers/preferences_provider.dart';
import 'package:jobmatch_app/features/profile/widgets/profile_themes_sheet.dart';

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

final Uint8List _tinyPngBytes = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

class _FakeThemePackCacheService extends ThemePackCacheService {
  final Map<String, Uint8List> _diskCache = {};
  int downloadCalls = 0;

  @override
  Future<List<AppThemePack>> fetchCatalog() async => AppThemePack.defaultCatalog;

  @override
  Future<Uint8List?> readCachedWallpaper(String packId) async =>
      _diskCache[packId];

  @override
  Future<Uint8List?> downloadWallpaper(
    AppThemePack pack, {
    void Function(double progress)? onProgress,
  }) async {
    downloadCalls++;
    onProgress?.call(0.5);
    onProgress?.call(1.0);
    _diskCache[pack.id] = _tinyPngBytes;
    return _tinyPngBytes;
  }
}

void main() {
  test(
      'cultural theme packs are isolated per userId and stay independent of Light/Dark mode',
      () async {
    final storage = _InMemorySecureStorage();
    final fakeCache = _FakeThemePackCacheService();
    final prefs = PreferencesProvider(
      storage: storage,
      themePackService: fakeCache,
    );
    await prefs.load();
    await prefs.loadForUser(10);

    expect(prefs.activeThemePackId, 'classic');
    expect(prefs.themeMode, ThemeMode.light);
    expect(prefs.accentOption.key, 'blue');

    final khmerHeritage = AppThemePack.byId('khmer_heritage');
    expect(khmerHeritage.builtIn, isTrue);
    expect(khmerHeritage.hasLocalAsset, isTrue);
    expect(prefs.isThemePackDownloaded(khmerHeritage.id), isTrue);

    await prefs.selectThemePack(khmerHeritage);
    expect(fakeCache.downloadCalls, 0); // Zero cloud downloads needed!
    expect(prefs.activeThemePackId, 'khmer_heritage');
    // Theme pack MUST NOT hijack Light/Dark mode OR Accent Color!
    expect(prefs.themeMode, ThemeMode.light);
    expect(prefs.accentOption.key, 'blue');

    // Selecting Dots or Golden Land leaves user's Accent Color & Light/Dark mode untouched
    await prefs.selectThemePack(AppThemePack.byId('dots'));
    expect(prefs.activeThemePackId, 'dots');
    expect(prefs.accentOption.key, 'blue');
    expect(prefs.themeMode, ThemeMode.light);

    final goldenLand = AppThemePack.byId('golden_land');
    await prefs.selectThemePack(goldenLand);
    expect(prefs.activeThemePackId, 'golden_land');
    expect(prefs.themeMode, ThemeMode.light);
    expect(prefs.accentOption.key, 'blue');

    // User switches to Dark Mode manually via Appearance -> both persist together
    await prefs.setThemeMode(ThemeMode.dark);
    expect(prefs.themeMode, ThemeMode.dark);
    expect(prefs.activeThemePackId, 'golden_land');

    // Logout resets to clean classic Light defaults
    prefs.syncWithUserId(null);
    expect(prefs.activeThemePackId, 'classic');
    expect(prefs.themeMode, ThemeMode.light);

    // User 20 starts clean with zero bleed from User 10
    await prefs.loadForUser(20);
    expect(prefs.activeThemePackId, 'classic');
    expect(prefs.themeMode, ThemeMode.light);

    // User 10 logs back in -> restores Golden Land + Dark Mode cleanly
    prefs.syncWithUserId(null);
    await prefs.loadForUser(10);
    expect(prefs.activeThemePackId, 'golden_land');
    expect(prefs.themeMode, ThemeMode.dark);
    expect(prefs.activeThemePack.hasLocalAsset, isTrue);
  });

  testWidgets(
      'ProfileThemesSheet renders dedicated Themes-only floating card cleanly on 360px',
      (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final storage = _InMemorySecureStorage();
    final fakeCache = _FakeThemePackCacheService();
    final prefs = PreferencesProvider(
      storage: storage,
      themePackService: fakeCache,
    );
    await prefs.loadForUser(1);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: prefs,
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () => ProfileThemesSheet.show(ctx),
                  child: const Text('Open Themes'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Themes'));
    await tester.pumpAndSettle();

    // Pure Themes-only floating card (NO Dark Mode / Homescreen / Accessibility tabs)
    expect(find.text('Themes'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('LIVE PREVIEW'), findsOneWidget);
    expect(find.text('CAMBODIAN THEMES'), findsOneWidget);
    expect(find.text('Dark Mode'), findsNothing);
    expect(find.text('Homescreen'), findsNothing);
    expect(find.text('Accessibility'), findsNothing);

    // Mini-phone cards ready instantly with ZERO cloud download icons
    expect(find.text('Khmer Heritage'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_download_outlined), findsNothing);

    // Tap Khmer Heritage -> live preview updates & CTA is instant Apply (no download!)
    await tester.tap(find.text('Khmer Heritage'));
    await tester.pumpAndSettle();
    expect(find.text('Reset'), findsOneWidget);
    expect(find.text('Apply Khmer Heritage Theme'), findsOneWidget);

    // Tap CTA -> applies instantaneously and dismisses floating card cleanly
    await tester.tap(find.text('Apply Khmer Heritage Theme'));
    await tester.pumpAndSettle();
    expect(prefs.activeThemePackId, 'khmer_heritage');
    expect(tester.takeException(), isNull);
  });
}
