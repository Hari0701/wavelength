import '../services/remote_config_service.dart';

class Config {
  // YouTube Data API key from Firebase Remote Config
  static String get youtubeApiKey {
    return RemoteConfigService().youtubeApiKey;
  }
}
