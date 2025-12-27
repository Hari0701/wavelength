import 'song.dart';

enum DownloadStatus {
  queued,
  downloading,
  completed,
  failed,
  paused,
}

class DownloadedSong {
  final String videoId;
  final String title;
  final String channelName;
  final String thumbnailUrl;
  final int durationSeconds;
  final String? localFilePath;
  final int fileSizeBytes;
  final DownloadStatus status;
  final double progress; // 0.0 to 1.0
  final DateTime downloadedAt;
  final String? errorMessage;

  DownloadedSong({
    required this.videoId,
    required this.title,
    required this.channelName,
    required this.thumbnailUrl,
    required this.durationSeconds,
    this.localFilePath,
    this.fileSizeBytes = 0,
    this.status = DownloadStatus.queued,
    this.progress = 0.0,
    required this.downloadedAt,
    this.errorMessage,
  });

  Song toSong() {
    return Song(
      videoId: videoId,
      title: title,
      channelName: channelName,
      thumbnailUrl: thumbnailUrl,
      duration: Duration(seconds: durationSeconds),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'videoId': videoId,
      'title': title,
      'channelName': channelName,
      'thumbnailUrl': thumbnailUrl,
      'durationSeconds': durationSeconds,
      'localFilePath': localFilePath,
      'fileSizeBytes': fileSizeBytes,
      'status': status.index,
      'progress': progress,
      'downloadedAt': downloadedAt.millisecondsSinceEpoch,
      'errorMessage': errorMessage,
    };
  }

  factory DownloadedSong.fromMap(Map<String, dynamic> map) {
    return DownloadedSong(
      videoId: map['videoId'] as String,
      title: map['title'] as String,
      channelName: map['channelName'] as String,
      thumbnailUrl: map['thumbnailUrl'] as String,
      durationSeconds: map['durationSeconds'] as int,
      localFilePath: map['localFilePath'] as String?,
      fileSizeBytes: map['fileSizeBytes'] as int? ?? 0,
      status: DownloadStatus.values[map['status'] as int? ?? 0],
      progress: (map['progress'] as num?)?.toDouble() ?? 0.0,
      downloadedAt: DateTime.fromMillisecondsSinceEpoch(map['downloadedAt'] as int),
      errorMessage: map['errorMessage'] as String?,
    );
  }

  factory DownloadedSong.fromSong(Song song) {
    return DownloadedSong(
      videoId: song.videoId,
      title: song.title,
      channelName: song.channelName,
      thumbnailUrl: song.thumbnailUrl,
      durationSeconds: song.duration.inSeconds,
      downloadedAt: DateTime.now(),
    );
  }

  DownloadedSong copyWith({
    String? videoId,
    String? title,
    String? channelName,
    String? thumbnailUrl,
    int? durationSeconds,
    String? localFilePath,
    int? fileSizeBytes,
    DownloadStatus? status,
    double? progress,
    DateTime? downloadedAt,
    String? errorMessage,
  }) {
    return DownloadedSong(
      videoId: videoId ?? this.videoId,
      title: title ?? this.title,
      channelName: channelName ?? this.channelName,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      localFilePath: localFilePath ?? this.localFilePath,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      downloadedAt: downloadedAt ?? this.downloadedAt,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}
