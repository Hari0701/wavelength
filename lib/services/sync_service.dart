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

  // Start syncing for a room
  void startSync(String roomCode, String userId) {
    _currentRoomCode = roomCode;

    // Listen to room updates
    _roomSubscription = _firebaseService.listenToRoom(roomCode).listen((room) {
      if (room != null && !_isLocalUpdate) {
        _handleRoomUpdate(room);
      }
      _isLocalUpdate = false;
    });

    // Listen to local playback completion
    _audioService.playbackCompletedStream.listen((_) {
      _handleSongCompleted();
    });

    // Periodically sync position (every 5 seconds)
    _positionUpdateTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _syncPosition(),
    );
  }

  // Handle room updates from Firebase
  Future<void> _handleRoomUpdate(Room room) async {
    if (_isSyncing) return;
    _isSyncing = true;

    try {
      final currentSong = room.currentSong;

      // Check if we need to load a new song
      if (currentSong != null &&
          _audioService.currentSong?.videoId != currentSong.song.videoId) {
        await _audioService.playSong(currentSong.song);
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

  // Update playback state (called by local user actions)
  Future<void> updatePlayback({bool? isPlaying, int? positionMs}) async {
    if (_currentRoomCode == null) return;

    _isLocalUpdate = true;
    await _firebaseService.updatePlaybackState(
      code: _currentRoomCode!,
      isPlaying: isPlaying,
      positionMs: positionMs,
    );
  }

  // Play
  Future<void> play() async {
    await _audioService.play();
    await updatePlayback(isPlaying: true);
  }

  // Pause
  Future<void> pause() async {
    await _audioService.pause();
    await updatePlayback(
      isPlaying: false,
      positionMs: _audioService.position.inMilliseconds,
    );
  }

  // Seek
  Future<void> seek(Duration position) async {
    await _audioService.seek(position);
    await updatePlayback(positionMs: position.inMilliseconds);
  }

  // Skip to next
  Future<void> skipToNext() async {
    if (_currentRoomCode == null) return;

    _isLocalUpdate = true;
    await _firebaseService.skipToNext(_currentRoomCode!);
  }

  // Skip to previous
  Future<void> skipToPrevious() async {
    if (_currentRoomCode == null) return;

    _isLocalUpdate = true;
    await _firebaseService.skipToPrevious(_currentRoomCode!);
  }

  // Sync position periodically
  Future<void> _syncPosition() async {
    if (_currentRoomCode == null || !_audioService.isPlaying) return;

    final position = _audioService.position.inMilliseconds;
    await _firebaseService.updatePlaybackState(
      code: _currentRoomCode!,
      positionMs: position,
    );
  }

  // Handle song completion
  Future<void> _handleSongCompleted() async {
    if (_currentRoomCode == null) return;

    // Automatically skip to next song
    await skipToNext();
  }

  // Stop syncing
  void stopSync() {
    _roomSubscription?.cancel();
    _positionSubscription?.cancel();
    _positionUpdateTimer?.cancel();

    _currentRoomCode = null;
  }

  void dispose() {
    stopSync();
  }
}
