import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/song.dart';
import '../utils/config.dart';

class YouTubeService {
  static const String _baseUrl = 'https://www.googleapis.com/youtube/v3';

  // Language region codes for filtering
  static const Map<String, String> languageRegions = {
    'hindi': 'IN',
    'tamil': 'IN',
    'telugu': 'IN',
    'malayalam': 'IN',
    'kannada': 'IN',
    'japanese': 'JP',
    'english': 'US',
  };

  Future<List<Song>> searchSongs(String query, {String? language}) async {
    try {
      final regionCode = language != null ? languageRegions[language.toLowerCase()] : 'US';

      // Add language to search query for better results
      final searchQuery = language != null && language.toLowerCase() != 'english'
          ? '$query $language music'
          : '$query music';

      final uri = Uri.parse('$_baseUrl/search').replace(queryParameters: {
        'part': 'snippet',
        'q': searchQuery,
        'type': 'video',
        'videoCategoryId': '10', // Music category
        'maxResults': '20',
        'regionCode': regionCode ?? 'US',
        'key': Config.youtubeApiKey,
      });

      final response = await http.get(uri);

      if (response.statusCode != 200) {
        throw Exception('Failed to search YouTube: ${response.statusCode}');
      }

      final data = json.decode(response.body);
      final items = data['items'] as List;

      // Get video IDs to fetch durations
      final videoIds = items.map((item) => item['id']['videoId']).join(',');

      // Fetch video details including duration
      final videos = await _getVideoDetails(videoIds);

      return videos;
    } catch (e) {
      print('Error searching YouTube: $e');
      return [];
    }
  }

  Future<List<Song>> _getVideoDetails(String videoIds) async {
    try {
      final uri = Uri.parse('$_baseUrl/videos').replace(queryParameters: {
        'part': 'snippet,contentDetails',
        'id': videoIds,
        'key': Config.youtubeApiKey,
      });

      final response = await http.get(uri);

      if (response.statusCode != 200) {
        throw Exception('Failed to get video details: ${response.statusCode}');
      }

      final data = json.decode(response.body);
      final items = data['items'] as List;

      return items.map((item) {
        final snippet = item['snippet'];
        final contentDetails = item['contentDetails'];

        return Song(
          videoId: item['id'],
          title: snippet['title'],
          channelName: snippet['channelTitle'],
          thumbnailUrl: snippet['thumbnails']['high']['url'] ??
              snippet['thumbnails']['medium']['url'] ??
              snippet['thumbnails']['default']['url'],
          duration: _parseDuration(contentDetails['duration']),
        );
      }).toList();
    } catch (e) {
      print('Error getting video details: $e');
      return [];
    }
  }

  // Parse ISO 8601 duration format (e.g., PT4M13S)
  Duration _parseDuration(String duration) {
    duration = duration.replaceAll('PT', '');

    int hours = 0;
    int minutes = 0;
    int seconds = 0;

    if (duration.contains('H')) {
      final parts = duration.split('H');
      hours = int.parse(parts[0]);
      duration = parts[1];
    }

    if (duration.contains('M')) {
      final parts = duration.split('M');
      minutes = int.parse(parts[0]);
      duration = parts[1];
    }

    if (duration.contains('S')) {
      seconds = int.parse(duration.replaceAll('S', ''));
    }

    return Duration(hours: hours, minutes: minutes, seconds: seconds);
  }

  // Get trending music videos
  Future<List<Song>> getTrendingMusic({String language = 'english'}) async {
    try {
      final regionCode = languageRegions[language.toLowerCase()] ?? 'US';

      // For Indian languages, search instead of trending to get language-specific results
      if (language.toLowerCase() != 'english' && regionCode == 'IN') {
        return searchSongs('trending', language: language);
      }

      final uri = Uri.parse('$_baseUrl/videos').replace(queryParameters: {
        'part': 'snippet,contentDetails',
        'chart': 'mostPopular',
        'videoCategoryId': '10', // Music category
        'regionCode': regionCode,
        'maxResults': '20',
        'key': Config.youtubeApiKey,
      });

      final response = await http.get(uri);

      if (response.statusCode != 200) {
        throw Exception('Failed to get trending: ${response.statusCode}');
      }

      final data = json.decode(response.body);
      final items = data['items'] as List;

      return items.map((item) {
        final snippet = item['snippet'];
        final contentDetails = item['contentDetails'];

        return Song(
          videoId: item['id'],
          title: snippet['title'],
          channelName: snippet['channelTitle'],
          thumbnailUrl: snippet['thumbnails']['high']['url'] ??
              snippet['thumbnails']['medium']['url'] ??
              snippet['thumbnails']['default']['url'],
          duration: _parseDuration(contentDetails['duration']),
        );
      }).toList();
    } catch (e) {
      print('Error getting trending music: $e');
      return [];
    }
  }
}
