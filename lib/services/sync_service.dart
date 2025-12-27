import 'dart:async';
import '../models/room.dart';
import 'audio_service.dart';
import 'firebase_service.dart';

class SyncService {
  final FirebaseService _firebaseService;
  final AudioPlayerService _audioService;

  SyncService(this._firebaseService, this._audioService);

  StreamSubscription<Room?>? _roomSubscription;
  StreamSubscription<Duration>? _positionSubscription;
  Timer? _positionUpdateTimer;

  String? _currentRoomCode;
  bool _isSyncing = false;
  bool _isLocalUpdate = false;
  bool _isFirstSong = true; // Track if this is the first song

  void startSync(String roomCode, String userId) {
    _currentRoomCode = roomCode;
    _isFirstSong = true; // Reset on new room

    _roomSubscription = _firebaseService.listenToRoom(roomCode).listen((room) {
      if (room != null && !_isLocalUpdate) {
        _handleRoomUpdate(room);
      }
      _isLocalUpdate = false;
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

    try {
      final currentSong = room.currentSong;

      // Check if song has changed
      if (currentSong != null &&
          _audioService.currentSong?.videoId != currentSong.song.videoId) {
        print('🔄 Song changed: ${currentSong.song.title}');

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
      }

      // Sync play/pause state
      if (room.isPlaying && !_audioService.isPlaying) {
        await _audioService.play();
      } else if (!room.isPlaying && _audioService.isPlaying) {
        await _audioService.pause();
      }

      // Sync position (if difference is more than 2 seconds)
      final currentPosition = _audioService.position.inMilliseconds;
      final targetPosition = room.positionMs;

      if ((currentPosition - targetPosition).abs() > 2000) {
        await _audioService.seek(Duration(milliseconds: targetPosition));
      }
    } catch (e) {
      print('Error handling room update: $e');
    } finally {
      _isSyncing = false;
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

    _isLocalUpdate = true;
    await _firebaseService.skipToNext(_currentRoomCode!);
  }

  Future<void> skipToPrevious() async {
    if (_currentRoomCode == null) return;

    _isLocalUpdate = true;
    await _firebaseService.skipToPrevious(_currentRoomCode!);
  }

  Future<void> _syncPosition() async {
    if (_currentRoomCode == null || !_audioService.isPlaying) return;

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

  void stopSync() {
    _roomSubscription?.cancel();
    _positionSubscription?.cancel();
    _positionUpdateTimer?.cancel();

    _currentRoomCode = null;
    _isFirstSong = true; // Reset for next room
  }

  void dispose() {
    stopSync();
  }
}
