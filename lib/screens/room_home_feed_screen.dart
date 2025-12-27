import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/library_provider.dart';
import '../providers/room_provider.dart';
import '../models/song.dart';
import '../models/queue_item.dart';
import '../widgets/horizontal_song_section.dart';
import 'library_screen.dart';

class RoomHomeFeedScreen extends StatefulWidget {
  const RoomHomeFeedScreen({super.key});

  @override
  State<RoomHomeFeedScreen> createState() => _RoomHomeFeedScreenState();
}

class _RoomHomeFeedScreenState extends State<RoomHomeFeedScreen> {
  @override
  Widget build(BuildContext context) {
    return Consumer2<LibraryProvider, RoomProvider>(
      builder: (context, library, room, _) {
        // Convert downloaded songs to regular songs
        final downloadedSongs = library.downloads.map((ds) => ds.toSong()).toList();

        return RefreshIndicator(
          onRefresh: () async {
            await library.loadHistory();
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 16),

                // Frequently Played Section
                if (library.frequentlyPlayed.isNotEmpty)
                  HorizontalSongSection(
                    title: 'Frequently Played',
                    songs: library.frequentlyPlayed,
                    onViewAll: () {
                      // Navigate to library
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const LibraryScreen(),
                        ),
                      );
                    },
                    onSongTap: (song) => _playSong(context, song, room),
                  ),

                // Liked Songs Section
                if (library.likedSongs.isNotEmpty)
                  HorizontalSongSection(
                    title: 'Liked Songs',
                    songs: library.likedSongs,
                    onViewAll: () {
                      // Navigate to full list of liked songs
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const LibraryScreen(),
                        ),
                      );
                    },
                    onSongTap: (song) => _playSong(context, song, room),
                  ),

                // Downloaded Songs Section
                if (downloadedSongs.isNotEmpty)
                  HorizontalSongSection(
                    title: 'Downloaded Songs',
                    songs: downloadedSongs,
                    onViewAll: () {
                      // Navigate to full list of downloads
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const LibraryScreen(),
                        ),
                      );
                    },
                    onSongTap: (song) => _playSong(context, song, room),
                  ),

                const SizedBox(height: 16),

                // Empty state if no content
                if (library.likedSongs.isEmpty &&
                    downloadedSongs.isEmpty &&
                    library.frequentlyPlayed.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        children: [
                          Icon(
                            Icons.music_note,
                            size: 64,
                            color: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.color
                                ?.withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No songs yet',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Like songs, download them, or start listening to see them here',
                            style: Theme.of(context).textTheme.bodyMedium,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _playSong(BuildContext context, Song song, RoomProvider room) async {
    if (room.currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('User not found'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    try {
      // Create a QueueItem from the song
      final queueItem = QueueItem(
        song: song,
        addedBy: room.currentUser!,
      );

      // Add song to room queue
      await room.addToQueue(queueItem);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Added to queue: ${song.title}'),
            duration: const Duration(seconds: 1),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to add song: $e'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }
}
