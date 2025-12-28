import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../services/personal_playback_service.dart';
import '../providers/library_provider.dart';
import '../models/user.dart';

class PersonalPlayerWidget extends StatefulWidget {
  final User user;

  const PersonalPlayerWidget({
    super.key,
    required this.user,
  });

  @override
  State<PersonalPlayerWidget> createState() => _PersonalPlayerWidgetState();
}

class _PersonalPlayerWidgetState extends State<PersonalPlayerWidget> {
  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);

    if (hours > 0) {
      return '$hours:${twoDigits(minutes)}:${twoDigits(seconds)}';
    }
    return '$minutes:${twoDigits(seconds)}';
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<PersonalPlaybackService, LibraryProvider>(
      builder: (context, playback, library, _) {
        final currentSong = playback.currentSong;

        if (currentSong == null) {
          return _buildEmptyState(context);
        }

        return Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    const SizedBox(height: 45),

                    // Album Art
                    Container(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 24,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: CachedNetworkImage(
                          imageUrl: currentSong.song.thumbnailUrl,
                          fit: BoxFit.cover,
                          placeholder: (context, url) => Container(
                            color: Theme.of(context).cardTheme.color,
                            child: const Center(
                              child: CircularProgressIndicator(),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Song Info
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        children: [
                          Text(
                            currentSong.song.title,
                            style: Theme.of(context).textTheme.displayMedium,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            currentSong.song.channelName,
                            style: Theme.of(context).textTheme.bodyMedium,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Seek Bar with Buffer Indicator
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        children: [
                          Stack(
                            alignment: Alignment.centerLeft,
                            children: [
                              // Background track
                              Container(
                                height: 3,
                                decoration: BoxDecoration(
                                  color: Colors.grey[800],
                                  borderRadius: BorderRadius.circular(1.5),
                                ),
                              ),

                              // Buffered progress indicator (white/gray line)
                              FractionallySizedBox(
                                widthFactor: playback.duration.inMilliseconds > 0
                                    ? (playback.bufferedPosition.inMilliseconds /
                                        playback.duration.inMilliseconds)
                                        .clamp(0.0, 1.0)
                                    : 0.0,
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  height: 3,
                                  decoration: BoxDecoration(
                                    color: Colors.grey[600],
                                    borderRadius: BorderRadius.circular(1.5),
                                  ),
                                ),
                              ),

                              // Actual slider for playback position
                              SliderTheme(
                                data: SliderThemeData(
                                  trackHeight: 3,
                                  activeTrackColor: Theme.of(context).colorScheme.primary,
                                  inactiveTrackColor: Colors.transparent,
                                  thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 6,
                                  ),
                                  overlayShape: const RoundSliderOverlayShape(
                                    overlayRadius: 16,
                                  ),
                                ),
                                child: Slider(
                                  value: playback.position.inMilliseconds
                                      .toDouble()
                                      .clamp(
                                        0.0,
                                        playback.duration.inMilliseconds
                                            .toDouble()
                                            .clamp(1.0, double.infinity),
                                      ),
                                  max: playback.duration.inMilliseconds
                                      .toDouble()
                                      .clamp(1.0, double.infinity),
                                  onChanged: (value) {
                                    playback.seek(Duration(milliseconds: value.toInt()));
                                  },
                                ),
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  _formatDuration(playback.position),
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                Text(
                                  _formatDuration(playback.duration),
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Playback Controls
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.skip_previous),
                          iconSize: 40,
                          onPressed: playback.skipToPrevious,  // Always enabled
                        ),
                        const SizedBox(width: 24),
                        Container(
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            shape: BoxShape.circle,
                          ),
                          child: playback.isLoading
                              ? const Padding(
                                  padding: EdgeInsets.all(12.0),
                                  child: SizedBox(
                                    width: 48,
                                    height: 48,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 3,
                                    ),
                                  ),
                                )
                              : IconButton(
                                  icon: Icon(
                                    playback.isPlaying
                                        ? Icons.pause
                                        : Icons.play_arrow,
                                  ),
                                  iconSize: 48,
                                  onPressed: playback.togglePlayPause,
                                ),
                        ),
                        const SizedBox(width: 24),
                        IconButton(
                          icon: const Icon(Icons.skip_next),
                          iconSize: 40,
                          onPressed: playback.skipToNext,  // Always enabled
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    // Heart and Download buttons
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // Like button
                        FutureBuilder<bool>(
                          future: library.isSongLiked(currentSong.song.videoId),
                          builder: (context, snapshot) {
                            final isLiked = snapshot.data ?? false;
                            return IconButton(
                              icon: Icon(
                                isLiked ? Icons.favorite : Icons.favorite_border,
                                color: isLiked ? Colors.red : null,
                              ),
                              iconSize: 32,
                              onPressed: () async {
                                await library.toggleLike(currentSong.song);
                                setState(() {});
                              },
                            );
                          },
                        ),
                        const SizedBox(width: 24),

                        // Download button
                        FutureBuilder<bool>(
                          future: library.isDownloaded(currentSong.song.videoId),
                          builder: (context, snapshot) {
                            final isDownloaded = snapshot.data ?? false;
                            final isDownloading = library.isDownloading(currentSong.song.videoId);

                            if (isDownloading) {
                              return SizedBox(
                                width: 32,
                                height: 32,
                                child: StreamBuilder<double>(
                                  stream: library.getDownloadProgress(currentSong.song.videoId),
                                  builder: (context, progressSnapshot) {
                                    final progress = progressSnapshot.data ?? 0.0;
                                    return Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        CircularProgressIndicator(
                                          value: progress,
                                          strokeWidth: 2,
                                        ),
                                        Text(
                                          '${(progress * 100).toInt()}%',
                                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                            fontSize: 8,
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              );
                            }

                            return IconButton(
                              icon: Icon(
                                isDownloaded ? Icons.download_done : Icons.download,
                                color: isDownloaded ? Colors.green : null,
                              ),
                              iconSize: 32,
                              onPressed: isDownloaded
                                  ? () async {
                                      await library.deleteDownload(currentSong.song.videoId);
                                      setState(() {});
                                    }
                                  : () async {
                                      await library.downloadSong(currentSong.song);
                                      setState(() {});
                                    },
                            );
                          },
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.music_off,
            size: 80,
            color: Theme.of(context).textTheme.bodyMedium?.color,
          ),
          const SizedBox(height: 16),
          Text(
            'No song playing',
            style: Theme.of(context).textTheme.displayMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'Search for music to get started',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}
