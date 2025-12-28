import 'dart:async';
import '../models/room.dart';
import '../models/song.dart';
import 'audio_service.dart';
import 'firebase_service.dart';
import 'preload_service.dart';

class SyncService {
  final FirebaseService _firebaseService;
  final AudioPlayerService _audioService;
  final PreloadService _preloadService = PreloadService();

  SyncService(this._firebaseService, this._audioService);

  StreamSubscription<Room?>? _roomSubscription;
  StreamSubscription<Duration>? _positionSubscription;
  Timer? _positionUpdateTimer;

  String? _currentRoomCode;
  bool _isSyncing = false;
  bool _isLocalUpdate = false;
  bool _isFirstSong = true; // Track if this is the first song
  Room? _lastKnownRoomState; // Track the last known room state from Firebase
  DateTime? _lastRoomStateUpdate; // Track when last Firebase update arrived

  final StreamController<bool> _syncingController =
      StreamController<bool>.broadcast();
  Stream<bool> get syncingStream => _syncingController.stream;
  bool get isSyncing => _isSyncing;

  void startSync(String roomCode, String userId) {
    _currentRoomCode = roomCode;
    _isFirstSong = true; // Reset on new room

    // Set up notification control callbacks
    _audioService.onPlayFromNotification = () async => await play();
    _audioService.onPauseFromNotification = () async => await pause();
    _audioService.onSkipToNextFromNotification = () async => await skipToNext();
    _audioService.onSkipToPreviousFromNotification = () async => await skipToPrevious();

    _roomSubscription = _firebaseService.listenToRoom(roomCode).listen((room) {
      if (room != null) {
        // Allow local updates to trigger playback (for next/prev to auto-play)
        // But mark as local to avoid infinite loops in other operations
        final wasLocalUpdate = _isLocalUpdate;
        _isLocalUpdate = false;

        _handleRoomUpdate(room);
      }
    });

    _audioService.playbackCompletedStream.listen((_) {
      _handleSongCompleted();
    });

    _positionUpdateTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _syncPosition(),
    );
  }

  Future<void> _handleRoomUpdate(Room room) async {
    if (_isSyncing) return;
    _isSyncing = true;
    _syncingController.add(true);

    // Store the latest room state from Firebase with timestamp
    _lastKnownRoomState = room;
    _lastRoomStateUpdate = DateTime.now();

    try {
      final currentSong = room.currentSong;
      bool songChanged = false;

      // Check if song has changed - ALWAYS check this FIRST
      if (currentSong != null &&
          _audioService.currentSong?.videoId != currentSong.song.videoId) {
        print('🔄 Song changed: ${currentSong.song.title}');
        songChanged = true;

        // IMPORTANT: Stop current song immediately before loading new one
        await _audioService.stop();

        // Only show blocking loader for FIRST song
        // All subsequent songs load silently in background
        final showBlockingLoader = _isFirstSong;
        _isFirstSong = false;

        await _audioService.playSong(
          currentSong.song,
          showBlockingLoader: showBlockingLoader,
        );

        // CRITICAL: Explicitly reset position to 0ms after loading new song
        await _audioService.seek(Duration.zero);

        // Update Firebase to confirm position is at 0
        await _firebaseService.updatePlaybackState(
          code: _currentRoomCode!,
          positionMs: 0,
          isPlaying: room.isPlaying,
        );

        // Preload next songs in background
        _preloadNextSongs(room);
      }

      // Sync play/pause state ONLY if song didn't change
      // (playSong already handles the playing state)
      if (!songChanged) {
        if (room.isPlaying && !_audioService.isPlaying) {
          await _audioService.play();
        } else if (!room.isPlaying && _audioService.isPlaying) {
          await _audioService.pause();
        }
      }

      // Sync position only when music is actually playing
      // Don't sync when both paused to avoid position jumps
      if (room.isPlaying && _audioService.isPlaying) {
        final currentPosition = _audioService.position.inMilliseconds;
        final targetPosition = room.positionMs;

        if ((currentPosition - targetPosition).abs() > 1000) {
          await _audioService.seek(Duration(milliseconds: targetPosition));
        }
      }
    } catch (e) {
      print('Error handling room update: $e');
    } finally {
      _isSyncing = false;
      _syncingController.add(false);
    }
  }

  Future<void> updatePlayback({bool? isPlaying, int? positionMs}) async {
    if (_currentRoomCode == null) return;

    _isLocalUpdate = true;
    await _firebaseService.updatePlaybackState(
      code: _currentRoomCode!,
      isPlaying: isPlaying,
      positionMs: positionMs,
    );
  }

  Future<void> play() async {
    await _audioService.play();
    await updatePlayback(isPlaying: true);
  }

  Future<void> pause() async {
    await _audioService.pause();
    await updatePlayback(
      isPlaying: false,
      positionMs: _audioService.position.inMilliseconds,
    );
  }

  Future<void> seek(Duration position) async {
    await _audioService.seek(position);
    await updatePlayback(positionMs: position.inMilliseconds);
  }

  Future<void> skipToNext() async {
    if (_currentRoomCode == null) return;

    // Optimistic update: stop current audio immediately for instant feedback
    await _audioService.stop();

    _isLocalUpdate = true;
    await _firebaseService.skipToNext(_currentRoomCode!);
  }

  Future<void> skipToPrevious() async {
    if (_currentRoomCode == null) return;

    // Optimistic update: stop current audio immediately for instant feedback
    await _audioService.stop();

    _isLocalUpdate = true;
    await _firebaseService.skipToPrevious(_currentRoomCode!);
  }

  Future<void> jumpToSong(int index) async {
    if (_currentRoomCode == null) return;

    // Optimistic update: stop current audio immediately for instant feedback
    await _audioService.stop();

    _isLocalUpdate = true;
    await _firebaseService.jumpToSong(_currentRoomCode!, index);
  }

  Future<void> _syncPosition() async {
    // Don't sync if no room or if we're currently processing a room update
    if (_currentRoomCode == null || _isSyncing) return;

    // CRITICAL FIX: Check BOTH local playback state AND Firebase room state
    // Additionally, ensure the room state is fresh (not stale from network delay)
    final roomStateFresh = _lastRoomStateUpdate != null &&
        DateTime.now().difference(_lastRoomStateUpdate!).inSeconds < 10;

    final shouldSync = _audioService.isPlaying &&
                      (_lastKnownRoomState?.isPlaying ?? false) &&
                      roomStateFresh; // Don't sync if room state is stale

    if (!shouldSync) return;

    final position = _audioService.position.inMilliseconds;
    await _firebaseService.updatePlaybackState(
      code: _currentRoomCode!,
      positionMs: position,
    );
  }

  Future<void> _handleSongCompleted() async {
    if (_currentRoomCode == null) return;
    print('✅ Song completed, skipping to next');
    await skipToNext();
  }

  void _preloadNextSongs(Room room) {
    if (room.currentSongIndex == null || room.queue.isEmpty) return;

    final currentIndex = room.currentSongIndex!;
    final nextIndex = currentIndex + 1;

    // Buffer the immediate next song in audio player
    if (nextIndex < room.queue.length) {
      final nextSong = room.queue[nextIndex].song;
      _audioService.bufferNextSong(nextSong);
    }

    // Warm up next 2 songs in proxy
    final nextSongs = <Song>[];
    for (int i = 1; i <= 2; i++) {
      final idx = currentIndex + i;
      if (idx < room.queue.length) {
        nextSongs.add(room.queue[idx].song);
      }
    }

    if (nextSongs.isNotEmpty) {
      print('🔄 Warming up next ${nextSongs.length} songs in proxy');
      _preloadService.warmUpNextSongs(nextSongs);
    }
  }

  void stopSync() {
    _roomSubscription?.cancel();
    _positionSubscription?.cancel();
    _positionUpdateTimer?.cancel();

    // CRITICAL: Clear notification callbacks to prevent interference with personal mode
    _audioService.onPlayFromNotification = null;
    _audioService.onPauseFromNotification = null;
    _audioService.onSkipToNextFromNotification = null;
    _audioService.onSkipToPreviousFromNotification = null;

    // Clear buffered next song to free memory
    _audioService.clearBuffer();

    _currentRoomCode = null;
    _isFirstSong = true; // Reset for next room
    _lastKnownRoomState = null; // Clear room state
  }

  void dispose() {
    stopSync();
    _syncingController.close();
  }
}
