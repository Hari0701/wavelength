import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Reusable empty state widget with consistent styling
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool fullScreen;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.fullScreen = true,
  });

  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Icon with subtle background
        Container(
          padding: const EdgeInsets.all(AppTheme.spacing24),
          decoration: BoxDecoration(
            color: AppTheme.surfaceColor,
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            size: 48,
            color: AppTheme.textSecondary,
          ),
        ),
        const SizedBox(height: AppTheme.spacing24),

        // Title
        Text(
          title,
          style: Theme.of(context).textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppTheme.spacing8),

        // Message
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacing32),
          child: Text(
            message,
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ),

        // Optional action button
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: AppTheme.spacing24),
          FilledButton(
            onPressed: onAction,
            child: Text(actionLabel!),
          ),
        ],
      ],
    );

    if (fullScreen) {
      return Center(child: content);
    }

    return Padding(
      padding: const EdgeInsets.all(AppTheme.spacing24),
      child: Center(child: content),
    );
  }
}

/// Empty state for search results
class SearchEmptyState extends StatelessWidget {
  final String query;

  const SearchEmptyState({
    super.key,
    required this.query,
  });

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.search_off,
      title: 'No results found',
      message: 'We couldn\'t find anything for "$query".\nTry a different search term.',
    );
  }
}

/// Empty state for playlists/library
class LibraryEmptyState extends StatelessWidget {
  final VoidCallback? onSearch;

  const LibraryEmptyState({
    super.key,
    this.onSearch,
  });

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.library_music_outlined,
      title: 'Your library is empty',
      message: 'Start listening to songs to build your music library.',
      actionLabel: onSearch != null ? 'Search for music' : null,
      onAction: onSearch,
    );
  }
}

/// Empty state for queue
class QueueEmptyState extends StatelessWidget {
  const QueueEmptyState({super.key});

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.queue_music,
      title: 'Queue is empty',
      message: 'Add songs to your queue to start listening.',
    );
  }
}

/// Empty state for room members
class RoomEmptyState extends StatelessWidget {
  final VoidCallback? onInvite;

  const RoomEmptyState({
    super.key,
    this.onInvite,
  });

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.people_outline,
      title: 'No one else here',
      message: 'Invite friends to listen together in this room.',
      actionLabel: onInvite != null ? 'Invite friends' : null,
      onAction: onInvite,
    );
  }
}
