import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocationService {
  static const String _regionKey = 'user_region';
  static const String _lastLocationUpdateKey = 'last_location_update';
  static const Duration _locationCacheDuration = Duration(hours: 24);

  // Map Indian states to their regional language preferences
  static const Map<String, String> _stateLanguageMap = {
    'Tamil Nadu': 'tamil',
    'Karnataka': 'kannada',
    'Kerala': 'malayalam',
    'Andhra Pradesh': 'telugu',
    'Telangana': 'telugu',
    'Maharashtra': 'hindi',
    'Gujarat': 'hindi',
    'Rajasthan': 'hindi',
    'Uttar Pradesh': 'hindi',
    'Bihar': 'hindi',
    'West Bengal': 'hindi',
    'Odisha': 'hindi',
    'Punjab': 'hindi',
    'Haryana': 'hindi',
    'Delhi': 'hindi',
    'Goa': 'hindi',
    'Himachal Pradesh': 'hindi',
    'Uttarakhand': 'hindi',
  };

  // Request location permission
  Future<bool> requestPermission() async {
    bool serviceEnabled;
    LocationPermission permission;

    // Check if location services are enabled
    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return false;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return false;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      return false;
    }

    return true;
  }

  // Get user's regional language based on location
  Future<String?> getRegionalLanguage() async {
    try {
      // Check cache first
      final prefs = await SharedPreferences.getInstance();
      final lastUpdate = prefs.getInt(_lastLocationUpdateKey);
      final cachedRegion = prefs.getString(_regionKey);

      if (lastUpdate != null && cachedRegion != null) {
        final lastUpdateTime = DateTime.fromMillisecondsSinceEpoch(lastUpdate);
        final now = DateTime.now();

        // Use cached data if less than 24 hours old
        if (now.difference(lastUpdateTime) < _locationCacheDuration) {
          print('📍 Using cached region: $cachedRegion');
          return cachedRegion;
        }
      }

      // Request permission
      final hasPermission = await requestPermission();
      if (!hasPermission) {
        print('📍 Location permission denied');
        return cachedRegion; // Return cached if available
      }

      // Get current position
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 5),
        ),
      );

      // Reverse geocode to get address
      final placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      if (placemarks.isEmpty) {
        print('📍 No placemark found');
        return cachedRegion;
      }

      final placemark = placemarks.first;
      final state = placemark.administrativeArea ?? '';

      print('📍 Detected state: $state');

      // Map state to language
      String? language;
      for (final entry in _stateLanguageMap.entries) {
        if (state.toLowerCase().contains(entry.key.toLowerCase())) {
          language = entry.value;
          break;
        }
      }

      // Default to Tamil if state not recognized but in India
      if (language == null && placemark.country?.toLowerCase() == 'india') {
        language = 'tamil';
      }

      // Cache the result
      if (language != null) {
        await prefs.setString(_regionKey, language);
        await prefs.setInt(_lastLocationUpdateKey, DateTime.now().millisecondsSinceEpoch);
        print('📍 Cached region: $language');
      }

      return language ?? cachedRegion;
    } catch (e) {
      print('📍 Error getting location: $e');
      // Return cached region if available
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_regionKey);
    }
  }

  // Clear cached location (useful for testing or manual refresh)
  Future<void> clearCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_regionKey);
    await prefs.remove(_lastLocationUpdateKey);
  }
}
