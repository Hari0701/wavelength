import 'dart:async';
import 'dart:io';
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
      print('⚠️ AudioPlayerService already initialized');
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
      print('✅ AudioPlayerService initialized');
      print('📡 Using proxy: $PROXY_SERVER');
    } catch (e) {
      print('❌ Service initialization error: $e');
      // Continue without audio service - player will still work
      _initialized = true;
    }
  }

  // Try both hostname and IP address
  Future<String> _getWorkingServerUrl() async {
    // First try the hostname
    try {
      print('🔍 Testing DNS resolution for hostname...');
      final response = await http
          .get(Uri.parse('$PROXY_SERVER/health'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        print('✅ Hostname works');
        return PROXY_SERVER;
      }
    } catch (e) {
      print('⚠️ Hostname failed: $e');
    }

    // If hostname fails, try IP
    try {
      print('🔍 Trying IP address fallback...');
      final response = await http
          .get(Uri.parse('$PROXY_SERVER_IP/health'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        print('✅ IP address works');
        return PROXY_SERVER_IP;
      }
    } catch (e) {
      print('⚠️ IP also failed: $e');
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
        print('🎯 Attempt $attempt/3 to fetch stream URL...');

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
            print('✅ Got redirect URL from server');
            return redirectUrl;
          }
        }

        // If no redirect, return the original proxy URL
        print('✅ Using proxy stream URL');
        return url;
      } catch (e) {
        print('❌ Attempt $attempt failed: $e');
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
    print('🔔 Waking up server...');

    final serverUrl = await _getWorkingServerUrl();

    // Try up to 3 times with increasing timeouts
    for (int attempt = 1; attempt <= 3; attempt++) {
      try {
        print('📡 Attempt $attempt/3...');
        final response = await http
            .get(Uri.parse('$serverUrl/health'))
            .timeout(
              Duration(seconds: 60 * attempt), // 60s, 120s, 180s
              onTimeout: () => throw TimeoutException('Server wake-up timeout'),
            );

        if (response.statusCode == 200) {
          print('✅ Server is ready!');
          return true;
        }

        print('⚠️ Server returned status: ${response.statusCode}');
      } catch (e) {
        print('❌ Attempt $attempt failed: $e');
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
      print('🎵 Loading: ${song.title}');
      print('🎬 Video ID: ${song.videoId}');

      // Wake up server first
      print('⏳ Checking server status...');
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

      // Pre-fetch the direct stream URL from backend with extended timeout
      // This allows yt-dlp to finish processing before we pass URL to ExoPlayer
      print('🔗 Fetching stream URL from backend...');
      final streamUrl = await _getStreamUrl(song.videoId);
      if (streamUrl.length > 50) {
        print('✅ Got stream URL: ${streamUrl.substring(0, 50)}...');
      } else {
        print('✅ Got stream URL: $streamUrl');
      }
      print(
        '📝 Full URL type: ${streamUrl.contains('youtube') ? 'Direct YouTube CDN' : 'Proxy Server'}',
      );

      print('🔄 Setting audio source...');

      // Now set the pre-fetched stream URL
      final audioSource = AudioSource.uri(
        Uri.parse(streamUrl),
        headers: {'Connection': 'keep-alive', 'Accept': '*/*'},
      );

      await _audioPlayer.setAudioSource(audioSource);

      print('✅ Audio source set successfully');

      print('▶️ Starting playback...');
      await _audioPlayer.play();
      print('✅ Playback started! 🎉');

      // Start keep-alive timer
      startKeepAlive();
    } on TimeoutException catch (e) {
      print('⏱️ Timeout error: $e');
      throw Exception(
        'Loading timed out. The server might be busy. Please try again.',
      );
    } catch (e, stackTrace) {
      print('❌ Error playing song: $e');
      print('Stack trace: $stackTrace');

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

  // Add this to your audio_service.dart
  Future<void> testServerConnection() async {
    print('🧪 ===== TESTING SERVER CONNECTION =====');
    print('🔗 Server URL: $PROXY_SERVER');

    // Test basic connectivity first
    try {
      print('🌐 Testing basic internet connectivity...');
      final googleTest = await InternetAddress.lookup('google.com');
      print(
        '✅ Internet works - can resolve google.com: ${googleTest.first.address}',
      );
    } catch (e) {
      print('❌ NO INTERNET CONNECTION or DNS is completely broken');
      print('💡 Check your WiFi/mobile data and DNS settings');
      print('💡 Try: Settings → WiFi → Advanced → DNS → 8.8.8.8');
      return;
    }

    // Test DNS resolution for our server
    try {
      print('🔍 Testing DNS resolution for Railway server...');
      final addresses = await InternetAddress.lookup(
        'wavelength-proxy-production.up.railway.app',
      );
      print('✅ DNS resolved to: ${addresses.map((a) => a.address).join(", ")}');
    } catch (e) {
      print('❌ DNS resolution failed for Railway domain: $e');
      print('💡 Your device can reach internet but not Railway\'s domain');
      print('💡 This might be a regional DNS issue or ISP blocking');
    }

    try {
      print('📡 Attempting to reach /health endpoint...');
      final stopwatch = Stopwatch()..start();

      final response = await http
          .get(Uri.parse('$PROXY_SERVER/health'))
          .timeout(const Duration(seconds: 60));

      stopwatch.stop();

      print(
        '✅ SUCCESS! Server responded in ${stopwatch.elapsed.inSeconds} seconds',
      );
      print('📊 Status Code: ${response.statusCode}');
      print('📄 Response: ${response.body}');
    } catch (e, stackTrace) {
      print('❌ FAILED to connect to server');
      print('❌ Error: $e');
      print('❌ Stack: $stackTrace');

      // Try IP fallback
      try {
        print('🔄 Trying IP address fallback...');
        final response = await http
            .get(Uri.parse('$PROXY_SERVER_IP/health'))
            .timeout(const Duration(seconds: 30));
        print('✅ IP fallback worked! Status: ${response.statusCode}');
      } catch (e2) {
        print('❌ IP fallback also failed: $e2');
      }
    }

    print('🧪 ===== TEST COMPLETE =====');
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
    print('🔔 Keep-alive started');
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
