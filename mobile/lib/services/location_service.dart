import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'api_service.dart';
import 'auth_session_service.dart';

const List<String> kDefaultCampusLocations = [
  'Main Gate',
  'Main Campus',
  'Main Block',
  'Medical College',
  'Hospital',
  'Administrative Block',
  'Library',
  'Hostel',
  'Parking Area',
  'Gate 1 Main Entrance',
  'Gate 2 Hospital Entrance',
  'Block A',
  'Block B',
  'Library Block',
  'Bharathi Hostel',
  'Auditorium',
];

class CapturedLocationInfo {
  final String locationLabel;
  final double? latitude;
  final double? longitude;
  final bool permissionGranted;

  const CapturedLocationInfo({
    required this.locationLabel,
    this.latitude,
    this.longitude,
    this.permissionGranted = false,
  });

  String get formattedCoordinates =>
      (latitude != null && longitude != null)
          ? '${latitude!.toStringAsFixed(5)}, ${longitude!.toStringAsFixed(5)}'
          : '';
}

class LocationService {
  LocationService._();

  static final LocationService instance = LocationService._();

  List<String> _cachedLocations = List<String>.from(kDefaultCampusLocations);

  List<String> get cachedLocations => List<String>.unmodifiable(_cachedLocations);

  Future<List<String>> fetchCampusLocations({String? primaryLocation}) async {
    try {
      final fromBackend = await ApiService.getCampusLocations();
      if (fromBackend.isNotEmpty) {
        final merged = <String>{
          if (primaryLocation != null && primaryLocation.trim().isNotEmpty)
            primaryLocation.trim(),
          ...fromBackend,
          ...kDefaultCampusLocations,
        };
        _cachedLocations = merged.toList();
      }
    } catch (_) {
      if (primaryLocation != null && primaryLocation.trim().isNotEmpty) {
        final merged = <String>{primaryLocation.trim(), ...kDefaultCampusLocations};
        _cachedLocations = merged.toList();
      }
    }
    return cachedLocations;
  }

  String resolveDefaultCampusLocation(UserSession? session, {String? role}) {
    final workLoc = (session?.workLocation ?? '').trim();
    if (workLoc.isNotEmpty) return workLoc;
    final effectiveRole = role ?? session?.role ?? 'security';
    if (effectiveRole == 'supervisor') return 'Main Campus';
    return 'Main Gate';
  }

  Future<bool> ensureLocationPermission() async {
    if (kIsWeb) return true;
    try {
      var status = await Permission.locationWhenInUse.status;
      if (!status.isGranted) {
        status = await Permission.locationWhenInUse.request();
      }
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  Future<CapturedLocationInfo> captureCurrentLocation({
    UserSession? session,
    String? role,
  }) async {
    final defaultLabel = resolveDefaultCampusLocation(session, role: role);
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return CapturedLocationInfo(locationLabel: defaultLabel);
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return CapturedLocationInfo(locationLabel: defaultLabel);
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 6),
        ),
      );
      return CapturedLocationInfo(
        locationLabel: defaultLabel,
        latitude: pos.latitude,
        longitude: pos.longitude,
        permissionGranted: true,
      );
    } catch (_) {
      return CapturedLocationInfo(locationLabel: defaultLabel);
    }
  }
}
