import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/song.dart';
import '../models/queue_item.dart';
import '../services/youtube_service.dart';
import '../services/personal_playback_service.dart';
import '../services/astrology_service.dart';
import '../providers/room_provider.dart';
import '../providers/library_provider.dart';

class SearchScreen extends StatefulWidget {
  final bool isPersonalMode;

  const SearchScreen({
    super.key,
    this.isPersonalMode = false,
  });

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _searchController = TextEditingController();
  final _youtubeService = YouTubeService();
  final _astrologyService = AstrologyService();

  List<Song> _searchResults = [];
  bool _isSearching = false;
  String? _selectedLanguage;
  CosmicMood? _cosmicMood;
  final Set<String> _addingToQueue = {}; // Track songs being added

  final List<String> _languages = [
    'Tamil',
    'Hindi',
    'English',
    'Japanese',
    'Telugu',
    'Malayalam',
  ];

  @override
  void initState() {
    super.initState();
    _loadCosmicMoodAndTrending();
  }

  Future<void> _loadCosmicMoodAndTrending() async {
    // Load cosmic mood first
    try {
      final mood = await _astrologyService.getCosmicMood();
      setState(() => _cosmicMood = mood);

      // Load songs based on mood
      if (mood.genres.isNotEmpty) {
        await _loadMoodBasedMusic(mood.genres.first);
        return;
      }
    } catch (e) {
      print('Failed to load cosmic mood: $e');
    }

    // Fallback to trending if mood fails
    _loadTrending();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadTrending() async {
    setState(() => _isSearching = true);
    try {
      final results = await _youtubeService.getTrendingMusic(
        language: _selectedLanguage?.toLowerCase() ?? 'tamil',
      );
      setState(() => _searchResults = results);
    } catch (e) {
      _showError('Failed to load trending music');
    } finally {
      setState(() => _isSearching = false);
    }
  }

  Future<void> _loadMoodBasedMusic(String genre) async {
    setState(() => _isSearching = true);
    try {
      final results = await _youtubeService.searchSongs(
        genre,
        language: _selectedLanguage?.toLowerCase(),
      );
      setState(() => _searchResults = results);
    } catch (e) {
      _showError('Failed to load mood-based music');
      // Fallback to trending
      _loadTrending();
    } finally {
      setState(() => _isSearching = false);
    }
  }

  Future<void> _search(String query) async {
    if (query.trim().isEmpty) {
      _loadTrending();
      return;
    }

    setState(() => _isSearching = true);
    try {
      final results = await _youtubeService.searchSongs(
        query,
        language: _selectedLanguage?.toLowerCase(),
      );
      setState(() => _searchResults = results);
    } catch (e) {
      _showError('Failed to search');
    } finally {
      setState(() => _isSearching = false);
    }
  }

  Future<void> _addToQueue(Song song, {bool addNext = false}) async {
    // Prevent duplicate adds
    if (_addingToQueue.contains(song.videoId)) {
      return;
    }

    setState(() {
      _addingToQueue.add(song.videoId);
    });

    try {
      if (widget.isPersonalMode) {
        // Personal mode
        final playback = context.read<PersonalPlaybackService>();
        await playback.addToQueue(song, addNext: addNext);
      } else {
        // Room mode
        final roomProvider = context.read<RoomProvider>();
        final currentUser = roomProvider.currentUser;

        if (currentUser == null) {
          _showError('User not found. Please rejoin the room.');
          return;
        }

        final queueItem = QueueItem(
          song: song,
          addedBy: currentUser,
        );

        await roomProvider.addToQueue(queueItem, addNext: addNext);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(addNext ? 'Added to play next' : 'Added to queue'),
            duration: const Duration(seconds: 1),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      _showError('Failed to add to queue: ${e.toString()}');
    } finally {
      if (mounted) {
        setState(() {
          _addingToQueue.remove(song.videoId);
        });
      }
    }
  }

  void _showAddOptions(Song song) {
    final library = context.read<LibraryProvider>();

    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.play_arrow),
              title: const Text('Play Next'),
              onTap: () {
                Navigator.pop(context);
                _addToQueue(song, addNext: true);
              },
            ),
            ListTile(
              leading: const Icon(Icons.queue),
              title: const Text('Add to Queue'),
              onTap: () {
                Navigator.pop(context);
                _addToQueue(song);
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.playlist_add),
              title: const Text('Add to Playlist'),
              onTap: () {
                Navigator.pop(context);
                _showPlaylistPicker(song, library);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showPlaylistPicker(Song song, LibraryProvider library) {
    final playlists = library.playlists;

    if (playlists.isEmpty) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('No Playlists'),
          content: const Text('Create a playlist first from the Library screen.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add to Playlist'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: playlists.length,
            itemBuilder: (context, index) {
              final playlist = playlists[index];
              return ListTile(
                title: Text(playlist.name),
                subtitle: Text('${playlist.songCount} songs'),
                onTap: () async {
                  await library.addSongToPlaylist(playlist.id, song);
                  if (mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Added to ${playlist.name}'),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    return '$minutes:${twoDigits(seconds)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Search Music'),
      ),
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search for songs...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          _loadTrending();
                        },
                      )
                    : null,
              ),
              onSubmitted: _search,
              onChanged: (value) => setState(() {}),
            ),
          ),

          // Language Filter
          SizedBox(
            height: 50,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _languages.length,
              itemBuilder: (context, index) {
                final language = _languages[index];
                final isSelected = _selectedLanguage == language;

                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(language),
                    selected: isSelected,
                    onSelected: (selected) {
                      setState(() {
                        _selectedLanguage = selected ? language : null;
                      });
                      if (_searchController.text.isEmpty) {
                        _loadTrending();
                      } else {
                        _search(_searchController.text);
                      }
                    },
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 8),

          // Results
          Expanded(
            child: _isSearching
                ? const Center(child: CircularProgressIndicator())
                : _searchResults.isEmpty
                    ? Center(
                        child: Text(
                          'No results found',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      )
                    : ListView.builder(
                        itemCount: _searchResults.length,
                        itemBuilder: (context, index) {
                          final song = _searchResults[index];
                          return _buildSongTile(song);
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildSongTile(Song song) {
    final isAdding = _addingToQueue.contains(song.videoId);

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      enabled: !isAdding,
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: CachedNetworkImage(
          imageUrl: song.thumbnailUrl,
          width: 60,
          height: 60,
          fit: BoxFit.cover,
          placeholder: (context, url) => Container(
            color: Theme.of(context).cardTheme.color,
            child: const Icon(Icons.music_note),
          ),
          errorWidget: (context, url, error) => Container(
            color: Theme.of(context).cardTheme.color,
            child: const Icon(Icons.music_note),
          ),
        ),
      ),
      title: Text(
        song.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${song.channelName} • ${_formatDuration(song.duration)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: isAdding
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : IconButton(
              icon: const Icon(Icons.more_vert),
              onPressed: () => _showAddOptions(song),
            ),
      onTap: isAdding ? null : () => _addToQueue(song, addNext: true),
    );
  }
}
