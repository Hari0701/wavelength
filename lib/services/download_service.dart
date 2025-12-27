import 'dart:async';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../models/song.dart';
import '../models/downloaded_song.dart';
import '../database/downloads_database.dart';
import 'remote_config_service.dart';

class DownloadService {
  static final DownloadService _instance = DownloadService._internal();
  factory DownloadService() => _instance;
  DownloadService._internal();

  final DownloadsDatabase _db = DownloadsDatabase.instance;
  final YoutubeExplode _youtube = YoutubeExplode();
  final RemoteConfigService _remoteConfig = RemoteConfigService();

  final Map<String, StreamController<double>> _progressControllers = {};
  final Set<String> _activeDownloads = {};
  final Map<String, bool> _cancelFlags = {}; // Track cancellation requests

  // Stream for download progress
  Stream<double> getDownloadProgress(String videoId) {
    _progressControllers[videoId] ??= StreamController<double>.broadcast();
    return _progressControllers[videoId]!.stream;
  }

  // Check if download is in progress
  bool isDownloading(String videoId) => _activeDownloads.contains(videoId);

  // Cancel download
  Future<void> cancelDownload(String videoId) async {
    if (_activeDownloads.contains(videoId)) {
      _cancelFlags[videoId] = true;
      _activeDownloads.remove(videoId);
      await _db.updateDownloadStatus(
        videoId,
        DownloadStatus.failed,
        errorMessage: 'Cancelled by user',
      );
      _progressControllers[videoId]?.close();
      _progressControllers.remove(videoId);
      _cancelFlags.remove(videoId);
    }
  }

  // Download a song
  Future<void> downloadSong(Song song) async {
    if (_activeDownloads.contains(song.videoId)) {
      print('Already downloading: ${song.title}');
      return;
    }

    _activeDownloads.add(song.videoId);
    _cancelFlags[song.videoId] = false;

    // Create download entry
    final downloadedSong = DownloadedSong.fromSong(song);
    await _db.insertDownload(downloadedSong);

    try {
      await _db.updateDownloadStatus(song.videoId, DownloadStatus.downloading);

      // Check for cancellation
      if (_cancelFlags[song.videoId] == true) {
        throw Exception('Cancelled by user');
      }

      // Try proxy download first (more reliable than YouTube direct)
      File? downloadedFile;
      try {
        print('Downloading from proxy: ${song.title}');
        downloadedFile = await _downloadFromProxy(song);
      } catch (e) {
        print('Proxy download failed: $e');
        // Check for cancellation before retry
        if (_cancelFlags[song.videoId] == true) {
          throw Exception('Cancelled by user');
        }
        print('Trying YouTube direct download');
        downloadedFile = await _downloadFromYouTube(song);
      }

      // Check for cancellation after download
      if (_cancelFlags[song.videoId] == true) {
        if (downloadedFile != null && await downloadedFile.exists()) {
          await downloadedFile.delete();
        }
        throw Exception('Cancelled by user');
      }

      if (downloadedFile != null) {
        final fileSize = await downloadedFile.length();
        await _db.updateDownloadFile(
          song.videoId,
          downloadedFile.path,
          fileSize,
        );

        _updateProgress(song.videoId, 1.0);
        print('✅ Download completed: ${song.title}');
      } else {
        throw Exception('Failed to download file');
      }
    } catch (e) {
      print('Download error: $e');
      await _db.updateDownloadStatus(
        song.videoId,
        DownloadStatus.failed,
        errorMessage: e.toString(),
      );
    } finally {
      _activeDownloads.remove(song.videoId);
      _cancelFlags.remove(song.videoId);
      _progressControllers[song.videoId]?.close();
      _progressControllers.remove(song.videoId);
    }
  }

  // Download from YouTube directly
  Future<File?> _downloadFromYouTube(Song song) async {
    final manifest = await _youtube.videos.streamsClient.getManifest(
      song.videoId,
    );

    // Get audio-only stream (best quality)
    final audioStream = manifest.audioOnly.withHighestBitrate();

    // Get downloads directory
    final dir = await _getDownloadsDirectory();
    final filePath = '${dir.path}/${song.videoId}.m4a';
    final file = File(filePath);

    // Download with progress
    final stream = _youtube.videos.streamsClient.get(audioStream);
    final fileStream = file.openWrite();

    int downloaded = 0;
    final totalSize = audioStream.size.totalBytes;

    try {
      await for (final data in stream) {
        // Check for cancellation
        if (_cancelFlags[song.videoId] == true) {
          await fileStream.close();
          if (await file.exists()) {
            await file.delete();
          }
          throw Exception('Cancelled by user');
        }

        fileStream.add(data);
        downloaded += data.length;

        final progress = downloaded / totalSize;
        _updateProgress(song.videoId, progress);
        await _db.updateDownloadStatus(
          song.videoId,
          DownloadStatus.downloading,
          progress: progress,
        );
      }

      await fileStream.close();
      return file;
    } catch (e) {
      await fileStream.close();
      if (await file.exists()) {
        await file.delete();
      }
      rethrow;
    }
  }

  // Download from proxy (server)
  Future<File?> _downloadFromProxy(Song song) async {
    final serverUrl = await _getWorkingServerUrl();
    final downloadUrl = '$serverUrl/api/download/${song.videoId}';

    print('Starting download from: $downloadUrl');

    final request = http.Request('GET', Uri.parse(downloadUrl));
    final response = await request.send();

    if (response.statusCode != 200) {
      throw Exception('Server download failed: ${response.statusCode}');
    }

    final dir = await _getDownloadsDirectory();
    final filePath = '${dir.path}/${song.videoId}.m4a';
    final file = File(filePath);

    final contentLength = response.contentLength ?? 0;
    int downloadedBytes = 0;

    final sink = file.openWrite();

    try {
      await for (final chunk in response.stream) {
        // Check for cancellation
        if (_cancelFlags[song.videoId] == true) {
          await sink.close();
          if (await file.exists()) {
            await file.delete();
          }
          throw Exception('Cancelled by user');
        }

        sink.add(chunk);
        downloadedBytes += chunk.length;

        // Update progress
        if (contentLength > 0) {
          final progress = downloadedBytes / contentLength;
          _updateProgress(song.videoId, progress);
          await _db.updateDownloadStatus(
            song.videoId,
            DownloadStatus.downloading,
            progress: progress,
          );
        }
      }

      await sink.close();
      _updateProgress(song.videoId, 1.0);
      print('Download completed from proxy');
      return file;
    } catch (e) {
      await sink.close();
      if (await file.exists()) {
        await file.delete();
      }
      rethrow;
    }
  }

  Future<String> _getWorkingServerUrl() async {
    final proxyUrl = _remoteConfig.proxyUrl;
    final proxyIp = _remoteConfig.proxyIp;

    try {
      final response = await http
          .get(Uri.parse('$proxyUrl/health'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) return proxyUrl;
    } catch (e) {
      print('Hostname failed: $e');
    }

    try {
      final response = await http
          .get(Uri.parse('$proxyIp/health'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) return proxyIp;
    } catch (e) {
      print('IP also failed: $e');
    }

    return proxyUrl;
  }

  void _updateProgress(String videoId, double progress) {
    _progressControllers[videoId]?.add(progress);
  }

  // Get downloads directory
  Future<Directory> _getDownloadsDirectory() async {
    final appDir = await getApplicationDocumentsDirectory();
    final downloadsDir = Directory('${appDir.path}/downloads');

    if (!await downloadsDir.exists()) {
      await downloadsDir.create(recursive: true);
    }

    return downloadsDir;
  }

  // Delete download
  Future<void> deleteDownload(String videoId) async {
    final download = await _db.getDownload(videoId);

    if (download != null && download.localFilePath != null) {
      final file = File(download.localFilePath!);
      if (await file.exists()) {
        await file.delete();
      }
    }

    await _db.deleteDownload(videoId);
  }

  // Get downloaded song file path
  Future<String?> getDownloadedFilePath(String videoId) async {
    final download = await _db.getDownload(videoId);

    if (download?.status == DownloadStatus.completed &&
        download?.localFilePath != null) {
      return download!.localFilePath!;
    }

    return null;
  }

  // Check if song is downloaded
  Future<bool> isDownloaded(String videoId) async {
    return await _db.isDownloaded(videoId);
  }

  // Get all downloads
  Future<List<DownloadedSong>> getAllDownloads() async {
    return await _db.getAllDownloads();
  }

  // Get downloads stream
  Stream<List<DownloadedSong>> getDownloadsStream() async* {
    while (true) {
      yield await _db.getAllDownloads();
      await Future.delayed(const Duration(seconds: 1));
    }
  }

  // Get storage info
  Future<Map<String, dynamic>> getStorageInfo() async {
    final totalBytes = await _db.getTotalStorageUsed();
    final count = await _db.getDownloadCount();

    // Get total MB
    final totalMB = totalBytes / (1024 * 1024);

    return {
      'totalBytes': totalBytes,
      'totalMB': totalMB,
      'count': count,
      'formattedSize': _formatBytes(totalBytes),
    };
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  // Pause download (for future implementation)
  Future<void> pauseDownload(String videoId) async {
    _activeDownloads.remove(videoId);
    await _db.updateDownloadStatus(videoId, DownloadStatus.paused);
  }

  // Resume download (for future implementation)
  Future<void> resumeDownload(String videoId) async {
    final download = await _db.getDownload(videoId);
    if (download != null) {
      await downloadSong(download.toSong());
    }
  }

  // Clear all downloads
  Future<void> clearAllDownloads() async {
    final downloads = await _db.getAllDownloads();

    for (final download in downloads) {
      if (download.localFilePath != null) {
        final file = File(download.localFilePath!);
        if (await file.exists()) {
          await file.delete();
        }
      }
    }

    await _db.clearAll();
  }

  void dispose() {
    for (final controller in _progressControllers.values) {
      controller.close();
    }
    _progressControllers.clear();
    _youtube.close();
  }
}
