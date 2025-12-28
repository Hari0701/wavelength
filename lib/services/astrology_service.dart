import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'remote_config_service.dart';

class CosmicMood {
  final String mood;
  final String? moonSign;
  final String? description;
  final List<String> genres;
  final String? dayPeriod;
  final DateTime timestamp;

  CosmicMood({
    required this.mood,
    this.moonSign,
    this.description,
    required this.genres,
    this.dayPeriod,
    required this.timestamp,
  });

  factory CosmicMood.fromJson(Map<String, dynamic> json) {
    return CosmicMood(
      mood: json['mood'] ?? 'Balanced',
      moonSign: json['moonSign'],
      description: json['description'],
      genres: json['genres'] != null
          ? List<String>.from(json['genres'])
          : ['pop', 'indie'],
      dayPeriod: json['dayPeriod'],
      timestamp: json['timestamp'] != null
          ? DateTime.parse(json['timestamp'])
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'mood': mood,
      'moonSign': moonSign,
      'description': description,
      'genres': genres,
      'dayPeriod': dayPeriod,
      'timestamp': timestamp.toIso8601String(),
    };
  }
}

class BirthData {
  final DateTime birthDate;
  final String? birthTime; // Format: "HH:mm"
  final double? birthLat;
  final double? birthLng;

  BirthData({
    required this.birthDate,
    this.birthTime,
    this.birthLat,
    this.birthLng,
  });

  Map<String, dynamic> toJson() {
    return {
      'birthDate': birthDate.toIso8601String(),
      'birthTime': birthTime,
      'birthLat': birthLat,
      'birthLng': birthLng,
    };
  }

  factory BirthData.fromJson(Map<String, dynamic> json) {
    return BirthData(
      birthDate: DateTime.parse(json['birthDate']),
      birthTime: json['birthTime'],
      birthLat: json['birthLat'],
      birthLng: json['birthLng'],
    );
  }
}

class AstrologyService {
  final RemoteConfigService _remoteConfig = RemoteConfigService();

  static const String _birthDataKey = 'birth_data';
  static const String _lastMoodKey = 'last_cosmic_mood';
  static const String _moodTimestampKey = 'mood_timestamp';

  // Get working server URL with fallback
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
      print('Primary proxy unreachable, trying IP: $e');
    }

    try {
      final response = await http
          .get(Uri.parse('$proxyIp/health'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        return proxyIp;
      }
    } catch (e) {
      print('IP proxy also unreachable: $e');
    }

    return proxyUrl;
  }

  // Save birth data to local storage
  Future<void> saveBirthData(BirthData birthData) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = json.encode(birthData.toJson());
    await prefs.setString(_birthDataKey, jsonString);
    print('💫 Birth data saved');
  }

  // Get saved birth data
  Future<BirthData?> getSavedBirthData() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_birthDataKey);

    if (jsonString == null) {
      return null;
    }

    try {
      final jsonData = json.decode(jsonString);
      return BirthData.fromJson(jsonData);
    } catch (e) {
      print('⚠️ Error parsing birth data: $e');
      return null;
    }
  }

  // Check if birth data exists
  Future<bool> hasBirthData() async {
    final birthData = await getSavedBirthData();
    return birthData != null;
  }

  // Clear birth data
  Future<void> clearBirthData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_birthDataKey);
    await prefs.remove(_lastMoodKey);
    await prefs.remove(_moodTimestampKey);
    print('🗑️ Birth data cleared');
  }

  // Get cosmic mood from backend
  Future<CosmicMood> getCosmicMood({bool forceRefresh = false}) async {
    // Check cache first (unless force refresh)
    if (!forceRefresh) {
      final cachedMood = await _getCachedMood();
      if (cachedMood != null) {
        final age = DateTime.now().difference(cachedMood.timestamp);
        // Use cached mood if less than 1 hour old
        if (age.inHours < 1) {
          print('✨ Using cached cosmic mood: ${cachedMood.mood}');
          return cachedMood;
        }
      }
    }

    // Get birth data (optional for MVP)
    final birthData = await getSavedBirthData();

    try {
      print('🌙 Fetching cosmic mood from backend...');

      // Get working server URL from Remote Config
      final baseUrl = await _getWorkingServerUrl();

      final response = await http.post(
        Uri.parse('$baseUrl/api/astrology/mood'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(birthData?.toJson() ?? {}),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final mood = CosmicMood.fromJson(data);

        // Cache the mood
        await _cacheMood(mood);

        print('✨ Cosmic mood: ${mood.mood} (Moon in ${mood.moonSign})');
        return mood;
      } else {
        throw Exception('Failed to fetch cosmic mood: ${response.statusCode}');
      }
    } catch (e) {
      print('⚠️ Error fetching cosmic mood: $e');

      // Return cached mood or fallback
      final cachedMood = await _getCachedMood();
      if (cachedMood != null) {
        return cachedMood;
      }

      // Fallback to time-based mood
      return _getFallbackMood();
    }
  }

  // Cache mood locally
  Future<void> _cacheMood(CosmicMood mood) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastMoodKey, json.encode(mood.toJson()));
    await prefs.setString(_moodTimestampKey, mood.timestamp.toIso8601String());
  }

  // Get cached mood
  Future<CosmicMood?> _getCachedMood() async {
    final prefs = await SharedPreferences.getInstance();
    final moodJson = prefs.getString(_lastMoodKey);

    if (moodJson == null) {
      return null;
    }

    try {
      final data = json.decode(moodJson);
      return CosmicMood.fromJson(data);
    } catch (e) {
      return null;
    }
  }

  // Fallback mood based on time of day
  CosmicMood _getFallbackMood() {
    final hour = DateTime.now().hour;

    if (hour < 6) {
      return CosmicMood(
        mood: 'Dreamy',
        description: 'Late night vibes',
        genres: ['ambient', 'lo-fi', 'chillout'],
        timestamp: DateTime.now(),
      );
    } else if (hour < 12) {
      return CosmicMood(
        mood: 'Energetic',
        description: 'Morning energy',
        genres: ['pop', 'upbeat', 'rock'],
        timestamp: DateTime.now(),
      );
    } else if (hour < 18) {
      return CosmicMood(
        mood: 'Focused',
        description: 'Afternoon concentration',
        genres: ['lo-fi', 'instrumental', 'classical'],
        timestamp: DateTime.now(),
      );
    } else {
      return CosmicMood(
        mood: 'Reflective',
        description: 'Evening relaxation',
        genres: ['acoustic', 'indie', 'ambient'],
        timestamp: DateTime.now(),
      );
    }
  }
}
