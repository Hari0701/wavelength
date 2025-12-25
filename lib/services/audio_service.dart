import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../models/song.dart';
import 'audio_handler.dart';

class AudioPlayerService {
  static final AudioPlayerService _instance = AudioPlayerService._internal();
  factory AudioPlayerService() => _instance;
  AudioPlayerService._internal();

  final AudioPlayer _audioPlayer = AudioPlayer();
  final YoutubeExplode _ytExplode = YoutubeExplode();
  WavelengthAudioHandler? _audioHandler;

  AudioPlayer get player => _audioPlayer;

  // Current song being played
  Song? _currentSong;
  Song? get currentSong => _currentSong;

  // Initialize audio service
  Future<void> initialize() async {
    // Initialize audio handler for notification controls
    _audioHandler = await AudioService.init(
      builder: () => WavelengthAudioHandler(_audioPlayer),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.wavelength.app.channel.audio',
        androidNotificationChannelName: 'Wavelength Music Playback',
        androidNotificationOngoing: false,
        androidStopForegroundOnPause: true,
      ),
    );

    // Set up audio session for background playback
    await _audioPlayer.setAudioSource(
      AudioSource.uri(Uri.parse(''), tag: null),
    ).catchError((_) {
      // Ignore initial empty source error
      return null;
    });
  }

  // Load and play a song
  Future<void> playSong(Song song) async {
    try {
      _currentSong = song;

      // Get audio stream URL using youtube_explode_dart
      final manifest = await _ytExplode.videos.streamsClient.getManifest(song.videoId);

      // Get audio-only stream (best quality)
      final audioStream = manifest.audioOnly.withHighestBitrate();

      if (audioStream.url.toString().isEmpty) {
        throw Exception('No audio stream available');
      }

      // Create media item
      final mediaItem = MediaItem(
        id: song.videoId,
        title: song.title,
        artist: song.channelName,
        artUri: Uri.parse(song.thumbnailUrl),
        duration: song.duration,
      );

      // Update notification
      _audioHandler?.updateMediaItem(mediaItem);

      // Load the audio stream
      await _audioPlayer.setAudioSource(
        AudioSource.uri(
          Uri.parse(audioStream.url.toString()),
          tag: mediaItem,
        ),
      );

      await _audioPlayer.play();
    } catch (e) {
      print('Error playing song: $e');
      rethrow;
    }
  }

  // Play/Pause
  Future<void> play() async {
    await _audioPlayer.play();
  }

  Future<void> pause() async {
    await _audioPlayer.pause();
  }

  // Seek to position
  Future<void> seek(Duration position) async {
    await _audioPlayer.seek(position);
  }

  // Get current position
  Duration get position => _audioPlayer.position;

  // Get duration
  Duration? get duration => _audioPlayer.duration;

  // Listen to position updates
  Stream<Duration> get positionStream => _audioPlayer.positionStream;

  // Listen to player state
  Stream<PlayerState> get playerStateStream => _audioPlayer.playerStateStream;

  // Listen to playback completion
  Stream<void> get playbackCompletedStream =>
      _audioPlayer.playerStateStream.where((state) => state.processingState == ProcessingState.completed);

  // Check if playing
  bool get isPlaying => _audioPlayer.playing;

  // Stop playback
  Future<void> stop() async {
    await _audioPlayer.stop();
    _currentSong = null;
  }

  // Dispose
  void dispose() {
    _audioPlayer.dispose();
    _ytExplode.close();
  }
}
