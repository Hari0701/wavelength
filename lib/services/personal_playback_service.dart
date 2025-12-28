import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/song.dart';
import '../models/queue_item.dart';
import '../models/user.dart';
import 'audio_service.dart';
import 'history_service.dart';

class PersonalPlaybackService with ChangeNotifier {
  final AudioPlayerService _audioService;
  final HistoryService _historyService = HistoryService();

  PersonalPlaybackService(this._audioService);

  final List<QueueItem> _queue = [];
  int _currentIndex = 0;
  bool _isPlaying = false;
  bool _isLoading = false;  // Track loading state
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration _bufferedPosition = Duration.zero;
  User? _currentUser;

  // Stream subscriptions for proper cleanup
  StreamSubscription? _playerStateSubscription;
  StreamSubscription? _positionSubscription;
  StreamSubscription? _bufferedPositionSubscription;
  StreamSubscription? _completionSubscription;

  List<QueueItem> get queue => _queue;
  int get currentIndex => _currentIndex;
  QueueItem? get currentSong => _queue.isNotEmpty && _currentIndex < _queue.length
      ? _queue[_currentIndex]
      : null;
  bool get isPlaying => _isPlaying;
  bool get isLoading => _isLoading;  // Expose loading state
  Duration get position => _position;
  Duration get duration => _duration;
  Duration get bufferedPosition => _bufferedPosition;
  User? get currentUser => _currentUser;

  void initialize(User user) {
    _currentUser = user;

    // Set up notification control callbacks for personal mode
    _audioService.onPlayFromNotification = () async => await play();
    _audioService.onPauseFromNotification = () async => await pause();
    _audioService.onSkipToNextFromNotification = () async => await skipToNext();
    _audioService.onSkipToPreviousFromNotification = () async => await skipToPrevious();

    // Cancel any existing subscriptions before creating new ones
    _playerStateSubscription?.cancel();
    _positionSubscription?.cancel();
    _bufferedPositionSubscription?.cancel();
    _completionSubscription?.cancel();

    // Listen to playback state
    _playerStateSubscription = _audioService.playerStateStream.listen((state) {
      _isPlaying = state.playing;
      // If playing, loading is definitely done
      if (state.playing) {
        _isLoading = false;
      }
      notifyListeners();
    });

    // Listen to position
    _positionSubscription = _audioService.positionStream.listen((pos) {
      _position = pos;
      // Update duration from player (no separate duration stream)
      final currentDuration = _audioService.duration;
      if (currentDuration != null && currentDuration != _duration) {
        _duration = currentDuration;
      }
      notifyListeners();
    });

    // Listen to buffered position
    _bufferedPositionSubscription = _audioService.bufferedPositionStream.listen((bufferedPos) {
      _bufferedPosition = bufferedPos;
      notifyListeners();
    });

    // Listen to song completion
    _completionSubscription = _audioService.playbackCompletedStream.listen((_) {
      skipToNext();
    });
  }

  Future<void> addToQueue(Song song, {bool addNext = false}) async {
    if (_currentUser == null) return;

    final queueItem = QueueItem(song: song, addedBy: _currentUser!);

    if (addNext && _queue.isNotEmpty) {
      // Add after current song
      _queue.insert(_currentIndex + 1, queueItem);
    } else {
      // Add to end
      _queue.add(queueItem);
    }

    // If queue was empty, start playing
    if (_queue.length == 1) {
      await _playSongAtIndex(0);
    }

    notifyListeners();
  }

  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _queue.length) return;

    // If removing current song, skip to next
    if (index == _currentIndex) {
      await skipToNext();
    }

    _queue.removeAt(index);

    // Adjust current index if needed
    if (index < _currentIndex) {
      _currentIndex--;
    }

    notifyListeners();
  }

  void reorderQueue(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _queue.length) return;
    if (newIndex < 0 || newIndex > _queue.length) return;

    // Adjust newIndex if dragging down (ReorderableListView quirk)
    if (newIndex > oldIndex) {
      newIndex -= 1;
    }

    // Don't allow reordering the currently playing song
    if (oldIndex == _currentIndex || newIndex == _currentIndex) {
      return;
    }

    // Move the item
    final item = _queue.removeAt(oldIndex);
    _queue.insert(newIndex, item);

    // Adjust current index if needed
    if (oldIndex < _currentIndex && newIndex >= _currentIndex) {
      // Item moved from before current to after current
      _currentIndex--;
    } else if (oldIndex > _currentIndex && newIndex <= _currentIndex) {
      // Item moved from after current to before current
      _currentIndex++;
    }

    notifyListeners();
  }

  Future<void> _playSongAtIndex(int index) async {
    if (index < 0 || index >= _queue.length) return;

    _currentIndex = index;
    final song = _queue[index].song;

    // Show loading indicator and reset position/buffered position
    _isLoading = true;
    _position = Duration.zero;
    _bufferedPosition = Duration.zero;
    _duration = Duration.zero;
    notifyListeners();

    try {
      await _audioService.playSong(song);
      _isPlaying = true;

      // Track in history
      if (_currentUser != null) {
        await _historyService.addToHistory(_currentUser!.id, song);
        await _historyService.incrementPlayCount(_currentUser!.id, song.videoId);
      }
    } finally {
      // Hide loading indicator
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> play() async {
    if (currentSong == null) return;

    if (_audioService.currentSong?.videoId == currentSong!.song.videoId) {
      // Resume current song
      await _audioService.play();
    } else {
      // Play song at current index
      await _playSongAtIndex(_currentIndex);
    }

    _isPlaying = true;
    notifyListeners();
  }

  Future<void> pause() async {
    await _audioService.pause();
    _isPlaying = false;
    notifyListeners();
  }

  Future<void> togglePlayPause() async {
    if (_isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> skipToNext() async {
    if (_queue.isEmpty) return;

    await _audioService.stop();

    if (_currentIndex < _queue.length - 1) {
      await _playSongAtIndex(_currentIndex + 1);
    } else {
      // End of queue, stop
      _currentIndex = _queue.length - 1;
      _isPlaying = false;
      notifyListeners();
    }
  }

  Future<void> skipToPrevious() async {
    if (_queue.isEmpty) return;

    await _audioService.stop();

    if (_currentIndex > 0) {
      await _playSongAtIndex(_currentIndex - 1);
    } else {
      // Restart current song
      await _playSongAtIndex(0);
    }
  }

  Future<void> seek(Duration position) async {
    await _audioService.seek(position);
  }

  Future<void> playFromQueue(int index) async {
    await _playSongAtIndex(index);
  }

  void clearQueue() {
    _queue.clear();
    _currentIndex = 0;
    _isPlaying = false;
    _audioService.stop();
    notifyListeners();
  }

  void cleanup() {
    // Cancel all stream subscriptions
    _playerStateSubscription?.cancel();
    _positionSubscription?.cancel();
    _bufferedPositionSubscription?.cancel();
    _completionSubscription?.cancel();
    _playerStateSubscription = null;
    _positionSubscription = null;
    _bufferedPositionSubscription = null;
    _completionSubscription = null;

    // Clear notification callbacks when leaving personal mode
    _audioService.onPlayFromNotification = null;
    _audioService.onPauseFromNotification = null;
    _audioService.onSkipToNextFromNotification = null;
    _audioService.onSkipToPreviousFromNotification = null;

    // Clear any buffered songs
    _audioService.clearBuffer();

    clearQueue();
  }

  @override
  void dispose() {
    cleanup();
    super.dispose();
  }
}
