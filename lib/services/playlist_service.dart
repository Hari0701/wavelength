import 'package:firebase_database/firebase_database.dart';
import 'package:uuid/uuid.dart';
import '../models/playlist.dart';
import '../models/song.dart';

class PlaylistService {
  final DatabaseReference _database = FirebaseDatabase.instance.ref();
  final Uuid _uuid = const Uuid();

  // Create a new playlist
  Future<Playlist> createPlaylist(String userId, String name) async {
    final id = _uuid.v4();
    final playlist = Playlist(
      id: id,
      name: name,
      userId: userId,
      songs: [],
      createdAt: DateTime.now(),
    );

    await _database.child('playlists/$userId/$id').set(playlist.toJson());
    return playlist;
  }

  // Get all playlists for a user
  Stream<List<Playlist>> getUserPlaylists(String userId) {
    return _database.child('playlists/$userId').onValue.map((event) {
      if (!event.snapshot.exists) return <Playlist>[];

      final data = event.snapshot.value as Map<dynamic, dynamic>?;
      if (data == null) return <Playlist>[];

      return data.entries.map((entry) {
        final playlistData = Map<String, dynamic>.from(entry.value as Map);
        return Playlist.fromJson(playlistData);
      }).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    });
  }

  // Get a specific playlist
  Future<Playlist?> getPlaylist(String userId, String playlistId) async {
    final snapshot = await _database.child('playlists/$userId/$playlistId').get();
    if (!snapshot.exists) return null;

    final data = Map<String, dynamic>.from(snapshot.value as Map);
    return Playlist.fromJson(data);
  }

  // Add song to playlist
  Future<void> addSongToPlaylist(String userId, String playlistId, Song song) async {
    final playlist = await getPlaylist(userId, playlistId);
    if (playlist == null) return;

    // Check if song already exists
    if (playlist.songs.any((s) => s.videoId == song.videoId)) {
      return;
    }

    final updatedSongs = [...playlist.songs, song];
    final updatedPlaylist = playlist.copyWith(songs: updatedSongs);

    await _database.child('playlists/$userId/$playlistId').set(updatedPlaylist.toJson());
  }

  // Remove song from playlist
  Future<void> removeSongFromPlaylist(String userId, String playlistId, String videoId) async {
    final playlist = await getPlaylist(userId, playlistId);
    if (playlist == null) return;

    final updatedSongs = playlist.songs.where((s) => s.videoId != videoId).toList();
    final updatedPlaylist = playlist.copyWith(songs: updatedSongs);

    await _database.child('playlists/$userId/$playlistId').set(updatedPlaylist.toJson());
  }

  // Rename playlist
  Future<void> renamePlaylist(String userId, String playlistId, String newName) async {
    await _database.child('playlists/$userId/$playlistId/name').set(newName);
  }

  // Delete playlist
  Future<void> deletePlaylist(String userId, String playlistId) async {
    await _database.child('playlists/$userId/$playlistId').remove();
  }

  // Reorder songs in playlist
  Future<void> reorderSongs(String userId, String playlistId, int oldIndex, int newIndex) async {
    final playlist = await getPlaylist(userId, playlistId);
    if (playlist == null) return;

    final songs = List<Song>.from(playlist.songs);
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }

    final song = songs.removeAt(oldIndex);
    songs.insert(newIndex, song);

    final updatedPlaylist = playlist.copyWith(songs: songs);
    await _database.child('playlists/$userId/$playlistId').set(updatedPlaylist.toJson());
  }
}
