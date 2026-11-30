import 'dart:math' as math;
import 'dart:ui';
import 'cambodia_geo_data.dart';

/// Geographic job hub pin positioned across the real Cambodia map.
class CambodiaLocationPin {
  final String name;
  final double lon;
  final double lat;
  final bool isPrimary;
  final double delayFactor;

  const CambodiaLocationPin({
    required this.name,
    required this.lon,
    required this.lat,
    this.isPrimary = false,
    required this.delayFactor,
  });

  Offset get normalizedPoint => CambodiaMapData.project(lon, lat);
}

/// Real OpenStreetMap-derived vector geometry for Cambodia's mainland,
/// all 25 official provinces, Tonlé Sap Lake, Mekong/Bassac rivers,
/// and 10 nationwide job location pins.
class CambodiaMapData {
  CambodiaMapData._();

  static const double _minLon = 102.25;
  static const double _maxLon = 107.68;
  static const double _minLat = 10.35;
  static const double _maxLat = 14.72;

  // Preserve true geographic aspect ratio at Cambodia's ~12.5°N latitude.
  static final double _cosMidLat = math.cos(12.5 * math.pi / 180.0);

  /// Projects a real `(lon, lat)` coordinate into centered `[0..1]` space
  /// with uniform scaling so Cambodia's true proportions are preserved.
  static Offset project(double lon, double lat) {
    final lonSpan = (_maxLon - _minLon) * _cosMidLat;
    final latSpan = _maxLat - _minLat;
    final maxSpan = math.max(lonSpan, latSpan);

    const padding = 0.06;
    const usable = 1.0 - padding * 2;

    final mapWidth = (lonSpan / maxSpan) * usable;
    final mapHeight = (latSpan / maxSpan) * usable;
    final offsetX = (1.0 - mapWidth) / 2.0;
    final offsetY = (1.0 - mapHeight) / 2.0;

    final nx = ((lon - _minLon) * _cosMidLat) / lonSpan;
    final ny = 1.0 - ((lat - _minLat) / latSpan);

    return Offset(offsetX + nx * mapWidth, offsetY + ny * mapHeight);
  }

  /// Upper-to-lower Mekong river curve meeting Phnom Penh Chaktomuk.
  static const List<(double, double)> _mekongLatLon = [
    (105.97, 13.94),
    (105.96, 13.52),
    (106.03, 12.86),
    (106.04, 12.46),
    (105.50, 12.02),
    (104.93, 11.57),
    (105.16, 11.00),
  ];

  /// Tonlé Sap -> Bassac southern river branch through Phnom Penh.
  static const List<(double, double)> _bassacLatLon = [
    (104.48, 12.34),
    (104.76, 11.96),
    (104.93, 11.56),
    (105.05, 11.02),
  ];

  // Cached paths per widget Size to avoid allocating vector paths on every vsync.
  static Size? _cachedSize;
  static late Path _cachedMainlandPath;
  static late List<Path> _cachedIslandPaths;
  static late Map<String, Path> _cachedProvincePaths;
  static late Path _cachedTonleSapPath;
  static late Path _cachedMekongPath;
  static late Path _cachedBassacPath;

  static void _ensureCache(Size size) {
    if (_cachedSize == size) return;
    _cachedSize = size;
    _cachedMainlandPath = _buildPolygon(CambodiaGeoData.mainlandLonLat, size);
    _cachedIslandPaths = [
      for (final island in CambodiaGeoData.islandsLonLat)
        _buildPolygon(island, size),
    ];
    _cachedProvincePaths = {
      for (final entry in CambodiaGeoData.provincesLonLat.entries)
        entry.key: _buildPolygon(entry.value, size),
    };
    _cachedTonleSapPath = _buildPolygon(CambodiaGeoData.tonleSapLonLat, size);
    _cachedMekongPath = _buildSmoothPolyline(_mekongLatLon, size);
    _cachedBassacPath = _buildSmoothPolyline(_bassacLatLon, size);
  }

  static Path getMainlandPath(Size size) {
    _ensureCache(size);
    return _cachedMainlandPath;
  }

  static List<Path> getIslandPaths(Size size) {
    _ensureCache(size);
    return _cachedIslandPaths;
  }

  static Map<String, Path> getProvincePaths(Size size) {
    _ensureCache(size);
    return _cachedProvincePaths;
  }

  static Path getTonleSapPath(Size size) {
    _ensureCache(size);
    return _cachedTonleSapPath;
  }

  static Path getMekongPath(Size size) {
    _ensureCache(size);
    return _cachedMekongPath;
  }

  static Path getBassacPath(Size size) {
    _ensureCache(size);
    return _cachedBassacPath;
  }

  static Path _buildPolygon(List<List<double>> coords, Size size) {
    final path = Path();
    if (coords.isEmpty) return path;
    final first = _scale(project(coords.first[0], coords.first[1]), size);
    path.moveTo(first.dx, first.dy);
    for (int i = 1; i < coords.length; i++) {
      final p = _scale(project(coords[i][0], coords[i][1]), size);
      path.lineTo(p.dx, p.dy);
    }
    path.close();
    return path;
  }

  static Path _buildSmoothPolyline(List<(double, double)> coords, Size size) {
    final pts = coords.map((c) => _scale(project(c.$1, c.$2), size)).toList();
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (int i = 0; i < pts.length - 1; i++) {
      final p0 = pts[i];
      final p1 = pts[i + 1];
      final mid = Offset((p0.dx + p1.dx) / 2, (p0.dy + p1.dy) / 2);
      path.quadraticBezierTo(p0.dx, p0.dy, mid.dx, mid.dy);
    }
    path.lineTo(pts.last.dx, pts.last.dy);
    return path;
  }

  static Offset _scale(Offset norm, Size size) =>
      Offset(norm.dx * size.width, norm.dy * size.height);

  /// Real GPS coordinates for 10 major job-market hubs across all regions of Cambodia.
  static const List<CambodiaLocationPin> pins = [
    CambodiaLocationPin(
      name: 'Phnom Penh',
      lon: 104.916,
      lat: 11.556,
      isPrimary: true,
      delayFactor: 0.00,
    ),
    CambodiaLocationPin(
      name: 'Siem Reap',
      lon: 103.856,
      lat: 13.363,
      delayFactor: 0.12,
    ),
    CambodiaLocationPin(
      name: 'Sihanoukville',
      lon: 103.523,
      lat: 10.625,
      delayFactor: 0.22,
    ),
    CambodiaLocationPin(
      name: 'Battambang',
      lon: 103.198,
      lat: 13.096,
      delayFactor: 0.34,
    ),
    CambodiaLocationPin(
      name: 'Kampong Cham',
      lon: 105.460,
      lat: 11.993,
      delayFactor: 0.45,
    ),
    CambodiaLocationPin(
      name: 'Kampot',
      lon: 104.181,
      lat: 10.610,
      delayFactor: 0.56,
    ),
    CambodiaLocationPin(
      name: 'Preah Vihear',
      lon: 104.980,
      lat: 13.807,
      delayFactor: 0.66,
    ),
    CambodiaLocationPin(
      name: 'Stung Treng',
      lon: 105.968,
      lat: 13.526,
      delayFactor: 0.76,
    ),
    CambodiaLocationPin(
      name: 'Mondulkiri',
      lon: 107.188,
      lat: 12.456,
      delayFactor: 0.86,
    ),
    CambodiaLocationPin(
      name: 'Ratanakiri',
      lon: 106.987,
      lat: 13.739,
      delayFactor: 0.94,
    ),
  ];
}
