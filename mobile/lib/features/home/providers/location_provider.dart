import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../../../core/utils/cambodia_province_locator.dart';
import '../../../data/services/location_service.dart';

/// Real-time GPS location state for the Home header pill.
/// Automatically tracks the user's current Cambodian province (e.g.,
/// Phnom Penh -> Battambang) as they move.
class LocationProvider extends ChangeNotifier {
  final LocationService _locationService;

  StreamSubscription<Position>? _positionSub;
  String? _detectedProvince;
  double? _latitude;
  double? _longitude;
  bool _isTrackingLive = false;
  bool _isLoading = false;
  bool _permissionDenied = false;

  LocationProvider({LocationService? locationService})
      : _locationService = locationService ?? LocationService();

  String? get detectedProvince => _detectedProvince;
  double? get latitude => _latitude;
  double? get longitude => _longitude;
  bool get isTrackingLive => _isTrackingLive;
  bool get isLoading => _isLoading;
  bool get permissionDenied => _permissionDenied;

  /// Starts real-time GPS province tracking (safe to call multiple times).
  Future<void> startLiveTracking() async {
    if (_isTrackingLive || _isLoading) return;
    _isLoading = true;
    notifyListeners();

    try {
      final granted = await _locationService.ensurePermission();
      if (!granted) {
        _permissionDenied = true;
        _isTrackingLive = false;
        _isLoading = false;
        notifyListeners();
        return;
      }

      _permissionDenied = false;
      final initialPos = await _locationService.getCurrentPosition();
      if (initialPos != null) {
        _applyPosition(initialPos);
      }

      await _positionSub?.cancel();
      _positionSub = _locationService
          .positionStream(distanceFilterMeters: 500)
          .listen(
            _applyPosition,
            onError: (_) {
              _isTrackingLive = false;
              notifyListeners();
            },
          );
      _isTrackingLive = true;
    } catch (_) {
      _isTrackingLive = false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Stops the active GPS stream.
  Future<void> stopLiveTracking() async {
    await _positionSub?.cancel();
    _positionSub = null;
    if (_isTrackingLive) {
      _isTrackingLive = false;
      notifyListeners();
    }
  }

  void _applyPosition(Position position) {
    _latitude = position.latitude;
    _longitude = position.longitude;
    final province = CambodiaProvinceLocator.resolveProvince(
      position.latitude,
      position.longitude,
    );
    if (province != null && province != _detectedProvince) {
      _detectedProvince = province;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    super.dispose();
  }
}
