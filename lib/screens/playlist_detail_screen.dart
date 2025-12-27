import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../providers/library_provider.dart';
import '../providers/room_provider.dart';
import '../models/playlist.dart';
import '../models/queue_item.dart';

class PlaylistDetailScreen extends StatelessWidget {
  final Playlist playlist;

  const PlaylistDetailScreen({
    super.key,
    required this.playlist,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(playlist.name),
      ),
      body: playlist.songs.isEmpty
          ? Center(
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
                    'No songs in this playlist',
                    style: Theme.of(context).textTheme.displayMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Add songs from search or queue',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            )
          : ReorderableListView.builder(
              itemCount: playlist.songs.length,
              onReorder: (oldIndex, newIndex) async {
                final library = Provider.of<LibraryProvider>(
                  context,
                  listen: false,
                );
                await library.reorderPlaylistSongs(
                  playlist.id,
                  oldIndex,
                  newIndex,
                );
              },
              itemBuilder: (context, index) {
                final song = playlist.songs[index];

                return ListTile(
                  key: ValueKey(song.videoId),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: CachedNetworkImage(
                      imageUrl: song.thumbnailUrl,
                      width: 56,
                      height: 56,
                      fit: BoxFit.cover,
                      placeholder: (context, url) => Container(
                        color: Theme.of(context).cardTheme.color,
                      ),
                    ),
                  ),
                  title: Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    song.channelName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () async {
                          final library = Provider.of<LibraryProvider>(
                            context,
                            listen: false,
                          );
                          await library.removeSongFromPlaylist(
                            playlist.id,
                            song.videoId,
                          );

                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Removed ${song.title}'),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          }
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.add),
                        onPressed: () async {
                          final roomProvider = Provider.of<RoomProvider>(
                            context,
                            listen: false,
                          );
                          final user = roomProvider.currentUser;

                          if (user != null) {
                            final queueItem = QueueItem(song: song, addedBy: user);
                            await roomProvider.addToQueue(queueItem);

                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Added ${song.title} to queue'),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          }
                        },
                      ),
                    ],
                  ),
                  onTap: () async {
                    // Add to queue and play
                    final roomProvider = Provider.of<RoomProvider>(
                      context,
                      listen: false,
                    );
                    final user = roomProvider.currentUser;

                    if (user != null) {
                      final queueItem = QueueItem(song: song, addedBy: user);
                      await roomProvider.addToQueue(queueItem, addNext: true);
                    }
                  },
                );
              },
            ),
    );
  }
}
