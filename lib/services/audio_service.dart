import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import '../models/song.dart';
import 'audio_handler.dart';

class AudioPlayerService {
  static final AudioPlayerService _instance = AudioPlayerService._internal();
  factory AudioPlayerService() => _instance;
  AudioPlayerService._internal();

  final AudioPlayer _audioPlayer = AudioPlayer();
  WavelengthAudioHandler? _audioHandler;

  AudioPlayer get player => _audioPlayer;
  Song? _currentSong;
  Song? get currentSong => _currentSong;

  // Your Render backend URL
  // ignore: constant_identifier_names
  static const String PROXY_SERVER =
      'https://wavelength-audio-proxy.onrender.com';

  Future<void> initialize() async {
    _audioHandler = await AudioService.init(
      builder: () => WavelengthAudioHandler(_audioPlayer),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.wavelength.app.channel.audio',
        androidNotificationChannelName: 'Wavelength Music Playback',
        androidNotificationOngoing: false,
        androidStopForegroundOnPause: true,
      ),
    );

    print('🎵 AudioPlayerService initialized');
    print('📡 Using proxy: $PROXY_SERVER');
  }

  Future<void> playSong(Song song) async {
    try {
      _currentSong = song;
      print('🎵 Loading: ${song.title}');
      print('🎬 Video ID: ${song.videoId}');

      await _audioPlayer.stop();

      // Build proxy URL
      final audioUrl = '$PROXY_SERVER/api/stream/${song.videoId}';
      print('🔗 Streaming from: $audioUrl');

      // Create media item
      final mediaItem = MediaItem(
        id: song.videoId,
        title: song.title,
        artist: song.channelName,
        artUri: Uri.parse(song.thumbnailUrl),
        duration: song.duration,
      );

      _audioHandler?.updateMediaItem(mediaItem);

      print('🔄 Setting audio source...');

      // Stream directly from your Render backend
      final audioSource = AudioSource.uri(Uri.parse(audioUrl), tag: mediaItem);

      await _audioPlayer.setAudioSource(audioSource);
      print('✅ Audio source set successfully');

      print('▶️ Starting playback...');
      await _audioPlayer.play();
      print('✅ Playback started! 🎉');
    } catch (e, stackTrace) {
      print('❌ Error playing song: $e');
      print('Stack trace: $stackTrace');

      // Helpful error messages
      if (e.toString().contains('Failed host lookup')) {
        print('💡 Backend URL might be wrong. Check: $PROXY_SERVER');
      } else if (e.toString().contains('Connection refused')) {
        print('💡 Backend might be sleeping. Wait 30 seconds and try again.');
      } else if (e.toString().contains('403') || e.toString().contains('404')) {
        print('💡 Video might be restricted or unavailable.');
      }

      rethrow;
    }
  }

  Future<void> play() async => await _audioPlayer.play();
  Future<void> pause() async => await _audioPlayer.pause();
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
  }

  void dispose() {
    _audioPlayer.dispose();
  }
}
