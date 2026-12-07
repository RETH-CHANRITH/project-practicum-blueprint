import 'dart:convert';
import 'dart:io';
import 'package:latlong2/latlong.dart';

/// Result of resolving a job's posted address/company into real map coordinates.
class ResolvedGeoLocation {
  final LatLng point;
  final double zoom;
  final bool isExact;

  const ResolvedGeoLocation({
    required this.point,
    required this.zoom,
    required this.isExact,
  });
}

/// Real-time geocoder for Cambodian job locations using OpenStreetMap Nominatim
/// with an instant 25-province + Phnom Penh district fallback table and in-memory cache.
class LocationGeocoder {
  static final Map<String, ResolvedGeoLocation> _cache = {};

  /// Complete Cambodia 25-province + Phnom Penh Khan lookup for instant first-frame positioning.
  static const Map<String, LatLng> _cambodiaPlaces = {
    // Phnom Penh districts (Khans)
    'boeung keng kang': LatLng(11.5499, 104.9222),
    'bkk': LatLng(11.5499, 104.9222),
    'chamkarmon': LatLng(11.5449, 104.9211),
    'daun penh': LatLng(11.5730, 104.9218),
    '7 makara': LatLng(11.5621, 104.9125),
    'prampi makara': LatLng(11.5621, 104.9125),
    'toul kork': LatLng(11.5761, 104.8975),
    'tuol kouk': LatLng(11.5761, 104.8975),
    'sen sok': LatLng(11.5886, 104.8722),
    'chroy changvar': LatLng(11.6089, 104.9317),
    'chbar ampov': LatLng(11.5312, 104.9567),
    'mean chey': LatLng(11.5228, 104.9098),
    'russey keo': LatLng(11.6177, 104.9036),
    'por sen chey': LatLng(11.5389, 104.8390),
    'koh pich': LatLng(11.5522, 104.9408),
    'diamond island': LatLng(11.5522, 104.9408),
    // 25 Cambodian Provinces & Major Cities (English + Khmer)
    'phnom penh': LatLng(11.5564, 104.9282),
    'ភ្នំពេញ': LatLng(11.5564, 104.9282),
    'siem reap': LatLng(13.3633, 103.8564),
    'សៀមរាប': LatLng(13.3633, 103.8564),
    'sihanoukville': LatLng(10.6275, 103.5221),
    'preah sihanouk': LatLng(10.6275, 103.5221),
    'ព្រះសីហនុ': LatLng(10.6275, 103.5221),
    'battambang': LatLng(13.0957, 103.2022),
    'បាត់ដំបង': LatLng(13.0957, 103.2022),
    'kandal': LatLng(11.4833, 104.9500),
    'ta khmau': LatLng(11.4833, 104.9500),
    'កណ្តាល': LatLng(11.4833, 104.9500),
    'poipet': LatLng(13.6581, 102.5625),
    'banteay meanchey': LatLng(13.5859, 102.9737),
    'kampong cham': LatLng(11.9934, 105.4635),
    'kampong chhnang': LatLng(12.2500, 104.6667),
    'kampong speu': LatLng(11.4533, 104.5209),
    'kampong thom': LatLng(12.7111, 104.8887),
    'kampot': LatLng(10.6104, 104.1815),
    'កំពត': LatLng(10.6104, 104.1815),
    'kep': LatLng(10.4829, 104.3167),
    'koh kong': LatLng(11.6153, 102.9838),
    'kratie': LatLng(12.4881, 106.0188),
    'mondulkiri': LatLng(12.4558, 107.1881),
    'oddar meanchey': LatLng(14.1818, 103.5176),
    'pailin': LatLng(12.8489, 102.6093),
    'preah vihear': LatLng(13.8073, 104.9805),
    'prey veng': LatLng(11.4868, 105.3253),
    'pursat': LatLng(12.5388, 103.9192),
    'ratanakiri': LatLng(13.7394, 106.9873),
    'stung treng': LatLng(13.5259, 105.9683),
    'svay rieng': LatLng(11.0879, 105.7993),
    'bavet': LatLng(11.0744, 106.1714),
    'takeo': LatLng(10.9908, 104.7850),
    'tboung khmum': LatLng(11.8891, 105.6581),
  };

  /// Instant synchronous coordinate lookup so the map opens immediately on the right city/district.
  static ResolvedGeoLocation initialEstimate(String address) {
    final lower = address.toLowerCase();
    for (final entry in _cambodiaPlaces.entries) {
      if (lower.contains(entry.key)) {
        final isDistrict = entry.key != 'phnom penh' &&
            entry.key != 'ភ្នំពេញ' &&
            entry.value.latitude > 11.50 &&
            entry.value.latitude < 11.65 &&
            entry.value.longitude > 104.80 &&
            entry.value.longitude < 104.98;
        return ResolvedGeoLocation(
          point: entry.value,
          zoom: isDistrict ? 14.5 : 13.0,
          isExact: false,
        );
      }
    }
    return const ResolvedGeoLocation(
      point: LatLng(11.5564, 104.9282),
      zoom: 12.5,
      isExact: false,
    );
  }

  /// Real-time geocoding via OpenStreetMap Nominatim (free, no API key).
  /// Resolves specific street addresses and Cambodian company offices to exact pins.
  static Future<ResolvedGeoLocation> resolveRealtime({
    required String address,
    required String companyName,
  }) async {
    final cacheKey = '${companyName.trim().toLowerCase()}|${address.trim().toLowerCase()}';
    final cached = _cache[cacheKey];
    if (cached != null) return cached;

    final fallback = initialEstimate(address);
    final trimmedCompany = companyName.trim();
    final isGenericCompany = trimmedCompany.isEmpty ||
        trimmedCompany.toLowerCase() == 'confidential' ||
        trimmedCompany.toLowerCase() == 'cambodia hiring organization';

    // Build prioritized search queries from most specific to city-level
    final queries = <String>[];
    final hasDetailedStreet = address.contains(',') && address.length > 22;
    if (hasDetailedStreet) {
      queries.add(address);
    }
    if (!isGenericCompany) {
      queries.add('$trimmedCompany, $address');
      queries.add('$trimmedCompany, Cambodia');
    }
    if (!hasDetailedStreet) {
      queries.add('$address, Cambodia');
    }

    for (final q in queries) {
      final hit = await _queryNominatim(q);
      if (hit != null) {
        final resolved = ResolvedGeoLocation(
          point: hit,
          zoom: 15.2,
          isExact: true,
        );
        _cache[cacheKey] = resolved;
        return resolved;
      }
    }

    _cache[cacheKey] = fallback;
    return fallback;
  }

  static Future<LatLng?> _queryNominatim(String query) async {
    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': query,
        'format': 'json',
        'limit': '1',
        'countrycodes': 'kh',
      });
      final request = await client.getUrl(uri);
      request.headers.set('User-Agent', 'JobMatchCambodia/1.0 (student-capstone)');
      request.headers.set('Accept', 'application/json');

      final response = await request.close().timeout(const Duration(seconds: 4));
      if (response.statusCode != 200) return null;

      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is List && decoded.isNotEmpty) {
        final first = decoded.first as Map<String, dynamic>;
        final lat = double.tryParse(first['lat']?.toString() ?? '');
        final lon = double.tryParse(first['lon']?.toString() ?? '');
        if (lat != null && lon != null) {
          return LatLng(lat, lon);
        }
      }
    } catch (_) {
      return null;
    } finally {
      client?.close();
    }
    return null;
  }
}
