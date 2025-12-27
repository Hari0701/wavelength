import 'package:firebase_remote_config/firebase_remote_config.dart';

class RemoteConfigService {
  static final RemoteConfigService _instance = RemoteConfigService._internal();
  factory RemoteConfigService() => _instance;
  RemoteConfigService._internal();

  late FirebaseRemoteConfig _remoteConfig;
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;

    try {
      _remoteConfig = FirebaseRemoteConfig.instance;

      // Set config settings
      await _remoteConfig.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 10),
          minimumFetchInterval: const Duration(hours: 1),
        ),
      );

      // Set default values
      await _remoteConfig.setDefaults({
        'youtubeApiKey': '',
        'proxyUrl': 'https://wavelength-proxy-production.up.railway.app',
        'proxyIp': 'http://66.33.22.214:8080',
      });

      // Fetch and activate
      await _remoteConfig.fetchAndActivate();

      _initialized = true;
      print('Remote Config initialized successfully');
    } catch (e) {
      print('Error initializing Remote Config: $e');
      _initialized = false;
    }
  }

  String get youtubeApiKey {
    if (!_initialized) {
      print('Warning: Remote Config not initialized, returning empty string');
      return '';
    }
    return _remoteConfig.getString('youtubeApiKey');
  }

  String get proxyUrl {
    if (!_initialized) {
      return 'https://wavelength-proxy-production.up.railway.app';
    }
    return _remoteConfig.getString('proxyUrl');
  }

  String get proxyIp {
    if (!_initialized) {
      return 'http://66.33.22.214:8080';
    }
    return _remoteConfig.getString('proxyIp');
  }

  // Method to force fetch new values
  Future<void> refresh() async {
    try {
      await _remoteConfig.fetchAndActivate();
      print('Remote Config refreshed successfully');
    } catch (e) {
      print('Error refreshing Remote Config: $e');
    }
  }
}
