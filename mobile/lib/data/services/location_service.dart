import 'package:geolocator/geolocator.dart';

/// Device GPS location service wrapping `geolocator` for permission checks,
/// initial location lookup, and battery-friendly real-time tracking streams.
class LocationService {
  /// Ensures device location services are enabled and permission is granted.
  /// Returns `true` if the app is authorized to read live GPS coordinates.
  Future<bool> ensurePermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return false;
    }
    return true;
  }

  /// Fetches the current device position with balanced accuracy.
  Future<Position?> getCurrentPosition() async {
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 10),
        ),
      );
    } catch (_) {
      return await Geolocator.getLastKnownPosition();
    }
  }

  /// Real-time GPS stream that emits whenever the user moves by at least
  /// [distanceFilterMeters] (default 500m — instant province updates with low battery usage).
  Stream<Position> positionStream({int distanceFilterMeters = 500}) {
    return Geolocator.getPositionStream(
      locationSettings: LocationSettings(
        accuracy: LocationAccuracy.medium,
        distanceFilter: distanceFilterMeters,
      ),
    );
  }
}
