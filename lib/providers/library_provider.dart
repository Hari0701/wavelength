import 'dart:async';
import 'package:flutter/material.dart';
import '../models/song.dart';
import '../models/playlist.dart';
import '../models/downloaded_song.dart';
import '../services/liked_songs_service.dart';
import '../services/playlist_service.dart';
import '../services/download_service.dart';
import '../services/history_service.dart';

class LibraryProvider with ChangeNotifier {
  final LikedSongsService _likedSongsService = LikedSongsService();
  final PlaylistService _playlistService = PlaylistService();
  final DownloadService _downloadService = DownloadService();
  final HistoryService _historyService = HistoryService();

  String? _userId;

  // Liked Songs
  List<Song> _likedSongs = [];
  StreamSubscription<List<Song>>? _likedSongsSubscription;

  // Playlists
  List<Playlist> _playlists = [];
  StreamSubscription<List<Playlist>>? _playlistsSubscription;

  // Downloads
  List<DownloadedSong> _downloads = [];
  Timer? _downloadsRefreshTimer;

  // Frequently Played / History
  List<Song> _frequentlyPlayed = [];
  List<Song> _recentHistory = [];

  List<Song> get likedSongs => _likedSongs;
  List<Playlist> get playlists => _playlists;
  List<DownloadedSong> get downloads => _downloads;
  List<Song> get frequentlyPlayed => _frequentlyPlayed;
  List<Song> get recentHistory => _recentHistory;

  void initialize(String userId) {
    // CRITICAL: Prevent duplicate initialization (memory leaks)
    if (_userId == userId) {
      print('📚 LibraryProvider already initialized for user: $userId');
      return;
    }

    // Clean up previous subscriptions if user changed
    if (_userId != null) {
      print('🧹 Cleaning up previous user data');
      _cleanup();
    }

    _userId = userId;
    print('📚 Initializing LibraryProvider for user: $userId');

    // Listen to liked songs
    _likedSongsSubscription = _likedSongsService.getLikedSongs(userId).listen((songs) {
      _likedSongs = songs;
      notifyListeners();
    });

    // Listen to playlists
    _playlistsSubscription = _playlistService.getUserPlaylists(userId).listen((playlists) {
      _playlists = playlists;
      notifyListeners();
    });

    // Refresh downloads periodically
    _refreshDownloads();
    _downloadsRefreshTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _refreshDownloads();
    });

    // Load history data
    loadHistory();
  }

  void _cleanup() {
    print('🧹 LibraryProvider cleanup started');
    _likedSongsSubscription?.cancel();
    _playlistsSubscription?.cancel();
    _downloadsRefreshTimer?.cancel();
    _likedSongsSubscription = null;
    _playlistsSubscription = null;
    _downloadsRefreshTimer = null;

    // Clear data to prevent stale/duplicate data showing
    _likedSongs = [];
    _playlists = [];
    _downloads = [];
    print('🧹 LibraryProvider cleanup complete');
  }

  Future<void> _refreshDownloads() async {
    _downloads = await _downloadService.getAllDownloads();
    notifyListeners();
  }

  // History Methods
  Future<void> loadHistory() async {
    if (_userId == null) return;

    try {
      // Load frequently played (most played songs)
      _frequentlyPlayed = await _historyService.getRecommendations(_userId!, limit: 12);

      // Load recent history
      _recentHistory = await _historyService.getRecentHistory(_userId!, limit: 12);

      notifyListeners();
    } catch (e) {
      print('Error loading history: $e');
    }
  }

  // Track song play in history
  Future<void> trackSongPlay(Song song) async {
    if (_userId == null) return;

    try {
      await _historyService.addToHistory(_userId!, song);
      await _historyService.incrementPlayCount(_userId!, song.videoId);

      // Refresh history after tracking
      await loadHistory();
    } catch (e) {
      print('Error tracking song play: $e');
    }
  }

  // Liked Songs Methods
  Future<void> toggleLike(Song song) async {
    if (_userId == null) return;
    await _likedSongsService.toggleLike(_userId!, song);
  }

  Future<bool> isSongLiked(String videoId) async {
    if (_userId == null) return false;
    return await _likedSongsService.isSongLiked(_userId!, videoId);
  }

  // Playlist Methods
  Future<Playlist> createPlaylist(String name) async {
    if (_userId == null) throw Exception('User not initialized');
    return await _playlistService.createPlaylist(_userId!, name);
  }

  Future<void> deletePlaylist(String playlistId) async {
    if (_userId == null) return;
    await _playlistService.deletePlaylist(_userId!, playlistId);
  }

  Future<void> renamePlaylist(String playlistId, String newName) async {
    if (_userId == null) return;
    await _playlistService.renamePlaylist(_userId!, playlistId, newName);
  }

  Future<void> addSongToPlaylist(String playlistId, Song song) async {
    if (_userId == null) return;
    await _playlistService.addSongToPlaylist(_userId!, playlistId, song);
  }

  Future<void> removeSongFromPlaylist(String playlistId, String videoId) async {
    if (_userId == null) return;
    await _playlistService.removeSongFromPlaylist(_userId!, playlistId, videoId);
  }

  Future<void> reorderPlaylistSongs(String playlistId, int oldIndex, int newIndex) async {
    if (_userId == null) return;
    await _playlistService.reorderSongs(_userId!, playlistId, oldIndex, newIndex);
  }

  // Download Methods
  Future<void> downloadSong(Song song) async {
    await _downloadService.downloadSong(song);
    _refreshDownloads();
  }

  Future<void> cancelDownload(String videoId) async {
    await _downloadService.cancelDownload(videoId);
    _refreshDownloads();
  }

  Future<void> deleteDownload(String videoId) async {
    await _downloadService.deleteDownload(videoId);
    _refreshDownloads();
  }

  Future<bool> isDownloaded(String videoId) async {
    return await _downloadService.isDownloaded(videoId);
  }

  bool isDownloading(String videoId) {
    return _downloadService.isDownloading(videoId);
  }

  Stream<double> getDownloadProgress(String videoId) {
    return _downloadService.getDownloadProgress(videoId);
  }

  Future<String?> getDownloadedFilePath(String videoId) async {
    return await _downloadService.getDownloadedFilePath(videoId);
  }

  Future<Map<String, dynamic>> getStorageInfo() async {
    return await _downloadService.getStorageInfo();
  }

  Future<void> clearAllDownloads() async {
    await _downloadService.clearAllDownloads();
    _refreshDownloads();
  }

  @override
  void dispose() {
    _cleanup();
    super.dispose();
  }
}
