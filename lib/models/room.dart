import 'user.dart';
import 'queue_item.dart';

class Room {
  final String code;
  final List<User> users;
  final List<QueueItem> queue;
  final int? currentSongIndex;
  final bool isPlaying;
  final int positionMs;
  final DateTime lastUpdated;

  Room({
    required this.code,
    required this.users,
    required this.queue,
    this.currentSongIndex,
    this.isPlaying = false,
    this.positionMs = 0,
    required this.lastUpdated,
  });

  QueueItem? get currentSong {
    if (currentSongIndex == null ||
        currentSongIndex! < 0 ||
        currentSongIndex! >= queue.length) {
      return null;
    }
    return queue[currentSongIndex!];
  }

  bool get isFull => users.length >= 2;

  Map<String, dynamic> toJson() {
    return {
      'code': code,
      'users': users.map((u) => u.toJson()).toList(),
      'queue': queue.map((q) => q.toJson()).toList(),
      'currentSongIndex': currentSongIndex,
      'isPlaying': isPlaying,
      'positionMs': positionMs,
      'lastUpdated': lastUpdated.millisecondsSinceEpoch,
    };
  }

  factory Room.fromJson(Map<String, dynamic> json) {
    return Room(
      code: json['code'] ?? '',
      users:
          (json['users'] as List?)
              ?.map((u) => User.fromJson(Map<String, dynamic>.from(u as Map)))
              .toList() ??
          [],
      queue:
          (json['queue'] as List?)
              ?.map(
                (q) => QueueItem.fromJson(Map<String, dynamic>.from(q as Map)),
              )
              .toList() ??
          [],
      currentSongIndex: json['currentSongIndex'],
      isPlaying: json['isPlaying'] ?? false,
      positionMs: json['positionMs'] ?? 0,
      lastUpdated: DateTime.fromMillisecondsSinceEpoch(
        json['lastUpdated'] ?? DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Room copyWith({
    String? code,
    List<User>? users,
    List<QueueItem>? queue,
    int? currentSongIndex,
    bool? isPlaying,
    int? positionMs,
    DateTime? lastUpdated,
  }) {
    return Room(
      code: code ?? this.code,
      users: users ?? this.users,
      queue: queue ?? this.queue,
      currentSongIndex: currentSongIndex ?? this.currentSongIndex,
      isPlaying: isPlaying ?? this.isPlaying,
      positionMs: positionMs ?? this.positionMs,
      lastUpdated: lastUpdated ?? this.lastUpdated,
    );
  }
}
