import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:http/http.dart' as http;
import '../models/song.dart';
import 'remote_config_service.dart';
import 'download_service.dart';
import 'notification_service.dart';

class AudioPlayerService {
  static final AudioPlayerService _instance = AudioPlayerService._internal();
  factory AudioPlayerService() => _instance;
  AudioPlayerService._internal();

  // ExoPlayer (Android) default buffer config:
  // - Min buffer: ~15-30 seconds
  // - Max buffer: ~50-60 seconds
  // - Adaptive based on network conditions
  // iOS AVPlayer uses similar adaptive buffering
  final AudioPlayer _audioPlayer = AudioPlayer();
  final AudioPlayer _nextAudioPlayer = AudioPlayer(); // Buffer for next song
  AudioHandler? _audioHandler;
  bool _initialized = false;
  Timer? _keepAliveTimer;

  // Callbacks for notification controls (will be set by SyncService)
  Future<void> Function()? onPlayFromNotification;
  Future<void> Function()? onPauseFromNotification;
  Future<void> Function()? onSkipToNextFromNotification;
  Future<void> Function()? onSkipToPreviousFromNotification;

  AudioPlayer get player => _audioPlayer;
  Song? _currentSong;
  Song? get currentSong => _currentSong;
  Song? _bufferedNextSong; // Track what's buffered

  // Two types of loading:
  // 1. UI-blocking loading (first song, show full screen loader)
  bool _isBlockingLoad = false;
  bool get isBlockingLoad => _isBlockingLoad;

  // 2. Background loading (subsequent songs, just disable skip buttons)
  bool _isBackgroundLoad = false;
  bool get isBackgroundLoad => _isBackgroundLoad;

  final StreamController<bool> _blockingLoadController =
      StreamController<bool>.broadcast();
  Stream<bool> get blockingLoadStream => _blockingLoadController.stream;

  final StreamController<bool> _backgroundLoadController =
      StreamController<bool>.broadcast();
  Stream<bool> get backgroundLoadStream => _backgroundLoadController.stream;

  final RemoteConfigService _remoteConfig = RemoteConfigService();
  final DownloadService _downloadService = DownloadService();

  Future<void> initialize() async {
    if (_initialized) {
      print('AudioPlayerService already initialized');
      return;
    }

    // Request notification permission before initializing AudioService
    print('Requesting notification permission...');
    final hasPermission = await NotificationService.requestPermission();
    if (!hasPermission) {
      print('⚠️ Notification permission denied - notifications will not show');
    }

    try {
      _audioHandler = await AudioService.init(
        builder: () => CustomAudioHandler(_audioPlayer, this),
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'com.wavelength.app.channel.audio',
          androidNotificationChannelName: 'Music Playback',
          androidNotificationChannelDescription: 'Controls for Wavelength music playback',
          androidNotificationOngoing: false,  // Allow notification to be dismissed when paused
          androidStopForegroundOnPause: true,  // Remove foreground status when paused (but notification stays)
          androidNotificationClickStartsActivity: true,
          androidNotificationIcon: 'drawable/ic_notification',  // Simple monochrome icon
        ),
      );

      // Monitor buffering for debugging
      _audioPlayer.bufferedPositionStream.listen((buffered) {
        final duration = _audioPlayer.duration ?? Duration.zero;
        if (duration.inSeconds > 0) {
          final bufferSeconds = buffered.inSeconds;
          final totalSeconds = duration.inSeconds;
          print('🔵 Buffer: ${bufferSeconds}s / ${totalSeconds}s (${(bufferSeconds / totalSeconds * 100).toStringAsFixed(1)}%)');
        }
      });

      _initialized = true;
      print('AudioPlayerService initialized');
    } catch (e) {
      print('Service initialization error: $e');
      _initialized = true;
    }
  }

  Future<String> _getWorkingServerUrl() async {
    final proxyUrl = _remoteConfig.proxyUrl;
    final proxyIp = _remoteConfig.proxyIp;

    try {
      final response = await http
          .get(Uri.parse('$proxyUrl/health'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        return proxyUrl;
      }
    } catch (e) {
      print('Hostname failed: $e');
    }

    try {
      final response = await http
          .get(Uri.parse('$proxyIp/health'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        return proxyIp;
      }
    } catch (e) {
      print('IP also failed: $e');
    }

    return proxyUrl;
  }

  Future<bool> wakeUpServer() async {
    final serverUrl = await _getWorkingServerUrl();

    for (int attempt = 1; attempt <= 3; attempt++) {
      try {
        final response = await http
            .get(Uri.parse('$serverUrl/health'))
            .timeout(
              Duration(seconds: 60 * attempt),
              onTimeout: () => throw TimeoutException('Server wake-up timeout'),
            );

        if (response.statusCode == 200) {
          return true;
        }
      } catch (e) {
        if (attempt == 3) return false;
        await Future.delayed(const Duration(seconds: 2));
      }
    }
    return false;
  }

  StreamSubscription<PlayerState>? _loadingStateSubscription;
  Timer? _loadingTimeoutTimer;

  Future<void> playSong(Song song, {bool showBlockingLoader = false}) async {
    try {
      // Check if this song is already buffered
      if (_bufferedNextSong?.videoId == song.videoId) {
        print('⚡ Playing from buffer: ${song.title}');

        // Stop current song
        await _audioPlayer.stop();

        // Play buffered song instantly
        final bufferedSource = _nextAudioPlayer.audioSource;
        if (bufferedSource != null) {
          await _audioPlayer.setAudioSource(bufferedSource);
          _currentSong = _bufferedNextSong;
          _bufferedNextSong = null;
          await _audioPlayer.play();
          print('✅ Instant playback from buffer');
          return;
        }
      }

      // Set appropriate loading state
      if (showBlockingLoader) {
        _isBlockingLoad = true;
        _blockingLoadController.add(true);
        print('🔄 Loading with UI blocker: ${song.title}');
      } else {
        _isBackgroundLoad = true;
        _backgroundLoadController.add(true);
        print('🔄 Loading silently: ${song.title}');
      }

      // Stop current song immediately
      await _audioPlayer.stop();

      // Clear any existing loading state listeners
      _loadingStateSubscription?.cancel();
      _loadingTimeoutTimer?.cancel();

      _currentSong = song;

      // Only check server for first song (blocking load)
      if (showBlockingLoader) {
        print('Checking server status...');
        final serverReady = await wakeUpServer();

        if (!serverReady) {
          throw Exception(
            'Unable to connect to server. Please check your internet connection and try again.',
          );
        }
      }

      if (_audioHandler != null) {
        final mediaItem = MediaItem(
          id: song.videoId,
          title: song.title,
          artist: song.channelName,
          artUri: Uri.parse(song.thumbnailUrl),
          duration: song.duration,
        );
        await (_audioHandler as CustomAudioHandler).updateMediaItem(mediaItem);
      }

      // Check if song is downloaded locally
      final downloadedPath = await _downloadService.getDownloadedFilePath(
        song.videoId,
      );

      final AudioSource audioSource;
      if (downloadedPath != null) {
        print('🎵 Playing from download: ${song.title}');
        audioSource = AudioSource.file(downloadedPath);
      } else {
        final serverUrl = await _getWorkingServerUrl();
        final streamUrl = '$serverUrl/api/stream/${song.videoId}';

        print('🎵 Streaming: $streamUrl');
        audioSource = AudioSource.uri(
          Uri.parse(streamUrl),
          headers: {'Connection': 'keep-alive', 'Accept': '*/*'},
        );
      }

      await _audioPlayer.setAudioSource(audioSource);
      print('✅ Audio source set');

      // Cancel previous loading listener if exists
      _loadingStateSubscription?.cancel();
      _loadingTimeoutTimer?.cancel();

      // Safety timeout - clear loading after 15 seconds no matter what
      _loadingTimeoutTimer = Timer(const Duration(seconds: 15), () {
        print('⚠️ Loading timeout - clearing loading state');
        _clearLoadingStates();
      });

      // Listen for when the song actually starts playing
      _loadingStateSubscription = _audioPlayer.playerStateStream.listen((
        state,
      ) {
        // Clear loading when song is actually playing and ready
        if (state.playing && state.processingState == ProcessingState.ready) {
          print('✅ Song is now playing and ready!');
          _clearLoadingStates();
        }
      });

      await _audioPlayer.play();
      print('▶️ Play command sent');

      startKeepAlive();
    } on TimeoutException {
      // Clear loading on error
      _clearLoadingStates();
      throw Exception(
        'Loading timed out. The server might be busy. Please try again.',
      );
    } catch (e) {
      print('❌ Error loading song: $e');
      _clearLoadingStates();

      if (e.toString().contains('Failed host lookup')) {
        throw Exception('Cannot reach server. Check your internet connection.');
      } else if (e.toString().contains('Connection refused')) {
        throw Exception('Server connection refused. Please try again.');
      } else if (e.toString().contains('403') || e.toString().contains('404')) {
        throw Exception('Video is restricted or unavailable.');
      } else if (e.toString().contains('Source error')) {
        throw Exception('Failed to load audio stream. Please try again.');
      }

      rethrow;
    }
  }

  void _clearLoadingStates() {
    if (_isBlockingLoad) {
      _isBlockingLoad = false;
      _blockingLoadController.add(false);
    }
    if (_isBackgroundLoad) {
      _isBackgroundLoad = false;
      _backgroundLoadController.add(false);
    }
    _loadingStateSubscription?.cancel();
    _loadingStateSubscription = null;
    _loadingTimeoutTimer?.cancel();
    _loadingTimeoutTimer = null;
  }

  void startKeepAlive() {
    stopKeepAlive();

    _keepAliveTimer = Timer.periodic(const Duration(minutes: 10), (_) async {
      final serverUrl = await _getWorkingServerUrl();
      http.get(Uri.parse('$serverUrl/health')).catchError((e) {
        print('Keep-alive ping failed: $e');
      });
    });
  }

  void stopKeepAlive() {
    _keepAliveTimer?.cancel();
    _keepAliveTimer = null;
  }

  Future<void> play() async => await _audioPlayer.play();

  Future<void> pause() async {
    await _audioPlayer.pause();
    stopKeepAlive();
  }

  Future<void> seek(Duration position) async =>
      await _audioPlayer.seek(position);

  Duration get position => _audioPlayer.position;
  Duration get bufferedPosition => _audioPlayer.bufferedPosition;
  Duration? get duration => _audioPlayer.duration;
  Stream<Duration> get positionStream => _audioPlayer.positionStream;
  Stream<Duration> get bufferedPositionStream => _audioPlayer.bufferedPositionStream;
  Stream<PlayerState> get playerStateStream => _audioPlayer.playerStateStream;
  Stream<void> get playbackCompletedStream => _audioPlayer.playerStateStream
      .where((state) => state.processingState == ProcessingState.completed);
  bool get isPlaying => _audioPlayer.playing;

  Future<void> stop() async {
    await _audioPlayer.stop();
    _currentSong = null;
    stopKeepAlive();
  }

  Future<void> bufferNextSong(Song song) async {
    if (_bufferedNextSong?.videoId == song.videoId) {
      print('✅ Song already buffered: ${song.title}');
      return;
    }

    try {
      print('🔄 Buffering next song: ${song.title}');
      final serverUrl = await _getWorkingServerUrl();
      final streamUrl = '$serverUrl/api/stream/${song.videoId}';

      final audioSource = AudioSource.uri(
        Uri.parse(streamUrl),
        headers: {'Connection': 'keep-alive', 'Accept': '*/*'},
      );

      await _nextAudioPlayer.setAudioSource(audioSource);
      _bufferedNextSong = song;
      print('✅ Buffered next song: ${song.title}');
    } catch (e) {
      print('❌ Error buffering next song: $e');
      _bufferedNextSong = null;
    }
  }

  Future<void> clearBuffer() async {
    await _nextAudioPlayer.stop();
    _bufferedNextSong = null;
    print('🧹 Cleared audio buffer');
  }

  Future<void> playBufferedSong() async {
    if (_bufferedNextSong == null) {
      print('⚠️ No buffered song available');
      return;
    }

    print('⚡ Playing buffered song instantly: ${_bufferedNextSong!.title}');

    // Use the buffered audio source from the next player
    final bufferedSource = _nextAudioPlayer.audioSource;
    if (bufferedSource != null) {
      await _audioPlayer.setAudioSource(bufferedSource);
      _currentSong = _bufferedNextSong;
      _bufferedNextSong = null;
      await _audioPlayer.play();
      print('✅ Playing buffered song');
    }
  }

  void dispose() {
    stopKeepAlive();
    _loadingStateSubscription?.cancel();
    _loadingTimeoutTimer?.cancel();
    _audioPlayer.dispose();
    _nextAudioPlayer.dispose();
    _blockingLoadController.close();
    _backgroundLoadController.close();
  }
}

class CustomAudioHandler extends BaseAudioHandler {
  final AudioPlayer _player;
  final AudioPlayerService _service;

  CustomAudioHandler(this._player, this._service) {
    // Initialize with default state
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: AudioProcessingState.idle,
        playing: false,
        updatePosition: Duration.zero,
        speed: 1.0,
      ),
    );

    // Listen to player state changes and update notification
    _player.playbackEventStream.listen((event) {
      final playing = _player.playing;
      playbackState.add(
        playbackState.value.copyWith(
          playing: playing,
          processingState: _getProcessingState(),
          updatePosition: _player.position,
          bufferedPosition: _player.bufferedPosition,
          speed: _player.speed,
          controls: [
            MediaControl.skipToPrevious,
            if (playing) MediaControl.pause else MediaControl.play,
            MediaControl.skipToNext,
          ],
          androidCompactActionIndices: const [0, 1, 2],
        ),
      );
    });

    // Also listen to position stream for progress updates
    _player.positionStream.listen((position) {
      playbackState.add(playbackState.value.copyWith(updatePosition: position));
    });
  }

  AudioProcessingState _getProcessingState() {
    switch (_player.processingState) {
      case ProcessingState.idle:
        return AudioProcessingState.idle;
      case ProcessingState.loading:
        return AudioProcessingState.loading;
      case ProcessingState.buffering:
        return AudioProcessingState.buffering;
      case ProcessingState.ready:
        return AudioProcessingState.ready;
      case ProcessingState.completed:
        return AudioProcessingState.completed;
    }
  }

  @override
  Future<void> updateMediaItem(MediaItem item) async {
    mediaItem.add(item);
  }

  @override
  Future<void> play() async {
    // Call the callback from SyncService to properly sync across devices
    if (_service.onPlayFromNotification != null) {
      await _service.onPlayFromNotification!();
    } else {
      await _player.play();
    }
  }

  @override
  Future<void> pause() async {
    // Call the callback from SyncService to properly sync across devices
    if (_service.onPauseFromNotification != null) {
      await _service.onPauseFromNotification!();
    } else {
      await _player.pause();
    }
  }

  @override
  Future<void> skipToNext() async {
    if (_service.onSkipToNextFromNotification != null) {
      await _service.onSkipToNextFromNotification!();
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (_service.onSkipToPreviousFromNotification != null) {
      await _service.onSkipToPreviousFromNotification!();
    }
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    // Clear the notification when stopped
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);
}
