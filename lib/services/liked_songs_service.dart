import 'package:firebase_database/firebase_database.dart';
import '../models/song.dart';

class LikedSongsService {
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  // Add song to liked songs
  Future<void> likeSong(String userId, Song song) async {
    await _database.child('likedSongs/$userId/${song.videoId}').set({
      'videoId': song.videoId,
      'title': song.title,
      'channelName': song.channelName,
      'thumbnailUrl': song.thumbnailUrl,
      'durationSeconds': song.duration.inSeconds,
      'likedAt': DateTime.now().millisecondsSinceEpoch,
    });
  }

  // Remove song from liked songs
  Future<void> unlikeSong(String userId, String videoId) async {
    await _database.child('likedSongs/$userId/$videoId').remove();
  }

  // Check if song is liked
  Future<bool> isSongLiked(String userId, String videoId) async {
    final snapshot = await _database.child('likedSongs/$userId/$videoId').get();
    return snapshot.exists;
  }

  // Get all liked songs for a user
  Stream<List<Song>> getLikedSongs(String userId) {
    return _database.child('likedSongs/$userId').onValue.map((event) {
      if (!event.snapshot.exists) return <Song>[];

      final data = event.snapshot.value as Map<dynamic, dynamic>?;
      if (data == null) return <Song>[];

      return data.entries.map((entry) {
        final songData = Map<String, dynamic>.from(entry.value as Map);
        return Song(
          videoId: songData['videoId'] as String,
          title: songData['title'] as String,
          channelName: songData['channelName'] as String,
          thumbnailUrl: songData['thumbnailUrl'] as String,
          duration: Duration(seconds: songData['durationSeconds'] as int),
        );
      }).toList()
        ..sort((a, b) {
          // Sort by likedAt timestamp (most recent first)
          final aData = data[a.videoId] as Map;
          final bData = data[b.videoId] as Map;
          final aTime = aData['likedAt'] as int;
          final bTime = bData['likedAt'] as int;
          return bTime.compareTo(aTime);
        });
    });
  }

  // Toggle like status
  Future<void> toggleLike(String userId, Song song) async {
    final isLiked = await isSongLiked(userId, song.videoId);
    if (isLiked) {
      await unlikeSong(userId, song.videoId);
    } else {
      await likeSong(userId, song);
    }
  }
}
