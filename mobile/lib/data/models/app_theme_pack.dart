import 'package:flutter/material.dart';
import '../../core/config/app_config.dart';
import '../../features/profile/providers/preferences_provider.dart';

/// Immutable model representing a built-in or on-demand downloadable
/// Cambodian cultural / lifestyle App Theme Pack (EP-46 `GET /api/v1/themes`).
class AppThemePack {
  final String id;
  final String name;
  final String nameKh;
  final String category;
  final bool builtIn;
  final bool isDarkTheme;
  final Color accentColor;
  final Color accentDeepColor;
  final Color accentLightColor;
  final Color surfaceTintColor;
  final List<Color> gradientColors;
  final String? assetPath;
  final String? wallpaperUrl;
  final int sizeKb;

  const AppThemePack({
    required this.id,
    required this.name,
    required this.nameKh,
    required this.category,
    required this.builtIn,
    required this.isDarkTheme,
    required this.accentColor,
    required this.accentDeepColor,
    required this.accentLightColor,
    required this.surfaceTintColor,
    required this.gradientColors,
    this.assetPath,
    this.wallpaperUrl,
    this.sizeKb = 0,
  });

  bool get isClassic => id == 'classic';
  bool get hasLocalAsset => assetPath != null && assetPath!.isNotEmpty;
  bool get hasWallpaper =>
      hasLocalAsset || (wallpaperUrl != null && wallpaperUrl!.isNotEmpty);

  static const Map<String, String> bundledAssetPaths = {
    'khmer_heritage': 'assets/themes/khmer_heritage.jpg',
    'bon_om_touk': 'assets/themes/bon_om_touk.jpg',
    'pchum_ben': 'assets/themes/pchum_ben.jpg',
    'golden_land': 'assets/themes/golden_land.jpg',
    'khmer_new_year': 'assets/themes/khmer_new_year.jpg',
    'retro': 'assets/themes/retro.jpg',
  };

  String localizedName({required bool isKhmer}) => isKhmer ? nameKh : name;

  AccentColorOption toAccentOption() => AccentColorOption(
        key: 'theme_$id',
        label: name,
        color: accentColor,
        deepColor: accentDeepColor,
        lightColor: accentLightColor,
      );

  /// Resolves relative `/static/themes/...` URLs against the active API origin.
  String? get resolvedWallpaperUrl {
    final raw = wallpaperUrl?.trim();
    if (raw == null || raw.isEmpty) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
    final apiUri = Uri.tryParse(AppConfig.apiBaseUrl);
    if (apiUri == null || !apiUri.hasScheme) return raw;
    final origin =
        '${apiUri.scheme}://${apiUri.host}${apiUri.hasPort ? ':${apiUri.port}' : ''}';
    final path = raw.startsWith('/') ? raw : '/$raw';
    return '$origin$path';
  }

  static Color _parseHex(String? hex, Color fallback) {
    final clean = (hex ?? '').replaceAll('#', '').trim();
    if (clean.length == 6) {
      final v = int.tryParse('FF$clean', radix: 16);
      if (v != null) return Color(v);
    } else if (clean.length == 8) {
      final v = int.tryParse(clean, radix: 16);
      if (v != null) return Color(v);
    }
    return fallback;
  }

  factory AppThemePack.fromJson(Map<String, dynamic> json) {
    final rawGrads = (json['gradient_hexes'] as List<dynamic>?)
            ?.map((e) => _parseHex(e.toString(), const Color(0xFF0072FF)))
            .toList() ??
        const [Color(0xFF063BB0), Color(0xFF0072FF), Color(0xFF38BDF8)];
    final parsedId = (json['id'] as String?)?.trim() ?? 'classic';
    final bundledAsset = bundledAssetPaths[parsedId];
    return AppThemePack(
      id: parsedId,
      name: (json['name'] as String?)?.trim() ?? 'JobMatch',
      nameKh: (json['name_kh'] as String?)?.trim() ?? 'លំនាំដើម',
      category: (json['category'] as String?)?.trim() ?? 'classic',
      builtIn: json['built_in'] == true || bundledAsset != null,
      isDarkTheme: json['is_dark_theme'] == true,
      accentColor: _parseHex(
        json['accent_hex'] as String?,
        const Color(0xFF0072FF),
      ),
      accentDeepColor: _parseHex(
        json['accent_deep_hex'] as String?,
        const Color(0xFF063BB0),
      ),
      accentLightColor: _parseHex(
        json['accent_light_hex'] as String?,
        const Color(0xFF3B82F6),
      ),
      surfaceTintColor: _parseHex(
        json['surface_tint_hex'] as String?,
        const Color(0xFFF4F7FB),
      ),
      gradientColors: rawGrads.length >= 2
          ? rawGrads
          : const [Color(0xFF063BB0), Color(0xFF0072FF), Color(0xFF38BDF8)],
      assetPath: bundledAsset,
      wallpaperUrl: json['wallpaper_url'] as String?,
      sizeKb: (json['size_kb'] as num?)?.toInt() ?? 0,
    );
  }

  /// Offline-ready fallback catalog mirroring FastAPI `GET /api/v1/themes`.
  static const List<AppThemePack> defaultCatalog = [
    AppThemePack(
      id: 'classic',
      name: 'JobMatch',
      nameKh: 'លំនាំដើម',
      category: 'classic',
      builtIn: true,
      isDarkTheme: false,
      accentColor: Color(0xFF0072FF),
      accentDeepColor: Color(0xFF063BB0),
      accentLightColor: Color(0xFF3B82F6),
      surfaceTintColor: Color(0xFFF4F7FB),
      gradientColors: [Color(0xFF063BB0), Color(0xFF0072FF), Color(0xFF38BDF8)],
    ),
    AppThemePack(
      id: 'khmer_heritage',
      name: 'Khmer Heritage',
      nameKh: 'មរតកខ្មែរ',
      category: 'cultural',
      builtIn: true,
      isDarkTheme: false,
      accentColor: Color(0xFFB45309),
      accentDeepColor: Color(0xFF78350F),
      accentLightColor: Color(0xFFD97706),
      surfaceTintColor: Color(0xFFFBF6EE),
      gradientColors: [Color(0xFF3E2723), Color(0xFFB45309), Color(0xFFE8C58E)],
      assetPath: 'assets/themes/khmer_heritage.jpg',
      wallpaperUrl: '/static/themes/khmer_heritage.jpg',
      sizeKb: 228,
    ),
    AppThemePack(
      id: 'bon_om_touk',
      name: 'Bon Om Touk',
      nameKh: 'បុណ្យអុំទូក',
      category: 'festival',
      builtIn: true,
      isDarkTheme: false,
      accentColor: Color(0xFF0284C7),
      accentDeepColor: Color(0xFF0C4A6E),
      accentLightColor: Color(0xFF38BDF8),
      surfaceTintColor: Color(0xFFEFF7FD),
      gradientColors: [Color(0xFF0C4A6E), Color(0xFF0284C7), Color(0xFF38BDF8)],
      assetPath: 'assets/themes/bon_om_touk.jpg',
      wallpaperUrl: '/static/themes/bon_om_touk.jpg',
      sizeKb: 219,
    ),
    AppThemePack(
      id: 'pchum_ben',
      name: 'Pchum Ben',
      nameKh: 'ភ្ជុំបិណ្ឌ',
      category: 'festival',
      builtIn: true,
      isDarkTheme: false,
      accentColor: Color(0xFF9F1239),
      accentDeepColor: Color(0xFF4C0519),
      accentLightColor: Color(0xFFE11D48),
      surfaceTintColor: Color(0xFFFDF4F5),
      gradientColors: [Color(0xFF4C0519), Color(0xFF9F1239), Color(0xFFD97706)],
      assetPath: 'assets/themes/pchum_ben.jpg',
      wallpaperUrl: '/static/themes/pchum_ben.jpg',
      sizeKb: 181,
    ),
    AppThemePack(
      id: 'golden_land',
      name: 'Golden Land',
      nameKh: 'ដែនដីមាស',
      category: 'cultural',
      builtIn: true,
      isDarkTheme: true,
      accentColor: Color(0xFFD97706),
      accentDeepColor: Color(0xFF78350F),
      accentLightColor: Color(0xFFFBBF24),
      surfaceTintColor: Color(0xFF16120D),
      gradientColors: [Color(0xFF1C150C), Color(0xFF78350F), Color(0xFFF59E0B)],
      assetPath: 'assets/themes/golden_land.jpg',
      wallpaperUrl: '/static/themes/golden_land.jpg',
      sizeKb: 212,
    ),
    AppThemePack(
      id: 'khmer_new_year',
      name: 'Khmer New Year',
      nameKh: 'ចូលឆ្នាំខ្មែរ',
      category: 'festival',
      builtIn: true,
      isDarkTheme: false,
      accentColor: Color(0xFFDC2626),
      accentDeepColor: Color(0xFF7F1D1D),
      accentLightColor: Color(0xFFF59E0B),
      surfaceTintColor: Color(0xFFFFF7ED),
      gradientColors: [Color(0xFF991B1B), Color(0xFFDC2626), Color(0xFFF59E0B)],
      assetPath: 'assets/themes/khmer_new_year.jpg',
      wallpaperUrl: '/static/themes/khmer_new_year.jpg',
      sizeKb: 209,
    ),
    AppThemePack(
      id: 'retro',
      name: 'Retro',
      nameKh: 'រ៉េត្រូ',
      category: 'lifestyle',
      builtIn: true,
      isDarkTheme: false,
      accentColor: Color(0xFFC2410C),
      accentDeepColor: Color(0xFF7C2D12),
      accentLightColor: Color(0xFFEA580C),
      surfaceTintColor: Color(0xFFFAF5EE),
      gradientColors: [Color(0xFF115E59), Color(0xFFC2410C), Color(0xFFF5CBA7)],
      assetPath: 'assets/themes/retro.jpg',
      wallpaperUrl: '/static/themes/retro.jpg',
      sizeKb: 220,
    ),
    AppThemePack(
      id: 'dots',
      name: 'Dots',
      nameKh: 'មីនីម៉ល',
      category: 'lifestyle',
      builtIn: true,
      isDarkTheme: false,
      accentColor: Color(0xFFE11D48),
      accentDeepColor: Color(0xFF9F1239),
      accentLightColor: Color(0xFFFB7185),
      surfaceTintColor: Color(0xFFF8F9FB),
      gradientColors: [Color(0xFF9F1239), Color(0xFFE11D48), Color(0xFFFB7185)],
    ),
  ];

  static AppThemePack byId(String id, [List<AppThemePack>? catalog]) {
    final list = catalog ?? defaultCatalog;
    for (final p in list) {
      if (p.id == id) return p;
    }
    return defaultCatalog.first;
  }
}
