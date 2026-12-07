import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:jobmatch_app/core/utils/cambodia_province_locator.dart';
import 'package:jobmatch_app/data/services/location_service.dart';
import 'package:jobmatch_app/features/home/providers/location_provider.dart';

class _FakeLocationService extends LocationService {
  final Position? initialPosition;
  final StreamController<Position> controller;
  final bool grantPermission;

  _FakeLocationService({
    required this.initialPosition,
    required this.controller,
    this.grantPermission = true,
  });

  @override
  Future<bool> ensurePermission() async => grantPermission;

  @override
  Future<Position?> getCurrentPosition() async => initialPosition;

  @override
  Stream<Position> positionStream({int distanceFilterMeters = 500}) =>
      controller.stream;
}

Position _pos(double lat, double lng) => Position(
      longitude: lng,
      latitude: lat,
      timestamp: DateTime(2026, 12, 5),
      accuracy: 10.0,
      altitude: 0.0,
      altitudeAccuracy: 0.0,
      heading: 0.0,
      headingAccuracy: 0.0,
      speed: 0.0,
      speedAccuracy: 0.0,
    );

void main() {
  group('CambodiaProvinceLocator', () {
    test('resolves Phnom Penh, Battambang, Siem Reap, Sihanoukville, Kampot', () {
      expect(CambodiaProvinceLocator.resolveProvince(11.5564, 104.9282), 'Phnom Penh');
      expect(CambodiaProvinceLocator.resolveProvince(13.0957, 103.2022), 'Battambang');
      expect(CambodiaProvinceLocator.resolveProvince(13.3633, 103.8564), 'Siem Reap');
      expect(CambodiaProvinceLocator.resolveProvince(10.6253, 103.5234), 'Sihanoukville');
      expect(CambodiaProvinceLocator.resolveProvince(10.6104, 104.1815), 'Kampot');
    });

    test('returns null for coordinates far outside Cambodia', () {
      expect(CambodiaProvinceLocator.resolveProvince(35.6762, 139.6503), isNull);
    });
  });

  group('LocationProvider real-time GPS tracking', () {
    test('updates live from Phnom Penh to Battambang as GPS moves', () async {
      final controller = StreamController<Position>.broadcast();
      final service = _FakeLocationService(
        initialPosition: _pos(11.5564, 104.9282), // Phnom Penh
        controller: controller,
      );
      final provider = LocationProvider(locationService: service);

      await provider.startLiveTracking();
      expect(provider.isTrackingLive, isTrue);
      expect(provider.detectedProvince, 'Phnom Penh');

      // User travels to Battambang -> real-time GPS stream emits new coordinates
      controller.add(_pos(13.0957, 103.2022));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(provider.detectedProvince, 'Battambang');

      // User travels to Siem Reap
      controller.add(_pos(13.3633, 103.8564));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(provider.detectedProvince, 'Siem Reap');

      await provider.stopLiveTracking();
      provider.dispose();
      await controller.close();
    });

    test('handles denied GPS permission cleanly', () async {
      final controller = StreamController<Position>.broadcast();
      final service = _FakeLocationService(
        initialPosition: null,
        controller: controller,
        grantPermission: false,
      );
      final provider = LocationProvider(locationService: service);

      await provider.startLiveTracking();
      expect(provider.permissionDenied, isTrue);
      expect(provider.isTrackingLive, isFalse);
      expect(provider.detectedProvince, isNull);

      provider.dispose();
      await controller.close();
    });
  });
}
