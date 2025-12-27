import 'package:uuid/uuid.dart';
import 'song.dart';
import 'user.dart';

class QueueItem {
  final String id;
  final Song song;
  final User addedBy;
  final DateTime addedAt;

  QueueItem({
    String? id,
    required this.song,
    required this.addedBy,
    DateTime? addedAt,
  })  : id = id ?? const Uuid().v4(),
        addedAt = addedAt ?? DateTime.now();

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'song': song.toJson(),
      'addedBy': addedBy.toJson(),
      'addedAt': addedAt.millisecondsSinceEpoch,
    };
  }

  factory QueueItem.fromJson(Map<String, dynamic> json) {
    return QueueItem(
      id: json['id'] ?? '',
      song: Song.fromJson(
        json['song'] != null
            ? Map<String, dynamic>.from(json['song'] as Map)
            : {},
      ),
      addedBy: User.fromJson(
        json['addedBy'] != null
            ? Map<String, dynamic>.from(json['addedBy'] as Map)
            : {},
      ),
      addedAt: DateTime.fromMillisecondsSinceEpoch(json['addedAt'] ?? 0),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is QueueItem && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}
