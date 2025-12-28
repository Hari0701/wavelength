import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../providers/playback_provider.dart';
import '../providers/room_provider.dart';
import '../providers/library_provider.dart';
import '../screens/search_screen.dart';

class PlayerWidget extends StatefulWidget {
  const PlayerWidget({super.key});

  @override
  State<PlayerWidget> createState() => _PlayerWidgetState();
}

class _PlayerWidgetState extends State<PlayerWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<Offset> _slideAnimation;
  bool _isAnimating = false;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _slideAnimation = Tween<Offset>(begin: Offset.zero, end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Curves.easeInOut,
          ),
        );
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  void _handleSwipe(DragEndDetails details, PlaybackProvider playbackProvider) {
    // Only prevent swipe if it's a blocking load or already animating
    if (_isAnimating || playbackProvider.isBlockingLoad) return;

    final velocity = details.primaryVelocity ?? 0;

    if (velocity.abs() < 500) return;

    setState(() => _isAnimating = true);

    if (velocity > 0) {
      _slideAnimation =
          Tween<Offset>(begin: Offset.zero, end: const Offset(1.5, 0)).animate(
            CurvedAnimation(
              parent: _animationController,
              curve: Curves.easeInOut,
            ),
          );

      _animationController.forward().then((_) {
        playbackProvider.skipToPrevious();
        _animationController.reset();
        setState(() => _isAnimating = false);
      });
    } else {
      _slideAnimation =
          Tween<Offset>(begin: Offset.zero, end: const Offset(-1.5, 0)).animate(
            CurvedAnimation(
              parent: _animationController,
              curve: Curves.easeInOut,
            ),
          );

      _animationController.forward().then((_) {
        playbackProvider.skipToNext();
        _animationController.reset();
        setState(() => _isAnimating = false);
      });
    }
  }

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
    return Consumer3<PlaybackProvider, RoomProvider, LibraryProvider>(
      builder: (context, playbackProvider, roomProvider, library, _) {
        final currentSong = roomProvider.currentRoom?.currentSong?.song;
        final addedBy = roomProvider.currentRoom?.currentSong?.addedBy;
        final isBlockingLoad = playbackProvider.isBlockingLoad;
        final isBackgroundLoad = playbackProvider.isBackgroundLoad;
        final isSyncing = playbackProvider.isSyncing;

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

                    // Album Art with Loading Indicator
                    GestureDetector(
                      onHorizontalDragEnd: (details) =>
                          _handleSwipe(details, playbackProvider),
                      child: Container(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 24,
                        ),
                        child: Stack(
                          children: [
                            // Album art
                            SlideTransition(
                              position: _slideAnimation,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: CachedNetworkImage(
                                  imageUrl: currentSong.thumbnailUrl,
                                  fit: BoxFit.cover,
                                  placeholder: (context, url) => Container(
                                    color: Theme.of(context).cardTheme.color,
                                    child: const Center(
                                      child: CircularProgressIndicator(),
                                    ),
                                  ),
                                  errorWidget: (context, url, error) =>
                                      Container(
                                        color: Theme.of(
                                          context,
                                        ).cardTheme.color,
                                        child: const Icon(
                                          Icons.music_note,
                                          size: 80,
                                        ),
                                      ),
                                ),
                              ),
                            ),

                            // ONLY show full blocking overlay for FIRST song
                            if (isBlockingLoad)
                              Positioned.fill(
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        CircularProgressIndicator(
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                Theme.of(
                                                  context,
                                                ).colorScheme.primary,
                                              ),
                                        ),
                                        const SizedBox(height: 10),
                                        Text(
                                          'Loading song...',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(color: Colors.white),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),

                            // Subtle indicator for background loading or syncing
                            if ((isBackgroundLoad || isSyncing) && !isBlockingLoad)
                              Positioned(
                                top: 6,
                                right: 12,
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: SizedBox(
                                    width: 10,
                                    height: 10,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        Theme.of(context).colorScheme.primary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),

                    // Song Info
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        children: [
                          Text(
                            currentSong.title,
                            style: Theme.of(context).textTheme.displayMedium,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            currentSong.channelName,
                            style: Theme.of(context).textTheme.bodyMedium,
                            textAlign: TextAlign.center,
                          ),
                          if (addedBy != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Added by ${addedBy.emoji} ${addedBy.name}',
                              style: Theme.of(context).textTheme.bodyMedium,
                              textAlign: TextAlign.center,
                            ),
                          ],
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
                                widthFactor: playbackProvider.duration.inMilliseconds > 0
                                    ? (playbackProvider.bufferedPosition.inMilliseconds /
                                        playbackProvider.duration.inMilliseconds)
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
                                  value: playbackProvider.position.inMilliseconds
                                      .toDouble()
                                      .clamp(
                                        0.0,
                                        playbackProvider.duration.inMilliseconds
                                            .toDouble()
                                            .clamp(1.0, double.infinity),
                                      ),
                                  max: playbackProvider.duration.inMilliseconds
                                      .toDouble()
                                      .clamp(1.0, double.infinity),
                                  onChanged: isBlockingLoad
                                      ? null
                                      : (value) {
                                          playbackProvider.seek(
                                            Duration(milliseconds: value.toInt()),
                                          );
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
                                  _formatDuration(playbackProvider.position),
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                Text(
                                  _formatDuration(playbackProvider.duration),
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Playback Controls with Like and Download buttons
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // Like button (left)
                        FutureBuilder<bool>(
                          future: library.isSongLiked(currentSong.videoId),
                          builder: (context, snapshot) {
                            final isLiked = snapshot.data ?? false;
                            return IconButton(
                              icon: Icon(
                                isLiked ? Icons.favorite : Icons.favorite_border,
                                color: isLiked ? Colors.red : null,
                              ),
                              iconSize: 32,
                              onPressed: () async {
                                await library.toggleLike(currentSong);
                                setState(() {}); // Refresh the FutureBuilder
                              },
                            );
                          },
                        ),
                        const SizedBox(width: 8),

                        // Skip to Previous
                        IconButton(
                          icon: const Icon(Icons.skip_previous),
                          iconSize: 40,
                          onPressed: isBlockingLoad || isBackgroundLoad
                              ? null
                              : playbackProvider.skipToPrevious,
                        ),
                        const SizedBox(width: 8),

                        // Play/Pause - center button
                        Container(
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            shape: BoxShape.circle,
                          ),
                          child: IconButton(
                            icon: Icon(
                              playbackProvider.isPlaying
                                  ? Icons.pause
                                  : Icons.play_arrow,
                            ),
                            iconSize: 48,
                            onPressed: isBlockingLoad
                                ? null
                                : playbackProvider.togglePlayPause,
                          ),
                        ),
                        const SizedBox(width: 8),

                        // Skip to Next
                        IconButton(
                          icon: const Icon(Icons.skip_next),
                          iconSize: 40,
                          onPressed: isBlockingLoad || isBackgroundLoad
                              ? null
                              : playbackProvider.skipToNext,
                        ),
                        const SizedBox(width: 8),

                        // Download button (right) with cancel functionality
                        FutureBuilder<bool>(
                          future: library.isDownloaded(currentSong.videoId),
                          builder: (context, snapshot) {
                            final isDownloaded = snapshot.data ?? false;
                            final isDownloading = library.isDownloading(currentSong.videoId);

                            if (isDownloading) {
                              return StreamBuilder<double>(
                                stream: library.getDownloadProgress(currentSong.videoId),
                                builder: (context, progressSnapshot) {
                                  final progress = progressSnapshot.data ?? 0.0;
                                  return InkWell(
                                    onTap: () async {
                                      // Cancel download
                                      await library.cancelDownload(currentSong.videoId);
                                      setState(() {});
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(
                                            content: Text('Download cancelled'),
                                            duration: Duration(seconds: 1),
                                          ),
                                        );
                                      }
                                    },
                                    child: SizedBox(
                                      width: 40,
                                      height: 40,
                                      child: Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          SizedBox(
                                            width: 32,
                                            height: 32,
                                            child: CircularProgressIndicator(
                                              value: progress,
                                              strokeWidth: 2.5,
                                            ),
                                          ),
                                          const Icon(Icons.close, size: 16),
                                        ],
                                      ),
                                    ),
                                  );
                                },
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
                                      // Show delete dialog
                                      final shouldDelete = await showDialog<bool>(
                                        context: context,
                                        builder: (context) => AlertDialog(
                                          title: const Text('Delete Download'),
                                          content: Text(
                                            'Remove "${currentSong.title}" from downloads?',
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () => Navigator.pop(context, false),
                                              child: const Text('Cancel'),
                                            ),
                                            TextButton(
                                              onPressed: () => Navigator.pop(context, true),
                                              child: const Text('Delete'),
                                            ),
                                          ],
                                        ),
                                      );

                                      if (shouldDelete == true) {
                                        await library.deleteDownload(currentSong.videoId);
                                        setState(() {}); // Refresh the FutureBuilder
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text('Deleted ${currentSong.title}'),
                                              duration: const Duration(seconds: 2),
                                            ),
                                          );
                                        }
                                      }
                                    }
                                  : () async {
                                      await library.downloadSong(currentSong);
                                      setState(() {}); // Refresh the FutureBuilder
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text('Downloading ${currentSong.title}'),
                                            duration: const Duration(seconds: 2),
                                          ),
                                        );
                                      }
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
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const SearchScreen(),
                ),
              );
            },
            icon: const Icon(Icons.search),
            label: const Text('Search Music'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
            ),
          ),
        ],
      ),
    );
  }
}
