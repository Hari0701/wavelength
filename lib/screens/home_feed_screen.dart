import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../providers/library_provider.dart';
import '../services/history_service.dart';
import '../services/personal_playback_service.dart';
import '../services/youtube_service.dart';
import '../models/song.dart';
import '../models/user.dart';
import 'search_screen.dart';

class HomeFeedScreen extends StatefulWidget {
  final User user;

  const HomeFeedScreen({super.key, required this.user});

  @override
  State<HomeFeedScreen> createState() => _HomeFeedScreenState();
}

class _HomeFeedScreenState extends State<HomeFeedScreen> {
  final HistoryService _historyService = HistoryService();
  final YouTubeService _youtubeService = YouTubeService();
  List<Song> _recommendations = [];
  List<Song> _recentlyPlayed = [];
  List<Song> _locationBasedSongs = [];
  bool _isLoading = true;
  final String _userLocation =
      'Tamil'; // Default location/language (can be updated based on actual location later)

  @override
  void initState() {
    super.initState();
    _loadFeed();
  }

  Future<void> _loadFeed() async {
    setState(() => _isLoading = true);

    try {
      // Load user's listening history recommendations
      final recommendations = await _historyService.getRecommendations(
        widget.user.id,
        limit: 10,
      );
      final recentlyPlayed = await _historyService.getRecentHistory(
        widget.user.id,
        limit: 10,
      );

      // Load location-based songs (trending in user's location)
      // This shows popular songs in the user's region/language
      // ALWAYS load these to ensure home is never empty
      List<Song> locationBasedSongs = [];
      try {
        locationBasedSongs = await _youtubeService.getTrendingMusic(
          language: _userLocation.toLowerCase(),
        );
      } catch (e) {
        print('Error loading location-based songs: $e');
      }

      setState(() {
        _recommendations = recommendations;
        _recentlyPlayed = recentlyPlayed;
        _locationBasedSongs = locationBasedSongs.take(15).toList();
        _isLoading = false;
      });

      // Debug logging
      print('📊 Home Feed Loaded:');
      print('  - Recommendations: ${recommendations.length}');
      print('  - Recently Played: ${recentlyPlayed.length}');
      print('  - Location-based: ${locationBasedSongs.length}');
    } catch (e) {
      print('❌ Error loading feed: $e');
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _loadFeed,
      child: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                // Header with Search Bar
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Search bar
                      InkWell(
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
                                color: Theme.of(
                                  context,
                                ).textTheme.bodyMedium?.color,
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
                    ],
                  ),
                ),

                const Divider(height: 1),

                // Most Played / Recommendations
                if (_recommendations.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Your Top Picks',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 200,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _recommendations.length,
                      itemBuilder: (context, index) {
                        return _buildRecommendationCard(
                          _recommendations[index],
                        );
                      },
                    ),
                  ),
                ],

                // Location-Based / Trending (for new users)
                if (_locationBasedSongs.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Popular in Your Area',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _locationBasedSongs.length,
                    itemBuilder: (context, index) {
                      return _buildSongListTile(_locationBasedSongs[index]);
                    },
                  ),
                ],

                // Recently Played
                if (_recentlyPlayed.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Recently Played',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _recentlyPlayed.length,
                    itemBuilder: (context, index) {
                      return _buildSongListTile(_recentlyPlayed[index]);
                    },
                  ),
                ],

                // Empty state (only show if all sections are empty)
                if (_recommendations.isEmpty &&
                    _recentlyPlayed.isEmpty &&
                    _locationBasedSongs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.music_note,
                          size: 80,
                          color: Theme.of(context).textTheme.bodyMedium?.color,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Start exploring music',
                          style: Theme.of(context).textTheme.displayMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Pull down to refresh or search for songs',
                          style: Theme.of(context).textTheme.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const SearchScreen(),
                              ),
                            );
                          },
                          icon: const Icon(Icons.search),
                          label: const Text('Search Music'),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildRecommendationCard(Song song) {
    return Container(
      width: 160,
      margin: const EdgeInsets.only(right: 12),
      child: InkWell(
        onTap: () async {
          // Add to personal queue and play
          try {
            final playback = context.read<PersonalPlaybackService>();
            await playback.addToQueue(song, addNext: true);
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Playing ${song.title}'),
                  duration: const Duration(seconds: 1),
                ),
              );
            }
          } catch (e) {
            print('Error adding to queue: $e');
          }
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: CachedNetworkImage(
                imageUrl: song.thumbnailUrl,
                width: 160,
                height: 120,
                fit: BoxFit.cover,
                placeholder: (context, url) =>
                    Container(color: Theme.of(context).cardTheme.color),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              song.title,
              style: Theme.of(context).textTheme.titleSmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              song.channelName,
              style: Theme.of(context).textTheme.bodySmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSongListTile(Song song) {
    return ListTile(
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: CachedNetworkImage(
          imageUrl: song.thumbnailUrl,
          width: 56,
          height: 56,
          fit: BoxFit.cover,
          placeholder: (context, url) =>
              Container(color: Theme.of(context).cardTheme.color),
        ),
      ),
      title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        song.channelName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Like button
          Consumer<LibraryProvider>(
            builder: (context, library, _) {
              return FutureBuilder<bool>(
                future: library.isSongLiked(song.videoId),
                builder: (context, snapshot) {
                  final isLiked = snapshot.data ?? false;
                  return IconButton(
                    icon: Icon(
                      isLiked ? Icons.favorite : Icons.favorite_border,
                      color: isLiked ? Colors.red : null,
                      size: 20,
                    ),
                    onPressed: () async {
                      await library.toggleLike(song);
                      setState(() {});
                    },
                  );
                },
              );
            },
          ),
        ],
      ),
      onTap: () async {
        // Add to personal queue and play
        try {
          final playback = context.read<PersonalPlaybackService>();
          await playback.addToQueue(song, addNext: true);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Playing ${song.title}'),
                duration: const Duration(seconds: 1),
              ),
            );
          }
        } catch (e) {
          print('Error adding to queue: $e');
        }
      },
    );
  }
}
