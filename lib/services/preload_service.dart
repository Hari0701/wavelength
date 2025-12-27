import 'dart:async';
import 'package:http/http.dart' as http;
import '../models/song.dart';
import 'remote_config_service.dart';

class PreloadService {
  static final PreloadService _instance = PreloadService._internal();
  factory PreloadService() => _instance;
  PreloadService._internal();

  // Track which videos we've warmed up (not caching URLs anymore)
  final Set<String> _warmedUpVideos = {};
  final Set<String> _warmingUpVideos = {};

  final RemoteConfigService _remoteConfig = RemoteConfigService();

  Future<String> _getWorkingServerUrl() async {
    final proxyUrl = _remoteConfig.proxyUrl;
    final proxyIp = _remoteConfig.proxyIp;

    try {
      final response = await http
          .get(Uri.parse('$proxyUrl/health'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        return proxyUrl;
      }
    } catch (e) {
      print('Hostname failed: $e');
    }

    try {
      final response = await http
          .get(Uri.parse('$proxyIp/health'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        return proxyIp;
      }
    } catch (e) {
      print('IP also failed: $e');
    }

    return proxyUrl;
  }

  // Check if a video has been warmed up recently
  bool isWarmedUp(String videoId) {
    return _warmedUpVideos.contains(videoId);
  }

  // Check if currently warming up
  bool isWarmingUp(String videoId) {
    return _warmingUpVideos.contains(videoId);
  }

  // Warm up the proxy server for a song (pre-process yt-dlp)
  Future<void> warmUpSong(Song song) async {
    final videoId = song.videoId;

    if (_warmedUpVideos.contains(videoId) ||
        _warmingUpVideos.contains(videoId)) {
      return;
    }

    _warmingUpVideos.add(videoId);
    print('🔄 Warming up proxy for: ${song.title}');

    try {
      final serverUrl = await _getWorkingServerUrl();
      final url = '$serverUrl/api/stream/$videoId';

      // Make a HEAD request to trigger yt-dlp processing
      // This warms up the server without downloading the full stream
      final request = http.Request('HEAD', Uri.parse(url));

      final streamedResponse = await request.send().timeout(
        const Duration(minutes: 2),
      );

      // Just check that the server responds
      if (streamedResponse.statusCode == 200 ||
          streamedResponse.statusCode == 302 ||
          streamedResponse.statusCode == 301) {
        _warmedUpVideos.add(videoId);
        print('✅ Warmed up: ${song.title}');
      }

      // Auto-cleanup: keep only last 5 warmed up videos
      if (_warmedUpVideos.length > 5) {
        final oldest = _warmedUpVideos.first;
        _warmedUpVideos.remove(oldest);
        print('🧹 Cleaned up warm-up tracking');
      }
    } catch (e) {
      print('❌ Warm-up failed for ${song.title}: $e');
    } finally {
      _warmingUpVideos.remove(videoId);
    }
  }

  // Warm up multiple songs (next 2 in queue)
  Future<void> warmUpNextSongs(List<Song> songs) async {
    final songsToWarmUp = songs.take(2).toList();

    for (final song in songsToWarmUp) {
      // Don't await - let them warm up in parallel
      warmUpSong(song);
    }
  }

  // Clear tracking
  void clearWarmUp() {
    _warmedUpVideos.clear();
    print('🧹 Warm-up tracking cleared');
  }

  // Get tracking size for debugging
  int get warmUpCount => _warmedUpVideos.length;
}
