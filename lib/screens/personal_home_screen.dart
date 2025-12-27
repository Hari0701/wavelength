import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/user.dart';
import '../services/audio_service.dart';
import '../services/personal_playback_service.dart';
import '../widgets/personal_player_widget.dart';
import '../widgets/personal_queue_widget.dart';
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

  @override
  Widget build(BuildContext context) {
    final screens = [
      ChangeNotifierProvider.value(
        value: _playbackService,
        child: HomeFeedScreen(user: widget.user),
      ),
      ChangeNotifierProvider.value(
        value: _playbackService,
        child: PersonalPlayerWidget(user: widget.user),
      ),
      ChangeNotifierProvider.value(
        value: _playbackService,
        child: const PersonalQueueWidget(),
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
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) {
          if (index == 3) {
            // Search
            _navigateToSearch();
          } else if (index == 4) {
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
            icon: Icon(Icons.queue_music),
            label: 'Queue',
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
    );
  }
}
