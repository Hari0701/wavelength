import 'package:firebase_database/firebase_database.dart';
import '../models/song.dart';

class HistoryService {
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  // Add song to listening history
  Future<void> addToHistory(String userId, Song song) async {
    final historyRef = _database.child('users/$userId/history');

    final historyItem = {
      'videoId': song.videoId,
      'title': song.title,
      'channelName': song.channelName,
      'thumbnailUrl': song.thumbnailUrl,
      'durationSeconds': song.duration.inSeconds,
      'playedAt': ServerValue.timestamp,
    };

    await historyRef.push().set(historyItem);
  }

  // Increment play count for a song
  Future<void> incrementPlayCount(String userId, String videoId) async {
    final playCountRef = _database.child('users/$userId/playCounts/$videoId');

    await playCountRef.runTransaction((Object? current) {
      if (current == null) {
        return Transaction.success(1);
      } else if (current is int) {
        return Transaction.success(current + 1);
      } else {
        return Transaction.success(1);
      }
    });
  }

  // Get most played songs
  Future<List<Map<String, dynamic>>> getMostPlayed(String userId, {int limit = 20}) async {
    final playCountsRef = _database.child('users/$userId/playCounts');
    final snapshot = await playCountsRef.get();

    if (!snapshot.exists) return [];

    final playCounts = <Map<String, dynamic>>[];
    final data = snapshot.value as Map<dynamic, dynamic>;

    data.forEach((videoId, count) {
      playCounts.add({
        'videoId': videoId as String,
        'playCount': count as int,
      });
    });

    // Sort by play count
    playCounts.sort((a, b) => (b['playCount'] as int).compareTo(a['playCount'] as int));

    return playCounts.take(limit).toList();
  }

  // Get song details from history (most recent occurrence)
  Future<Song?> getSongFromHistory(String userId, String videoId) async {
    final historyRef = _database.child('users/$userId/history');
    final snapshot = await historyRef
        .orderByChild('videoId')
        .equalTo(videoId)
        .limitToLast(1)
        .get();

    if (!snapshot.exists) return null;

    final data = snapshot.value as Map<dynamic, dynamic>;
    final songData = data.values.first as Map<dynamic, dynamic>;

    return Song(
      videoId: songData['videoId'] as String,
      title: songData['title'] as String,
      channelName: songData['channelName'] as String,
      thumbnailUrl: songData['thumbnailUrl'] as String,
      duration: Duration(seconds: songData['durationSeconds'] as int),
    );
  }

  // Get recent history
  Future<List<Song>> getRecentHistory(String userId, {int limit = 20}) async {
    final historyRef = _database.child('users/$userId/history');
    final snapshot = await historyRef
        .orderByChild('playedAt')
        .limitToLast(limit)
        .get();

    if (!snapshot.exists) return [];

    final songs = <Song>[];
    final data = snapshot.value as Map<dynamic, dynamic>;
    final seen = <String>{};

    // Convert to list and reverse (newest first)
    final items = data.values.toList().reversed;

    for (final item in items) {
      final songData = item as Map<dynamic, dynamic>;
      final videoId = songData['videoId'] as String;

      // Skip duplicates
      if (seen.contains(videoId)) continue;
      seen.add(videoId);

      songs.add(Song(
        videoId: videoId,
        title: songData['title'] as String,
        channelName: songData['channelName'] as String,
        thumbnailUrl: songData['thumbnailUrl'] as String,
        duration: Duration(seconds: songData['durationSeconds'] as int),
      ));
    }

    return songs;
  }

  // Get recommendations based on play count and likes
  Future<List<Song>> getRecommendations(String userId, {int limit = 10}) async {
    final mostPlayed = await getMostPlayed(userId, limit: limit);
    final recommendations = <Song>[];

    for (final item in mostPlayed) {
      final song = await getSongFromHistory(userId, item['videoId'] as String);
      if (song != null) {
        recommendations.add(song);
      }
    }

    return recommendations;
  }

  // Clear history
  Future<void> clearHistory(String userId) async {
    await _database.child('users/$userId/history').remove();
    await _database.child('users/$userId/playCounts').remove();
  }
}
