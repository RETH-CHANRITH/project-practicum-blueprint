import 'dart:math' as math;

/// Pure offline GPS-to-province resolver for all 25 provinces and
/// municipalities of Cambodia using Haversine distance.
class CambodiaProvinceLocator {
  CambodiaProvinceLocator._();

  static const _phnomPenhLat = 11.5564;
  static const _phnomPenhLng = 104.9282;
  static const _phnomPenhUrbanRadiusKm = 18.0;

  /// Canonical province/municipality centroids across Cambodia.
  static const Map<String, ({double lat, double lng})> provinces = {
    'Phnom Penh': (lat: 11.5564, lng: 104.9282),
    'Battambang': (lat: 13.0957, lng: 103.2022),
    'Siem Reap': (lat: 13.3633, lng: 103.8564),
    'Sihanoukville': (lat: 10.6253, lng: 103.5234),
    'Kampong Cham': (lat: 11.9934, lng: 105.4635),
    'Kampot': (lat: 10.6104, lng: 104.1815),
    'Kandal': (lat: 11.4833, lng: 104.9500),
    'Kep': (lat: 10.4829, lng: 104.3167),
    'Banteay Meanchey': (lat: 13.5859, lng: 102.9737),
    'Takeo': (lat: 10.9908, lng: 104.7850),
    'Prey Veng': (lat: 11.4868, lng: 105.3253),
    'Svay Rieng': (lat: 11.0879, lng: 105.7993),
    'Kampong Speu': (lat: 11.4533, lng: 104.5209),
    'Kampong Thom': (lat: 12.7111, lng: 104.8887),
    'Kampong Chhnang': (lat: 12.2500, lng: 104.6667),
    'Pursat': (lat: 12.5388, lng: 103.9192),
    'Koh Kong': (lat: 11.6153, lng: 102.9838),
    'Kratie': (lat: 12.4881, lng: 106.0188),
    'Stung Treng': (lat: 13.5259, lng: 105.9683),
    'Ratanakiri': (lat: 13.7394, lng: 106.9873),
    'Mondulkiri': (lat: 12.4558, lng: 107.1881),
    'Preah Vihear': (lat: 13.8073, lng: 104.9805),
    'Oddar Meanchey': (lat: 14.1818, lng: 103.5176),
    'Pailin': (lat: 12.8490, lng: 102.6093),
    'Tboung Khmum': (lat: 11.8891, lng: 105.6581),
  };

  /// Resolves a `(latitude, longitude)` GPS fix to the nearest Cambodian
  /// province name (e.g., `Phnom Penh`, `Battambang`, `Siem Reap`).
  /// Returns `null` if coordinates are far outside Cambodia (> 250 km).
  static String? resolveProvince(double lat, double lng) {
    // Prioritize Phnom Penh urban boundary since Kandal surrounds Phnom Penh
    if (distanceKm(lat, lng, _phnomPenhLat, _phnomPenhLng) <=
        _phnomPenhUrbanRadiusKm) {
      return 'Phnom Penh';
    }

    String? nearestName;
    var minDistance = double.infinity;

    for (final entry in provinces.entries) {
      final d = distanceKm(lat, lng, entry.value.lat, entry.value.lng);
      if (d < minDistance) {
        minDistance = d;
        nearestName = entry.key;
      }
    }

    if (minDistance > 250.0) return null;
    return nearestName;
  }

  /// Great-circle Haversine distance in kilometers.
  static double distanceKm(double lat1, double lng1, double lat2, double lng2) {
    const earthRadiusKm = 6371.0;
    final dLat = _degToRad(lat2 - lat1);
    final dLng = _degToRad(lng2 - lng1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  static double _degToRad(double deg) => deg * (math.pi / 180.0);
}
