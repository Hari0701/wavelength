import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../providers/library_provider.dart';
import '../providers/room_provider.dart';
import '../models/downloaded_song.dart';
import '../models/queue_item.dart';

class DownloadsScreen extends StatelessWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Downloads'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) async {
              if (value == 'clear') {
                _showClearDialog(context);
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'clear',
                child: Text('Clear all'),
              ),
            ],
          ),
        ],
      ),
      body: Consumer<LibraryProvider>(
        builder: (context, library, _) {
          final downloads = library.downloads;

          return Column(
            children: [
              // Storage info
              FutureBuilder<Map<String, dynamic>>(
                future: library.getStorageInfo(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const SizedBox.shrink();
                  }

                  final info = snapshot.data!;
                  final count = info['count'] as int;
                  final formattedSize = info['formattedSize'] as String;

                  return Container(
                    padding: const EdgeInsets.all(16),
                    margin: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardTheme.color,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Storage Used',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              formattedSize,
                              style: Theme.of(context).textTheme.displayMedium?.copyWith(
                                    fontSize: 24,
                                  ),
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'Downloads',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              count.toString(),
                              style: Theme.of(context).textTheme.displayMedium?.copyWith(
                                    fontSize: 24,
                                  ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),

              // Downloads list
              Expanded(
                child: downloads.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.download,
                              size: 80,
                              color: Theme.of(context).textTheme.bodyMedium?.color,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'No downloads yet',
                              style: Theme.of(context).textTheme.displayMedium,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Download songs for offline playback',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        itemCount: downloads.length,
                        itemBuilder: (context, index) {
                          final download = downloads[index];
                          return _buildDownloadItem(context, library, download);
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDownloadItem(
    BuildContext context,
    LibraryProvider library,
    DownloadedSong download,
  ) {
    return ListTile(
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: CachedNetworkImage(
          imageUrl: download.thumbnailUrl,
          width: 56,
          height: 56,
          fit: BoxFit.cover,
          placeholder: (context, url) => Container(
            color: Theme.of(context).cardTheme.color,
          ),
        ),
      ),
      title: Text(
        download.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: _buildSubtitle(context, library, download),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (download.status == DownloadStatus.completed)
            IconButton(
              icon: const Icon(Icons.add),
              onPressed: () async {
                final roomProvider = Provider.of<RoomProvider>(
                  context,
                  listen: false,
                );
                final user = roomProvider.currentUser;

                if (user != null) {
                  final queueItem = QueueItem(song: download.toSong(), addedBy: user);
                  await roomProvider.addToQueue(queueItem);

                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Added ${download.title} to queue'),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                }
              },
            ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              await library.deleteDownload(download.videoId);

              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Deleted ${download.title}'),
                    duration: const Duration(seconds: 2),
                  ),
                );
              }
            },
          ),
        ],
      ),
      onTap: download.status == DownloadStatus.completed
          ? () async {
              // Add to queue and play
              final roomProvider = Provider.of<RoomProvider>(
                context,
                listen: false,
              );
              final user = roomProvider.currentUser;

              if (user != null) {
                final queueItem = QueueItem(song: download.toSong(), addedBy: user);
                await roomProvider.addToQueue(queueItem, addNext: true);
              }
            }
          : null,
    );
  }

  Widget _buildSubtitle(
    BuildContext context,
    LibraryProvider library,
    DownloadedSong download,
  ) {
    switch (download.status) {
      case DownloadStatus.downloading:
        return StreamBuilder<double>(
          stream: library.getDownloadProgress(download.videoId),
          builder: (context, snapshot) {
            final progress = snapshot.data ?? download.progress;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  download.channelName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                LinearProgressIndicator(value: progress),
                const SizedBox(height: 2),
                Text(
                  'Downloading ${(progress * 100).toStringAsFixed(0)}%',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            );
          },
        );

      case DownloadStatus.completed:
        final sizeStr = _formatBytes(download.fileSizeBytes);
        return Text(
          '${download.channelName} • $sizeStr',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );

      case DownloadStatus.failed:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              download.channelName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              'Download failed',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.red,
                  ),
            ),
          ],
        );

      case DownloadStatus.paused:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              download.channelName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              'Paused',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );

      case DownloadStatus.queued:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              download.channelName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              'Queued',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  void _showClearDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear All Downloads'),
        content: const Text('Are you sure you want to delete all downloaded songs?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              final library = Provider.of<LibraryProvider>(
                context,
                listen: false,
              );
              await library.clearAllDownloads();

              if (context.mounted) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('All downloads cleared'),
                    duration: Duration(seconds: 2),
                  ),
                );
              }
            },
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }
}
