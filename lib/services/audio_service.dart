import 'dart:async';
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
  }

  // Load and play a song
  Future<void> playSong(Song song) async {
    try {
      _currentSong = song;

      print('🎵 Loading song: ${song.title}');

      // First stop any existing playback
      try {
        await _audioPlayer.stop();
      } catch (e) {
        print('Note: Error stopping previous playback: $e');
      }

      // Get fresh stream URL
      print('🔍 Fetching stream manifest...');
      final manifest = await _ytExplode.videos.streamsClient.getManifest(
        song.videoId,
      );

      // Get the best audio stream - prefer MP4 for compatibility
      AudioStreamInfo audioStream;
      try {
        final mp4Streams = manifest.audioOnly
            .where((s) => s.container.name.toLowerCase() == 'mp4')
            .toList();

        if (mp4Streams.isNotEmpty) {
          audioStream = mp4Streams.withHighestBitrate();
          print('✅ Using MP4 audio stream');
        } else {
          audioStream = manifest.audioOnly.withHighestBitrate();
          print(
            '⚠️ Using ${audioStream.container.name} audio stream (MP4 not available)',
          );
        }
      } catch (e) {
        audioStream = manifest.audioOnly.withHighestBitrate();
        print('⚠️ Using fallback audio stream: ${audioStream.container.name}');
      }

      print('🔗 Stream details:');
      print('   Container: ${audioStream.container.name}');
      print('   Codec: ${audioStream.codec}');
      print('   Bitrate: ${audioStream.bitrate}');
      print(
        '   Size: ${(audioStream.size.totalBytes / 1024 / 1024).toStringAsFixed(2)} MB',
      );

      // Create media item for notifications
      final mediaItem = MediaItem(
        id: song.videoId,
        title: song.title,
        artist: song.channelName,
        artUri: Uri.parse(song.thumbnailUrl),
        duration: song.duration,
      );

      // Update notification
      _audioHandler?.updateMediaItem(mediaItem);

      print('🔄 Setting audio source...');

      // Use ProxyAudioSource which uses youtube_explode's stream handling
      // This bypasses YouTube's anti-bot detection
      final audioSource = ProxyAudioSource(
        videoId: song.videoId,
        ytExplode: _ytExplode,
        audioStream: audioStream,
        tag: mediaItem,
      );

      await _audioPlayer.setAudioSource(audioSource);

      print('✅ Audio source set successfully');
      print('▶️ Starting playback...');

      // Start playback
      await _audioPlayer.play();

      print('✅ Playback started successfully');
    } catch (e, stackTrace) {
      print('❌ Error playing song: $e');
      print('Stack trace: $stackTrace');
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
  Stream<void> get playbackCompletedStream => _audioPlayer.playerStateStream
      .where((state) => state.processingState == ProcessingState.completed);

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

/// Custom audio source that proxies YouTube streams through youtube_explode
/// This properly handles YouTube's authentication and anti-bot measures
class ProxyAudioSource extends StreamAudioSource {
  final String videoId;
  final YoutubeExplode ytExplode;
  final AudioStreamInfo audioStream;
  @override
  final MediaItem? tag;

  ProxyAudioSource({
    required this.videoId,
    required this.ytExplode,
    required this.audioStream,
    this.tag,
  });

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    try {
      // Use youtube_explode's stream client which handles auth properly
      final stream = ytExplode.videos.streamsClient.get(audioStream);

      // Calculate content length
      final totalBytes = audioStream.size.totalBytes;
      final startByte = start ?? 0;
      final endByte = end ?? totalBytes;
      final contentLength = endByte - startByte;

      // If seeking, skip to the requested position
      Stream<List<int>> responseStream = stream;
      if (startByte > 0) {
        int bytesSkipped = 0;
        responseStream = stream.transform(
          StreamTransformer<List<int>, List<int>>.fromHandlers(
            handleData: (data, sink) {
              if (bytesSkipped < startByte) {
                final toSkip = startByte - bytesSkipped;
                if (toSkip >= data.length) {
                  bytesSkipped += data.length;
                  return; // Skip entire chunk
                } else {
                  bytesSkipped = startByte;
                  sink.add(data.sublist(toSkip));
                }
              } else {
                sink.add(data);
              }
            },
          ),
        );
      }

      return StreamAudioResponse(
        sourceLength: totalBytes,
        contentLength: contentLength,
        offset: startByte,
        stream: responseStream,
        contentType: 'audio/${audioStream.container.name}',
      );
    } catch (e) {
      print('❌ ProxyAudioSource error: $e');
      rethrow;
    }
  }
}
