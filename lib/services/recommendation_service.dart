import 'dart:math';
import '../models/song.dart';
import 'history_service.dart';
import 'youtube_service.dart';

/// ML-based recommendation service using collaborative filtering
/// Works without login using local listening history
class RecommendationService {
  final HistoryService _historyService = HistoryService();
  final YouTubeService _youtubeService = YouTubeService();

  /// Generate personalized recommendations based on user's listening history
  /// Uses a hybrid approach:
  /// 1. Content-based filtering (channel/artist similarity)
  /// 2. Frequency-based recommendations (what you play most)
  /// 3. Diversity injection (new content discovery)
  Future<List<Song>> getPersonalizedRecommendations(
    String userId, {
    int limit = 20,
  }) async {
    try {
      // Step 1: Get user's listening history
      final mostPlayed = await _historyService.getMostPlayed(userId, limit: 50);
      final recentHistory = await _historyService.getRecentHistory(userId, limit: 30);

      if (mostPlayed.isEmpty && recentHistory.isEmpty) {
        // New user - return trending music
        return await _youtubeService.getTrendingMusic();
      }

      // Step 2: Extract features from listening history
      final Map<String, int> channelFrequency = {};
      final Set<String> playedVideoIds = {};

      // Analyze most played songs
      for (final item in mostPlayed) {
        playedVideoIds.add(item['videoId'] as String);

        // Get song details to extract channel name
        final song = await _historyService.getSongFromHistory(
          userId,
          item['videoId'] as String,
        );

        if (song != null) {
          channelFrequency[song.channelName] =
              (channelFrequency[song.channelName] ?? 0) + (item['playCount'] as int);
        }
      }

      // Add recent history (gives more weight to recent preferences)
      for (final song in recentHistory) {
        playedVideoIds.add(song.videoId);
        channelFrequency[song.channelName] =
            (channelFrequency[song.channelName] ?? 0) + 1;
      }

      // Step 3: Find top channels/artists
      final topChannels = channelFrequency.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      // Step 4: Generate recommendations
      final List<Song> recommendations = [];
      final Set<String> addedVideoIds = Set.from(playedVideoIds);

      // Strategy 1: Search for similar content from top channels (70%)
      for (final channelEntry in topChannels.take(3)) {
        try {
          final channelSongs = await _youtubeService.searchSongs(
            channelEntry.key,
          );

          for (final song in channelSongs.take(5)) {
            if (!addedVideoIds.contains(song.videoId)) {
              recommendations.add(song);
              addedVideoIds.add(song.videoId);

              if (recommendations.length >= limit * 0.7) break;
            }
          }
        } catch (e) {
          print('Error fetching channel songs: $e');
        }

        if (recommendations.length >= limit * 0.7) break;
      }

      // Strategy 2: Add trending/popular songs for diversity (30%)
      try {
        final trending = await _youtubeService.getTrendingMusic();
        for (final song in trending.take(20)) {
          if (!addedVideoIds.contains(song.videoId)) {
            recommendations.add(song);
            addedVideoIds.add(song.videoId);

            if (recommendations.length >= limit) break;
          }
        }
      } catch (e) {
        print('Error fetching trending: $e');
      }

      // Step 5: Shuffle to add randomness (avoid monotony)
      recommendations.shuffle(Random());

      return recommendations.take(limit).toList();
    } catch (e) {
      print('❌ Error generating recommendations: $e');
      // Fallback to trending
      return (await _youtubeService.getTrendingMusic()).take(limit).toList();
    }
  }

  /// Get "Similar Songs" based on a specific song
  /// Uses artist similarity and genre patterns
  Future<List<Song>> getSimilarSongs(Song seed, {int limit = 10}) async {
    try {
      // Search for songs from the same channel/artist
      final similarSongs = await _youtubeService.searchSongs(
        seed.channelName,
      );

      // Filter out the seed song itself
      return similarSongs
          .where((song) => song.videoId != seed.videoId)
          .take(limit)
          .toList();
    } catch (e) {
      print('❌ Error getting similar songs: $e');
      return [];
    }
  }

  /// Get "Because You Listened To" recommendations
  /// Based on co-occurrence patterns in listening history
  Future<List<Song>> getBecauseYouListenedTo(
    String userId,
    Song seed, {
    int limit = 10,
  }) async {
    try {
      // Get user's recent history
      final recentHistory = await _historyService.getRecentHistory(
        userId,
        limit: 100,
      );

      // Find if seed song appears in history
      final seedIndex = recentHistory.indexWhere(
        (song) => song.videoId == seed.videoId,
      );

      if (seedIndex == -1) {
        // If not found, return similar songs
        return await getSimilarSongs(seed, limit: limit);
      }

      // Get songs played around the same time (co-occurrence)
      final contextWindow = 5;
      final contextSongs = <Song>[];

      for (int i = max(0, seedIndex - contextWindow);
          i < min(recentHistory.length, seedIndex + contextWindow);
          i++) {
        if (i != seedIndex && !contextSongs.contains(recentHistory[i])) {
          contextSongs.add(recentHistory[i]);
        }
      }

      // If we have context songs, use them as basis for recommendations
      if (contextSongs.isNotEmpty) {
        final recommendations = <Song>[];
        final addedIds = <String>{};

        for (final contextSong in contextSongs) {
          if (recommendations.length >= limit) break;

          if (!addedIds.contains(contextSong.videoId)) {
            recommendations.add(contextSong);
            addedIds.add(contextSong.videoId);
          }
        }

        return recommendations;
      }

      // Fallback to similar songs
      return await getSimilarSongs(seed, limit: limit);
    } catch (e) {
      print('❌ Error in because-you-listened-to: $e');
      return await getSimilarSongs(seed, limit: limit);
    }
  }

  /// Get recommendations for a "Mix" based on multiple songs
  /// Useful for "Daily Mix" or "Discover Weekly" features
  Future<List<Song>> getMixRecommendations(
    String userId,
    List<Song> seedSongs, {
    int limit = 30,
  }) async {
    try {
      final recommendations = <Song>[];
      final addedIds = <String>{};

      // Add seed songs
      for (final song in seedSongs) {
        addedIds.add(song.videoId);
      }

      // For each seed, get similar songs
      for (final seed in seedSongs.take(5)) {
        final similar = await getSimilarSongs(seed, limit: 3);
        for (final song in similar) {
          if (!addedIds.contains(song.videoId)) {
            recommendations.add(song);
            addedIds.add(song.videoId);
          }
        }
      }

      // Fill remaining with personalized recommendations
      if (recommendations.length < limit) {
        final personalized = await getPersonalizedRecommendations(
          userId,
          limit: limit - recommendations.length,
        );

        for (final song in personalized) {
          if (!addedIds.contains(song.videoId)) {
            recommendations.add(song);
            addedIds.add(song.videoId);

            if (recommendations.length >= limit) break;
          }
        }
      }

      // Shuffle for variety
      recommendations.shuffle(Random());

      return recommendations.take(limit).toList();
    } catch (e) {
      print('❌ Error generating mix: $e');
      return [];
    }
  }

  /// Calculate similarity score between two songs
  /// Based on channel name, duration, etc.
  double calculateSimilarity(Song song1, Song song2) {
    double score = 0.0;

    // Same channel = high similarity
    if (song1.channelName.toLowerCase() == song2.channelName.toLowerCase()) {
      score += 0.7;
    }

    // Similar duration (±20%) = moderate similarity
    final durationRatio = song1.duration.inSeconds / song2.duration.inSeconds;
    if (durationRatio >= 0.8 && durationRatio <= 1.2) {
      score += 0.3;
    }

    return score;
  }
}
