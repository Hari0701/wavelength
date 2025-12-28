import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/user.dart';
import '../services/audio_service.dart';
import '../services/personal_playback_service.dart';
import '../services/download_service.dart';
import '../providers/library_provider.dart';
import '../widgets/mini_player.dart';
import 'home_feed_screen.dart';
import 'search_screen.dart';
import 'library_screen.dart';
import 'welcome_screen.dart';

class PersonalHomeScreen extends StatefulWidget {
  final User user;

  const PersonalHomeScreen({
    super.key,
    required this.user,
  });

  @override
  State<PersonalHomeScreen> createState() => _PersonalHomeScreenState();
}

class _PersonalHomeScreenState extends State<PersonalHomeScreen> {
  int _selectedIndex = 0;
  late PersonalPlaybackService _playbackService;
  final DraggableScrollableController _sheetController =
      DraggableScrollableController();

  @override
  void initState() {
    super.initState();
    // Use singleton instance to avoid conflicts
    final audioService = AudioPlayerService();
    _playbackService = PersonalPlaybackService(audioService);
    _playbackService.initialize(widget.user);
  }

  @override
  void dispose() {
    _sheetController.dispose();
    // Don't dispose audio service (it's shared)
    // Clean up callbacks and clear queue
    _playbackService.cleanup();
    super.dispose();
  }

  void _onTabChanged(int index) {
    setState(() => _selectedIndex = index);
  }

  Future<void> _showExitDialog() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Exit'),
        content: const Text('Are you sure you want to exit?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Exit'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const WelcomeScreen()),
      );
    }
  }

  void _navigateToSearch() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider.value(
          value: _playbackService,
          child: const SearchScreen(isPersonalMode: true),
        ),
      ),
    );
  }

  void _navigateToLibrary() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const LibraryScreen(),
      ),
    );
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
    // Only Home and Player screens (no Queue tab anymore)
    final screens = [
      ChangeNotifierProvider.value(
        value: _playbackService,
        child: HomeFeedScreen(user: widget.user),
      ),
      ChangeNotifierProvider.value(
        value: _playbackService,
        child: _buildPlayerWithQueue(),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Text(widget.user.emoji, style: const TextStyle(fontSize: 24)),
            const SizedBox(width: 8),
            Text(widget.user.name),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.exit_to_app),
            onPressed: _showExitDialog,
          ),
        ],
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: screens,
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Mini Player - only show on Home tab
          if (_selectedIndex == 0 && _playbackService.currentSong != null)
            Consumer<PersonalPlaybackService>(
              builder: (context, playback, _) {
                return MiniPlayer(
                  currentSong: playback.currentSong!,
                  isPlaying: playback.isPlaying,
                  onTap: () {
                    // Navigate to Player tab
                    setState(() => _selectedIndex = 1);
                  },
                  onPlayPause: () async {
                    if (playback.isPlaying) {
                      await playback.pause();
                    } else {
                      await playback.play();
                    }
                  },
                );
              },
            ),
          BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) {
          if (index == 2) {
            // Search
            _navigateToSearch();
          } else if (index == 3) {
            // Library
            _navigateToLibrary();
          } else {
            _onTabChanged(index);
          }
        },
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.play_circle),
            label: 'Player',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.search),
            label: 'Search',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.library_music),
            label: 'Library',
          ),
        ],
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerWithQueue() {
    return Consumer2<PersonalPlaybackService, LibraryProvider>(
      builder: (context, playback, library, _) {
        final currentSong = playback.currentSong;

        if (currentSong == null) {
          return _buildEmptyState();
        }

        return Stack(
          children: [
            // Player Section (full screen)
            _buildPlayerSection(playback, library, currentSong),

            // Bottom Sheet Queue (YouTube Music style)
            DraggableScrollableSheet(
              controller: _sheetController,
              initialChildSize: 0.08,
              minChildSize: 0.08,
              maxChildSize: 0.9,
              snap: true,
              snapSizes: const [0.08, 0.5, 0.9],
              builder: (context, scrollController) {
                return Container(
                  decoration: BoxDecoration(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(20),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.3),
                        blurRadius: 15,
                        offset: const Offset(0, -3),
                      ),
                    ],
                  ),
                  child: _buildQueueList(playback, scrollController),
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildPlayerSection(
    PersonalPlaybackService playback,
    LibraryProvider library,
    dynamic currentSong,
  ) {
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

                // Seek Bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    children: [
                      SliderTheme(
                        data: SliderThemeData(
                          trackHeight: 3,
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

                // Playback Controls with Like and Download buttons
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Like button (left)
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
                    const SizedBox(width: 8),

                    // Skip to Previous
                    IconButton(
                      icon: const Icon(Icons.skip_previous),
                      iconSize: 40,
                      onPressed: playback.skipToPrevious,
                    ),
                    const SizedBox(width: 8),

                    // Play/Pause - center button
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
                    const SizedBox(width: 8),

                    // Skip to Next
                    IconButton(
                      icon: const Icon(Icons.skip_next),
                      iconSize: 40,
                      onPressed: playback.skipToNext,
                    ),
                    const SizedBox(width: 8),

                    // Download button (right) with cancel functionality
                    FutureBuilder<bool>(
                      future: library.isDownloaded(currentSong.song.videoId),
                      builder: (context, snapshot) {
                        final isDownloaded = snapshot.data ?? false;
                        final isDownloading =
                            library.isDownloading(currentSong.song.videoId);

                        if (isDownloading) {
                          return StreamBuilder<double>(
                            stream: library
                                .getDownloadProgress(currentSong.song.videoId),
                            builder: (context, progressSnapshot) {
                              final progress = progressSnapshot.data ?? 0.0;
                              return InkWell(
                                onTap: () async {
                                  // Cancel download
                                  await library
                                      .cancelDownload(currentSong.song.videoId);
                                  setState(() {});
                                  if (mounted) {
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
                                        'Remove "${currentSong.song.title}" from downloads?',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(context, false),
                                          child: const Text('Cancel'),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(context, true),
                                          child: const Text('Delete'),
                                        ),
                                      ],
                                    ),
                                  );

                                  if (shouldDelete == true) {
                                    await library
                                        .deleteDownload(currentSong.song.videoId);
                                    setState(() {});
                                    if (mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Deleted ${currentSong.song.title}',
                                          ),
                                          duration: const Duration(seconds: 2),
                                        ),
                                      );
                                    }
                                  }
                                }
                              : () async {
                                  await library.downloadSong(currentSong.song);
                                  setState(() {});
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Downloading ${currentSong.song.title}',
                                        ),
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
  }

  Widget _buildQueueList(
    PersonalPlaybackService playback,
    ScrollController scrollController,
  ) {
    final queue = playback.queue;
    final currentIndex = playback.currentIndex;

    return ListView.builder(
      controller: scrollController,
      itemCount: queue.length + 1, // +1 for header
      itemBuilder: (context, index) {
        // First item is the header
        if (index == 0) {
          return Column(
            children: [
              // Drag handle area
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  children: [
                    // Larger drag indicator bar
                    Container(
                      width: 60,
                      height: 6,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(height: 6),
                    // Hint text
                    Text(
                      'Swipe up for queue',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.color
                                ?.withOpacity(0.6),
                            fontSize: 11,
                          ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (queue.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32.0),
                  child: Center(child: Text('Queue is empty')),
                ),
            ],
          );
        }

        // Queue items (index - 1 because of header)
        final queueIndex = index - 1;
        if (queueIndex >= queue.length) return const SizedBox.shrink();

        final item = queue[queueIndex];
        final isCurrent = queueIndex == currentIndex;

        return Dismissible(
          key: ValueKey('${item.song.videoId}_$queueIndex'),
          direction: DismissDirection.endToStart,
          background: Container(
            color: Colors.red,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 16),
            child: const Icon(Icons.delete, color: Colors.white),
          ),
          confirmDismiss: (direction) async {
            if (isCurrent) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Cannot remove currently playing song'),
                  duration: Duration(seconds: 2),
                ),
              );
              return false;
            }
            return true;
          },
          onDismissed: (direction) {
            playback.removeFromQueue(queueIndex);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Removed from queue'),
                duration: Duration(seconds: 1),
              ),
            );
          },
          child: Container(
            decoration: BoxDecoration(
              color: isCurrent
                  ? Theme.of(context)
                      .colorScheme
                      .primary
                      .withValues(alpha: 0.1)
                  : null,
              border: isCurrent
                  ? Border(
                      left: BorderSide(
                        color: Theme.of(context).colorScheme.primary,
                        width: 4,
                      ),
                    )
                  : null,
            ),
            child: ListTile(
              leading: Icon(
                isCurrent ? Icons.play_arrow : Icons.music_note,
                color: isCurrent
                    ? Theme.of(context).colorScheme.primary
                    : null,
              ),
              title: Text(
                item.song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                item.song.channelName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert),
                onSelected: (value) async {
                  if (value == 'download') {
                    try {
                      final downloadService = DownloadService();
                      await downloadService.downloadSong(item.song);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Downloading: ${item.song.title}'),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Download failed: $e'),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    }
                  } else if (value == 'add_to_playlist') {
                    _showPlaylistSelector(context, item.song);
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'download',
                    child: Row(
                      children: [
                        Icon(Icons.download),
                        SizedBox(width: 12),
                        Text('Download'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'add_to_playlist',
                    child: Row(
                      children: [
                        Icon(Icons.playlist_add),
                        SizedBox(width: 12),
                        Text('Add to Playlist'),
                      ],
                    ),
                  ),
                ],
              ),
              onTap: () {
                if (!isCurrent) {
                  playback.playFromQueue(queueIndex);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Playing: ${item.song.title}'),
                        duration: const Duration(seconds: 1),
                      ),
                    );
                  }
                }
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyState() {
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

  void _showPlaylistSelector(BuildContext context, song) async {
    final libraryProvider = Provider.of<LibraryProvider>(context, listen: false);
    final playlists = libraryProvider.playlists;

    if (playlists.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No playlists available. Create one first!'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Add to Playlist',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            ...playlists.map((playlist) => ListTile(
              leading: const Icon(Icons.playlist_play),
              title: Text(playlist.name),
              subtitle: Text('${playlist.songs.length} songs'),
              onTap: () async {
                Navigator.pop(context);
                try {
                  await libraryProvider.addSongToPlaylist(playlist.id, song);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Added to ${playlist.name}'),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Failed to add to playlist: $e'),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                }
              },
            )),
          ],
        ),
      ),
    );
  }
}
