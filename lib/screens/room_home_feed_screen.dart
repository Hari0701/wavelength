import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/library_provider.dart';
import '../providers/room_provider.dart';
import '../models/song.dart';
import '../models/queue_item.dart';
import '../widgets/horizontal_song_section.dart';
import '../services/astrology_service.dart';
import '../services/youtube_service.dart';
import 'library_screen.dart';
import 'birth_data_screen.dart';
import 'search_screen.dart';

class RoomHomeFeedScreen extends StatefulWidget {
  const RoomHomeFeedScreen({super.key});

  @override
  State<RoomHomeFeedScreen> createState() => _RoomHomeFeedScreenState();
}

class _RoomHomeFeedScreenState extends State<RoomHomeFeedScreen> {
  final AstrologyService _astrologyService = AstrologyService();
  final YouTubeService _youtubeService = YouTubeService();
  CosmicMood? _cosmicMood;
  List<Song> _cosmicMoodSongs = [];
  bool _isLoadingMood = false;

  @override
  void initState() {
    super.initState();
    _loadCosmicMood();
  }

  Future<void> _loadCosmicMood({bool forceRefresh = false}) async {
    setState(() => _isLoadingMood = true);

    try {
      final mood = await _astrologyService.getCosmicMood(
        forceRefresh: forceRefresh,
      );

      List<Song> moodSongs = [];
      if (mood.genres.isNotEmpty) {
        try {
          final genreQuery = mood.genres.first;
          moodSongs = await _youtubeService.searchSongs(genreQuery);
        } catch (e) {
          print('Error loading mood songs: $e');
        }
      }

      setState(() {
        _cosmicMood = mood;
        _cosmicMoodSongs = moodSongs.take(15).toList();
        _isLoadingMood = false;
      });
    } catch (e) {
      print('Error loading cosmic mood: $e');
      setState(() => _isLoadingMood = false);
    }
  }

  Future<void> _navigateToBirthDataScreen() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const BirthDataScreen(),
      ),
    );

    if (result == true) {
      _loadCosmicMood(forceRefresh: true);
    }
  }

  String _getMoodDescription(String mood) {
    final descriptions = {
      'energetic': 'High energy, ready to conquer the world together',
      'calm': 'Peaceful vibes, perfect for relaxation',
      'reflective': 'Introspective mood, ideal for deep conversations',
      'passionate': 'Intense emotions, feeling everything deeply',
      'uplifting': 'Positive energy flowing through you both',
      'melancholic': 'Contemplative state, embracing deeper feelings',
      'joyful': 'Pure happiness radiating from within',
      'intense': 'Powerful emotions and focused energy',
      'serene': 'Complete tranquility and inner peace',
      'adventurous': 'Ready to explore and try new things together',
    };
    return descriptions[mood.toLowerCase()] ?? 'Your unique cosmic energy today';
  }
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
                // Search Bar
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const SearchScreen(),
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context).cardColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Theme.of(context).dividerColor,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.search,
                            color: Theme.of(context).textTheme.bodyMedium?.color,
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'Search songs...',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                const Divider(height: 1),

                // Cosmic Mood Section
                if (_cosmicMood != null) _buildCosmicMoodSection(),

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

  Widget _buildCosmicMoodSection() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Theme.of(context).colorScheme.primary,
                      Theme.of(context).colorScheme.primary.withOpacity(0.6),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.nightlight_round,
                  size: 20,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Our Cosmic Mood',
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () => _loadCosmicMood(forceRefresh: true),
                          child: _isLoadingMood
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  Icons.refresh,
                                  size: 20,
                                  color: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.color,
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _cosmicMood!.mood.toUpperCase(),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _getMoodDescription(_cosmicMood!.mood),
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.color
                            ?.withOpacity(0.8),
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                    if (_cosmicMood!.moonSign != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Moon in ${_cosmicMood!.moonSign}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.color
                              ?.withOpacity(0.7),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.settings, size: 20),
                onPressed: _navigateToBirthDataScreen,
                tooltip: 'Update birth data',
              ),
            ],
          ),
          if (_cosmicMoodSongs.isNotEmpty) ...[
            const SizedBox(height: 16),
            HorizontalSongSection(
              title: '',
              songs: _cosmicMoodSongs,
              showViewAll: false,
              onSongTap: (song) {
                final room = context.read<RoomProvider>();
                _playSong(context, song, room);
              },
            ),
          ],
          const SizedBox(height: 16),
        ],
      ),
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
