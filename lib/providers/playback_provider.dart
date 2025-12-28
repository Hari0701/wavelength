import 'dart:async';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import '../services/audio_service.dart';
import '../services/sync_service.dart';
import '../models/song.dart';

class PlaybackProvider with ChangeNotifier {
  final AudioPlayerService _audioService;
  final SyncService _syncService;

  PlaybackProvider(this._audioService, this._syncService) {
    _init();
  }

  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration _bufferedPosition = Duration.zero;
  Song? _currentSong;

  // Two types of loading
  bool _isBlockingLoad = false; // Full UI blocker
  bool _isBackgroundLoad = false; // Just disable skip buttons
  bool _isSyncing = false; // Syncing state from other user

  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<Duration>? _bufferedPositionSubscription;
  StreamSubscription<PlayerState>? _playerStateSubscription;
  StreamSubscription<bool>? _blockingLoadSubscription;
  StreamSubscription<bool>? _backgroundLoadSubscription;
  StreamSubscription<bool>? _syncingSubscription;

  bool get isPlaying => _isPlaying;
  Duration get position => _position;
  Duration get duration => _duration;
  Duration get bufferedPosition => _bufferedPosition;
  Song? get currentSong => _currentSong;
  bool get isBlockingLoad => _isBlockingLoad;
  bool get isBackgroundLoad => _isBackgroundLoad;
  bool get isSyncing => _isSyncing;

  // For UI: show blocking loader OR disable buttons during background load
  bool get isLoading => _isBlockingLoad || _isBackgroundLoad;

  void _init() {
    // Listen to position changes
    _positionSubscription = _audioService.positionStream.listen((pos) {
      _position = pos;
      notifyListeners();
    });

    // Listen to buffered position changes
    _bufferedPositionSubscription = _audioService.bufferedPositionStream.listen((bufferedPos) {
      _bufferedPosition = bufferedPos;
      notifyListeners();
    });

    // Listen to player state changes
    _playerStateSubscription = _audioService.playerStateStream.listen((state) {
      _isPlaying = state.playing;
      _duration = _audioService.duration ?? Duration.zero;
      _currentSong = _audioService.currentSong;
      notifyListeners();
    });

    // Listen to blocking load state (first song)
    _blockingLoadSubscription = _audioService.blockingLoadStream.listen((
      loading,
    ) {
      _isBlockingLoad = loading;
      // Reset position and buffered position when starting to load a new song
      if (loading) {
        _position = Duration.zero;
        _bufferedPosition = Duration.zero;
        _duration = Duration.zero;
      }
      notifyListeners();
    });

    // Listen to background load state (subsequent songs)
    _backgroundLoadSubscription = _audioService.backgroundLoadStream.listen((
      loading,
    ) {
      _isBackgroundLoad = loading;
      // Reset position and buffered position when starting to load a new song
      if (loading) {
        _position = Duration.zero;
        _bufferedPosition = Duration.zero;
        _duration = Duration.zero;
      }
      notifyListeners();
    });

    // Listen to syncing state
    _syncingSubscription = _syncService.syncingStream.listen((syncing) {
      _isSyncing = syncing;
      notifyListeners();
    });
  }

  Future<void> play() async {
    try {
      // Optimistically update state immediately for instant UI feedback
      _isPlaying = true;
      notifyListeners();

      await _syncService.play();
    } catch (e) {
      print('Error playing: $e');
      // Revert on error
      _isPlaying = false;
      notifyListeners();
    }
  }

  Future<void> pause() async {
    try {
      // Optimistically update state immediately for instant UI feedback
      _isPlaying = false;
      notifyListeners();

      await _syncService.pause();
    } catch (e) {
      print('Error pausing: $e');
      // Revert on error
      _isPlaying = true;
      notifyListeners();
    }
  }

  Future<void> togglePlayPause() async {
    if (_isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> seek(Duration position) async {
    try {
      await _syncService.seek(position);
    } catch (e) {
      print('Error seeking: $e');
    }
  }

  Future<void> skipToNext() async {
    try {
      await _syncService.skipToNext();
    } catch (e) {
      print('Error skipping to next: $e');
    }
  }

  Future<void> skipToPrevious() async {
    try {
      await _syncService.skipToPrevious();
    } catch (e) {
      print('Error skipping to previous: $e');
    }
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _bufferedPositionSubscription?.cancel();
    _playerStateSubscription?.cancel();
    _blockingLoadSubscription?.cancel();
    _backgroundLoadSubscription?.cancel();
    _syncingSubscription?.cancel();
    super.dispose();
  }
}
