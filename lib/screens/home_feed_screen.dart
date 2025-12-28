import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../providers/library_provider.dart';
import '../services/history_service.dart';
import '../services/personal_playback_service.dart';
import '../services/youtube_service.dart';
import '../services/recommendation_service.dart';
import '../services/astrology_service.dart';
import '../models/song.dart';
import '../models/user.dart';
import '../models/playlist.dart';
import 'search_screen.dart';
import 'playlist_detail_screen.dart';
import 'birth_data_screen.dart';

class HomeFeedScreen extends StatefulWidget {
  final User user;

  const HomeFeedScreen({super.key, required this.user});

  @override
  State<HomeFeedScreen> createState() => _HomeFeedScreenState();
}

class _HomeFeedScreenState extends State<HomeFeedScreen> {
  final HistoryService _historyService = HistoryService();
  final YouTubeService _youtubeService = YouTubeService();
  final RecommendationService _recommendationService = RecommendationService();
  final AstrologyService _astrologyService = AstrologyService();
  List<Song> _recommendations = [];
  List<Song> _smartRecommendations = [];
  List<Song> _cosmicMoodSongs = [];
  List<Song> _recentlyPlayed = [];
  List<Song> _likedSongs = [];
  List<Song> _downloadedSongs = [];
  List<Song> _locationBasedSongs = [];
  List<Playlist> _playlists = [];
  bool _isLoading = true;
  bool _isLoadingMood = false;
  CosmicMood? _cosmicMood;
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
      // Load cosmic mood first
      await _loadCosmicMood();

      // Load user's listening history recommendations
      final recommendations = await _historyService.getRecommendations(
        widget.user.id,
        limit: 10,
      );
      final recentlyPlayed = await _historyService.getRecentHistory(
        widget.user.id,
        limit: 10,
      );

      // Load liked songs from LibraryProvider
      final library = context.read<LibraryProvider>();
      final likedSongs = library.likedSongs.take(10).toList();

      // Load downloaded songs from LibraryProvider
      final downloadedSongs = library.downloads
          .take(10)
          .map((downloadedSong) => downloadedSong.toSong())
          .toList();

      // Load playlists from LibraryProvider
      final playlists = library.playlists.take(5).toList();

      // Load ML-based smart recommendations
      List<Song> smartRecommendations = [];
      try {
        smartRecommendations = await _recommendationService.getPersonalizedRecommendations(
          widget.user.id,
          limit: 15,
        );
      } catch (e) {
        print('Error loading smart recommendations: $e');
      }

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
        _smartRecommendations = smartRecommendations;
        _recentlyPlayed = recentlyPlayed;
        _likedSongs = likedSongs;
        _downloadedSongs = downloadedSongs;
        _playlists = playlists;
        _locationBasedSongs = locationBasedSongs.take(15).toList();
        _isLoading = false;
      });

      // Debug logging
      print('📊 Home Feed Loaded:');
      print('  - Cosmic Mood: ${_cosmicMood?.mood ?? 'N/A'}');
      print('  - Mood Songs: ${_cosmicMoodSongs.length}');
      print('  - Recommendations: ${recommendations.length}');
      print('  - Smart Recommendations (ML): ${smartRecommendations.length}');
      print('  - Recently Played: ${recentlyPlayed.length}');
      print('  - Liked Songs: ${likedSongs.length}');
      print('  - Downloaded: ${downloadedSongs.length}');
      print('  - Playlists: ${playlists.length}');
      print('  - Location-based: ${locationBasedSongs.length}');
    } catch (e) {
      print('❌ Error loading feed: $e');
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadCosmicMood({bool forceRefresh = false}) async {
    setState(() => _isLoadingMood = true);

    try {
      final mood = await _astrologyService.getCosmicMood(
        forceRefresh: forceRefresh,
      );

      // Load songs based on mood genres
      List<Song> moodSongs = [];
      if (mood.genres.isNotEmpty) {
        try {
          // Search for songs matching the mood genres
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
      // Birth data was updated, refresh mood
      _loadCosmicMood(forceRefresh: true);
    }
  }

  String _getMoodDescription(String mood) {
    final descriptions = {
      'energetic': 'High energy, ready to conquer the world',
      'calm': 'Peaceful vibes, perfect for relaxation',
      'reflective': 'Introspective mood, ideal for deep thoughts',
      'passionate': 'Intense emotions, feeling everything deeply',
      'uplifting': 'Positive energy flowing through you',
      'melancholic': 'Contemplative state, embracing deeper feelings',
      'joyful': 'Pure happiness radiating from within',
      'intense': 'Powerful emotions and focused energy',
      'serene': 'Complete tranquility and inner peace',
      'adventurous': 'Ready to explore and try new things',
    };
    return descriptions[mood.toLowerCase()] ?? 'Your unique cosmic energy today';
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

                // Cosmic Mood Section (FIRST SECTION)
                if (_cosmicMood != null) ...[
                  _buildCosmicMoodSection(),
                ],

                // Most Played / Recommendations (Frequent)
                if (_recommendations.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Frequently Played',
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

                // Smart Recommendations (ML-based)
                if (_smartRecommendations.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(
                          Icons.auto_awesome,
                          size: 20,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Made For You',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 200,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _smartRecommendations.length,
                      itemBuilder: (context, index) {
                        return _buildRecommendationCard(
                          _smartRecommendations[index],
                        );
                      },
                    ),
                  ),
                ],

                // Liked Songs
                if (_likedSongs.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Liked Songs',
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
                      itemCount: _likedSongs.length,
                      itemBuilder: (context, index) {
                        return _buildRecommendationCard(
                          _likedSongs[index],
                        );
                      },
                    ),
                  ),
                ],

                // Downloaded Songs
                if (_downloadedSongs.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Text(
                          'Downloaded',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.offline_pin,
                          size: 20,
                          color: Colors.green,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 200,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _downloadedSongs.length,
                      itemBuilder: (context, index) {
                        return _buildRecommendationCard(
                          _downloadedSongs[index],
                        );
                      },
                    ),
                  ),
                ],

                // Playlists
                if (_playlists.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Your Playlists',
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
                      itemCount: _playlists.length,
                      itemBuilder: (context, index) {
                        return _buildPlaylistCard(_playlists[index]);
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
                    _smartRecommendations.isEmpty &&
                    _recentlyPlayed.isEmpty &&
                    _likedSongs.isEmpty &&
                    _downloadedSongs.isEmpty &&
                    _playlists.isEmpty &&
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

  Widget _buildPlaylistCard(Playlist playlist) {
    return Container(
      width: 160,
      margin: const EdgeInsets.only(right: 12),
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PlaylistDetailScreen(playlist: playlist),
            ),
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Playlist cover (stacked thumbnails or default icon)
            Container(
              width: 160,
              height: 120,
              decoration: BoxDecoration(
                color: Theme.of(context).cardTheme.color,
                borderRadius: BorderRadius.circular(8),
              ),
              child: playlist.songs.isEmpty
                  ? Icon(
                      Icons.queue_music,
                      size: 48,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Icon(
                        Icons.playlist_play,
                        size: 48,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
            ),
            const SizedBox(height: 8),
            Text(
              playlist.name,
              style: Theme.of(context).textTheme.titleSmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              '${playlist.songs.length} songs',
              style: Theme.of(context).textTheme.bodySmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCosmicMoodSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Cosmic Mood Header with refresh button
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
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
                          'Your Cosmic Mood',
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
        ),

        // Mood-based songs
        if (_cosmicMoodSongs.isNotEmpty)
          SizedBox(
            height: 200,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _cosmicMoodSongs.length,
              itemBuilder: (context, index) {
                return _buildRecommendationCard(_cosmicMoodSongs[index]);
              },
            ),
          ),

        // Empty state with prompt to add birth data
        if (_cosmicMoodSongs.isEmpty && !_isLoadingMood)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Container(
              padding: const EdgeInsets.all(16),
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
                    Icons.music_note,
                    color: Theme.of(context).textTheme.bodyMedium?.color,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Add birth data for more accurate mood recommendations',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: _navigateToBirthDataScreen,
                    child: const Text('Setup'),
                  ),
                ],
              ),
            ),
          ),

        const SizedBox(height: 16),
      ],
    );
  }
}
