import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user.dart';
import '../providers/room_provider.dart';
import '../providers/library_provider.dart';
import 'home_screen.dart';
import 'personal_home_screen.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _nameController = TextEditingController();
  final _codeController = TextEditingController();
  bool _isLoading = false;
  static const String _nameKey = 'user_name';
  static const String _userIdKey = 'user_id'; // Persistent user ID for personal mode
  static const String _defaultEmoji = '🎵'; // Fixed emoji for all users

  @override
  void initState() {
    super.initState();
    _loadSavedName();
  }

  Future<void> _loadSavedName() async {
    final prefs = await SharedPreferences.getInstance();
    final savedName = prefs.getString(_nameKey);
    if (savedName != null && savedName.isNotEmpty) {
      setState(() {
        _nameController.text = savedName;
      });
    }
  }

  Future<void> _saveName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_nameKey, name);
  }

  // Get or create a persistent user ID for personal mode
  // This ensures the same user gets the same ID across app restarts
  Future<String> _getOrCreateUserId() async {
    final prefs = await SharedPreferences.getInstance();

    // Try to get existing user ID
    String? userId = prefs.getString(_userIdKey);

    // If no existing ID, create a new one and save it
    if (userId == null || userId.isEmpty) {
      userId = const Uuid().v4();
      await prefs.setString(_userIdKey, userId);
      print('📝 Created new persistent user ID: $userId');
    } else {
      print('✅ Using existing user ID: $userId');
    }

    return userId;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _listenPersonally() async {
    if (_nameController.text.trim().isEmpty) {
      _showError('Please enter your name');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final name = _nameController.text.trim();

      // Save name for next time
      await _saveName(name);

      // Get or create persistent user ID (stays same across app restarts)
      final userId = await _getOrCreateUserId();

      final user = User(
        id: userId, // ✅ Use persistent ID instead of new UUID
        name: name,
        emoji: _defaultEmoji,
      );

      // Initialize library provider
      final library = context.read<LibraryProvider>();
      library.initialize(user.id);

      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => PersonalHomeScreen(user: user),
          ),
        );
      }
    } catch (e) {
      _showError('Failed to start: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _createRoom() async {
    if (_nameController.text.trim().isEmpty) {
      _showError('Please enter your name');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final name = _nameController.text.trim();

      // Save name for next time
      await _saveName(name);

      final user = User(
        id: const Uuid().v4(),
        name: name,
        emoji: _defaultEmoji,
      );

      final roomProvider = context.read<RoomProvider>();
      await roomProvider.createRoom(user);

      // Initialize library provider
      final library = context.read<LibraryProvider>();
      library.initialize(user.id);

      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const HomeScreen()),
        );
      }
    } catch (e) {
      _showError('Failed to create room: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _joinRoom() async {
    if (_nameController.text.trim().isEmpty) {
      _showError('Please enter your name');
      return;
    }

    if (_codeController.text.trim().isEmpty) {
      _showError('Please enter room code');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final name = _nameController.text.trim();

      // Save name for next time
      await _saveName(name);

      final user = User(
        id: const Uuid().v4(),
        name: name,
        emoji: _defaultEmoji,
      );

      final roomProvider = context.read<RoomProvider>();
      await roomProvider.joinRoom(_codeController.text.trim(), user);

      // Initialize library provider
      final library = context.read<LibraryProvider>();
      library.initialize(user.id);

      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const HomeScreen()),
        );
      }
    } catch (e) {
      _showError('Failed to join room: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 60),

              // App Icon/Logo
              Icon(
                Icons.music_note,
                size: 80,
                color: Theme.of(context).colorScheme.primary,
              ),

              const SizedBox(height: 24),

              // App Name
              Text(
                'Wavelength',
                style: Theme.of(context).textTheme.displayLarge,
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 8),

              Text(
                'Your personal music experience',
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 48),

              // Name Input
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  hintText: 'Enter your name',
                  prefixIcon: Icon(Icons.person),
                ),
                enabled: !_isLoading,
                textCapitalization: TextCapitalization.words,
                onSubmitted: (_) => _listenPersonally(),
              ),

              const SizedBox(height: 40),

              // Personal Listen button (prominent)
              ElevatedButton.icon(
                onPressed: _isLoading ? null : _listenPersonally,
                icon: const Icon(Icons.headphones),
                label: Text(_isLoading ? 'Loading...' : 'Listen Personally'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  backgroundColor: Theme.of(context).colorScheme.primary,
                ),
              ),

              const SizedBox(height: 24),

              // Divider with "or"
              Row(
                children: [
                  const Expanded(child: Divider()),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'LISTEN TOGETHER',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const Expanded(child: Divider()),
                ],
              ),

              const SizedBox(height: 24),

              // Create room button
              ElevatedButton.icon(
                onPressed: _isLoading ? null : _createRoom,
                icon: const Icon(Icons.add),
                label: Text(_isLoading ? 'Creating...' : 'Create Room'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).cardTheme.color,
                ),
              ),

              const SizedBox(height: 16),

              // Divider with "or"
              Row(
                children: [
                  const Expanded(child: Divider()),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'OR',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const Expanded(child: Divider()),
                ],
              ),

              const SizedBox(height: 24),

              // Room code input
              TextField(
                controller: _codeController,
                decoration: const InputDecoration(
                  hintText: 'Enter room code',
                  prefixIcon: Icon(Icons.tag),
                ),
                enabled: !_isLoading,
                textCapitalization: TextCapitalization.characters,
              ),

              const SizedBox(height: 16),

              // Join room button
              ElevatedButton.icon(
                onPressed: _isLoading ? null : _joinRoom,
                icon: const Icon(Icons.group_add),
                label: Text(_isLoading ? 'Joining...' : 'Join Room'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).cardTheme.color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
