import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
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
  String _selectedEmoji = '🎵';
  bool _isLoading = false;

  final List<String> _emojis = [
    '🎵',
    '🎸',
    '🎹',
    '🎤',
    '🎧',
    '🎼',
    '🎺',
    '🎷',
    '🥁',
    '🎻',
    '🪕',
    '🎶',
    '💿',
    '📻',
    '🔊',
    '🎭',
    '❤️',
    '💙',
    '💚',
    '💛',
    '💜',
    '🧡',
    '💖',
    '✨',
  ];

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
      final user = User(
        id: const Uuid().v4(),
        name: _nameController.text.trim(),
        emoji: _selectedEmoji,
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
      final user = User(
        id: const Uuid().v4(),
        name: _nameController.text.trim(),
        emoji: _selectedEmoji,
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
      final user = User(
        id: const Uuid().v4(),
        name: _nameController.text.trim(),
        emoji: _selectedEmoji,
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
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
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
              const SizedBox(height: 40),

              // App logo/title
              Icon(
                Icons.graphic_eq_rounded,
                size: 80,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'Wavelength',
                style: Theme.of(context).textTheme.displayLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Listen together, stay in sync',
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 48),

              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Your Name',
                  prefixIcon: Icon(Icons.person),
                  floatingLabelStyle: TextStyle(color: Colors.white),
                ),
                textCapitalization: TextCapitalization.words,
              ),

              const SizedBox(height: 24),

              // Emoji selector
              Text(
                'Choose your avatar',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 60,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: _emojis.length,
                  itemBuilder: (context, index) {
                    final emoji = _emojis[index];
                    final isSelected = emoji == _selectedEmoji;

                    return GestureDetector(
                      onTap: () => setState(() => _selectedEmoji = emoji),
                      child: Container(
                        width: 60,
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? Theme.of(
                                  context,
                                ).colorScheme.primary.withValues(alpha: 0.2)
                              : Theme.of(context).cardTheme.color,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isSelected
                                ? Theme.of(context).colorScheme.primary
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            emoji,
                            style: const TextStyle(fontSize: 32),
                          ),
                        ),
                      ),
                    );
                  },
                ),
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

              // Join room section
              TextField(
                controller: _codeController,
                decoration: const InputDecoration(
                  labelText: 'Room Code',
                  prefixIcon: Icon(Icons.tag),
                ),
                keyboardType: TextInputType.number,
                maxLength: 6,
              ),

              const SizedBox(height: 16),

              ElevatedButton.icon(
                onPressed: _isLoading ? null : _joinRoom,
                icon: const Icon(Icons.login),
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
