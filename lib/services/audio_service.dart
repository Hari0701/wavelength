import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:http/http.dart' as http;
import '../models/song.dart';

class AudioPlayerService {
  static final AudioPlayerService _instance = AudioPlayerService._internal();
  factory AudioPlayerService() => _instance;
  AudioPlayerService._internal();

  final AudioPlayer _audioPlayer = AudioPlayer();
  AudioHandler? _audioHandler;
  bool _initialized = false;
  Timer? _keepAliveTimer;

  AudioPlayer get player => _audioPlayer;
  Song? _currentSong;
  Song? get currentSong => _currentSong;

  // Your Render backend URL
  static const String PROXY_SERVER =
      'https://wavelength-proxy-production.up.railway.app';

  // Fallback IP - Railway server (using HTTP because SSL cert is for domain)
  static const String PROXY_SERVER_IP = 'http://66.33.22.214:8080';

  Future<void> initialize() async {
    if (_initialized) {
      print('AudioPlayerService already initialized');
      return;
    }

    try {
      _audioHandler = await AudioService.init(
        builder: () => CustomAudioHandler(_audioPlayer),
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'com.wavelength.app.channel.audio',
          androidNotificationChannelName: 'Wavelength Music Playback',
          androidNotificationOngoing: false,
          androidStopForegroundOnPause: true,
        ),
      );
      _initialized = true;
      print('AudioPlayerService initialized');
    } catch (e) {
      print('Service initialization error: $e');
      _initialized = true;
    }
  }

  // Try both hostname and IP address
  Future<String> _getWorkingServerUrl() async {
    // First try the hostname
    try {
      print('Testing DNS resolution for hostname...');
      final response = await http
          .get(Uri.parse('$PROXY_SERVER/health'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        return PROXY_SERVER;
      }
    } catch (e) {
      print('Hostname failed: $e');
    }

    // If hostname fails, try IP
    try {
      print('Trying IP address fallback...');
      final response = await http
          .get(Uri.parse('$PROXY_SERVER_IP/health'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        print('IP address works');
        return PROXY_SERVER_IP;
      }
    } catch (e) {
      print('IP also failed: $e');
    }

    // Default to hostname
    return PROXY_SERVER;
  }

  // Get the direct stream URL from backend (with yt-dlp processing)
  Future<String> _getStreamUrl(String videoId) async {
    final serverUrl = await _getWorkingServerUrl();
    final url = '$serverUrl/api/stream/$videoId';

    // Make a HEAD or GET request with a very long timeout to let yt-dlp finish
    for (int attempt = 1; attempt <= 3; attempt++) {
      try {
        // Use a GET request to trigger yt-dlp processing on the server
        // Follow redirects to get the final YouTube CDN URL
        final request = http.Request('GET', Uri.parse(url));
        request.followRedirects = false; // We'll handle redirects manually

        final streamedResponse = await request.send().timeout(
          Duration(minutes: 2 * attempt),
        ); // 2, 4, 6 minutes

        if (streamedResponse.statusCode == 302 ||
            streamedResponse.statusCode == 301) {
          // Server is redirecting to the actual YouTube CDN URL
          final redirectUrl = streamedResponse.headers['location'];
          if (redirectUrl != null) {
            return redirectUrl;
          }
        }
        return url;
      } catch (e) {
        if (attempt == 3) {
          throw Exception(
            'Failed to fetch stream URL after 3 attempts. Server may be overloaded.',
          );
        }
        await Future.delayed(const Duration(seconds: 3));
      }
    }

    return url; // Fallback
  }

  // Wake up the server with retry logic
  Future<bool> wakeUpServer() async {
    final serverUrl = await _getWorkingServerUrl();

    // Try up to 3 times with increasing timeouts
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

        print('Server returned status: ${response.statusCode}');
      } catch (e) {
        if (attempt == 3) {
          return false;
        }
        // Wait 2 seconds before retry
        await Future.delayed(const Duration(seconds: 2));
      }
    }
    return false;
  }

  Future<void> playSong(Song song) async {
    try {
      _currentSong = song;
      print('Checking server status...');
      final serverReady = await wakeUpServer();

      if (!serverReady) {
        throw Exception(
          'Unable to connect to server. Please check your internet connection and try again.',
        );
      }

      await _audioPlayer.stop();

      // Create media item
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

      final streamUrl = await _getStreamUrl(song.videoId);
      if (streamUrl.length > 50) {
        print('Got stream URL: ${streamUrl.substring(0, 50)}...');
      } else {
        print('Got stream URL: $streamUrl');
      }
      // Now set the pre-fetched stream URL
      final audioSource = AudioSource.uri(
        Uri.parse(streamUrl),
        headers: {'Connection': 'keep-alive', 'Accept': '*/*'},
      );

      await _audioPlayer.setAudioSource(audioSource);

      print('Audio source set successfully');

      await _audioPlayer.play();
      print('Playback started! 🎉');

      // Start keep-alive timer
      startKeepAlive();
    } on TimeoutException catch (e) {
      throw Exception(
        'Loading timed out. The server might be busy. Please try again.',
      );
    } catch (e) {
      // Helpful error messages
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

  // Keep server awake while playing
  void startKeepAlive() {
    stopKeepAlive(); // Stop any existing timer

    // Ping every 10 minutes to keep server awake
    _keepAliveTimer = Timer.periodic(const Duration(minutes: 10), (_) async {
      final serverUrl = await _getWorkingServerUrl();
      http.get(Uri.parse('$serverUrl/health')).catchError((e) {
        print('Keep-alive ping failed: $e');
      });
    });
    print('Keep-alive started');
  }

  void stopKeepAlive() {
    _keepAliveTimer?.cancel();
    _keepAliveTimer = null;
  }

  Future<void> play() async => await _audioPlayer.play();

  Future<void> pause() async {
    await _audioPlayer.pause();
    stopKeepAlive(); // Stop pinging when paused
  }

  Future<void> seek(Duration position) async =>
      await _audioPlayer.seek(position);

  Duration get position => _audioPlayer.position;
  Duration? get duration => _audioPlayer.duration;
  Stream<Duration> get positionStream => _audioPlayer.positionStream;
  Stream<PlayerState> get playerStateStream => _audioPlayer.playerStateStream;
  Stream<void> get playbackCompletedStream => _audioPlayer.playerStateStream
      .where((state) => state.processingState == ProcessingState.completed);
  bool get isPlaying => _audioPlayer.playing;

  Future<void> stop() async {
    await _audioPlayer.stop();
    _currentSong = null;
    stopKeepAlive();
  }

  void dispose() {
    stopKeepAlive();
    _audioPlayer.dispose();
  }
}

// Custom audio handler for background playback
class CustomAudioHandler extends BaseAudioHandler {
  final AudioPlayer _player;

  CustomAudioHandler(this._player) {
    _player.playbackEventStream.listen((event) {
      playbackState.add(
        playbackState.value.copyWith(
          playing: _player.playing,
          processingState: _getProcessingState(),
          updatePosition: _player.position,
        ),
      );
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

  // Fixed: Return Future<void> instead of void
  @override
  Future<void> updateMediaItem(MediaItem item) async {
    mediaItem.add(item);
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> seek(Duration position) => _player.seek(position);
}
