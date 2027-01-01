import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../../core/config/app_config.dart';
import '../../core/network/api_client.dart';
import '../models/app_theme_pack.dart';

/// Fetches the live Theme Pack catalog from FastAPI `GET /api/v1/themes` and
/// downloads/caches theme wallpapers on-demand to local device storage so
/// downloaded themes apply instantaneously and work 100% offline.
class ThemePackCacheService {
  final ApiClient _apiClient;
  final http.Client _httpClient;
  final Directory? cacheDirOverride;

  ThemePackCacheService({
    ApiClient? apiClient,
    http.Client? httpClient,
    this.cacheDirOverride,
  })  : _apiClient = apiClient ?? ApiClient(),
        _httpClient = httpClient ?? http.Client();

  Directory _cacheDir() {
    final base = cacheDirOverride ?? Directory.systemTemp;
    return Directory('${base.path}/jobmatch_theme_packs');
  }

  File _fileFor(String themeId) {
    final safe = themeId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return File('${_cacheDir().path}/$safe.jpg');
  }

  /// Fetches the remote theme catalog, gracefully falling back to the built-in
  /// catalog when offline.
  Future<List<AppThemePack>> fetchCatalog() async {
    try {
      final raw = await _apiClient.get('/themes', requiresAuth: false);
      if (raw is Map<String, dynamic> && raw['themes'] is List) {
        final parsed = (raw['themes'] as List)
            .whereType<Map<String, dynamic>>()
            .map(AppThemePack.fromJson)
            .toList();
        if (parsed.isNotEmpty) return parsed;
      }
    } catch (_) {
      // Offline or unreachable — use bundled metadata cleanly.
    }
    return AppThemePack.defaultCatalog;
  }

  /// Checks whether [themeId]'s wallpaper file is already cached on-device.
  Future<bool> isCached(String themeId) async {
    try {
      final f = _fileFor(themeId);
      return await f.exists() && (await f.length()) > 1024;
    } catch (_) {
      return false;
    }
  }

  /// Reads cached wallpaper bytes from disk if available.
  Future<Uint8List?> readCachedWallpaper(String themeId) async {
    try {
      final f = _fileFor(themeId);
      if (await f.exists() && (await f.length()) > 1024) {
        return await f.readAsBytes();
      }
    } catch (_) {}
    return null;
  }

  /// Downloads [pack]'s wallpaper from FastAPI `/static/themes/...`, streaming
  /// real progress `[0.0..1.0]` to [onProgress], and persists it to local cache.
  Future<Uint8List?> downloadWallpaper(
    AppThemePack pack, {
    void Function(double progress)? onProgress,
  }) async {
    final url = pack.resolvedWallpaperUrl;
    if (url == null || url.isEmpty) return null;

    final existing = await readCachedWallpaper(pack.id);
    if (existing != null) {
      onProgress?.call(1.0);
      return existing;
    }

    try {
      final req = http.Request('GET', Uri.parse(url));
      final streamed = await _httpClient
          .send(req)
          .timeout(AppConfig.receiveTimeout);
      if (streamed.statusCode != 200) return null;

      final total = streamed.contentLength ?? (pack.sizeKb * 1024);
      final chunks = <int>[];
      double lastReported = 0.0;
      await for (final chunk in streamed.stream) {
        chunks.addAll(chunk);
        if (total > 0) {
          final next = (chunks.length / total).clamp(0.05, 0.96);
          if (next - lastReported >= 0.04) {
            lastReported = next;
            onProgress?.call(next);
          }
        }
      }

      if (chunks.length < 1024) return null;
      final bytes = Uint8List.fromList(chunks);
      try {
        final dir = _cacheDir();
        if (!await dir.exists()) await dir.create(recursive: true);
        await _fileFor(pack.id).writeAsBytes(bytes, flush: true);
      } catch (_) {}

      onProgress?.call(1.0);
      return bytes;
    } catch (_) {
      return null;
    }
  }
}
