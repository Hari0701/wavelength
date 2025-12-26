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
  Song? _currentSong;

  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<PlayerState>? _playerStateSubscription;

  bool get isPlaying => _isPlaying;
  Duration get position => _position;
  Duration get duration => _duration;
  Song? get currentSong => _currentSong;

  void _init() {
    // Listen to position changes
    _positionSubscription = _audioService.positionStream.listen((pos) {
      _position = pos;
      notifyListeners();
    });

    // Listen to player state changes
    _playerStateSubscription = _audioService.playerStateStream.listen((state) {
      _isPlaying = state.playing;
      _duration = _audioService.duration ?? Duration.zero;
      _currentSong = _audioService.currentSong;
      notifyListeners();
    });
  }

  // Play
  Future<void> play() async {
    try {
      await _syncService.play();
    } catch (e) {
      print('Error playing: $e');
    }
  }

  // Pause
  Future<void> pause() async {
    try {
      await _syncService.pause();
    } catch (e) {
      print('Error pausing: $e');
    }
  }

  // Toggle play/pause
  Future<void> togglePlayPause() async {
    if (_isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  // Seek
  Future<void> seek(Duration position) async {
    try {
      await _syncService.seek(position);
    } catch (e) {
      print('Error seeking: $e');
    }
  }

  // Skip to next
  Future<void> skipToNext() async {
    try {
      await _syncService.skipToNext();
    } catch (e) {
      print('Error skipping to next: $e');
    }
  }

  // Skip to previous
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
    _playerStateSubscription?.cancel();
    super.dispose();
  }
}
