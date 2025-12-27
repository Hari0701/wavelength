import 'song.dart';

class Playlist {
  final String id;
  final String name;
  final String userId;
  final List<Song> songs;
  final DateTime createdAt;
  final String? coverImageUrl;

  Playlist({
    required this.id,
    required this.name,
    required this.userId,
    required this.songs,
    required this.createdAt,
    this.coverImageUrl,
  });

  // Get song count
  int get songCount => songs.length;

  // Get cover image (first song's thumbnail or null)
  String? get defaultCoverImage =>
      coverImageUrl ?? (songs.isNotEmpty ? songs.first.thumbnailUrl : null);

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'userId': userId,
      'songs': songs.map((s) => {
        'videoId': s.videoId,
        'title': s.title,
        'channelName': s.channelName,
        'thumbnailUrl': s.thumbnailUrl,
        'durationSeconds': s.duration.inSeconds,
      }).toList(),
      'createdAt': createdAt.millisecondsSinceEpoch,
      'coverImageUrl': coverImageUrl,
    };
  }

  factory Playlist.fromJson(Map<String, dynamic> json) {
    final songsData = json['songs'] as List<dynamic>?;
    final songs = songsData?.map((s) {
      final songMap = Map<String, dynamic>.from(s as Map);
      return Song(
        videoId: songMap['videoId'] as String,
        title: songMap['title'] as String,
        channelName: songMap['channelName'] as String,
        thumbnailUrl: songMap['thumbnailUrl'] as String,
        duration: Duration(seconds: songMap['durationSeconds'] as int),
      );
    }).toList() ?? [];

    return Playlist(
      id: json['id'] as String,
      name: json['name'] as String,
      userId: json['userId'] as String,
      songs: songs,
      createdAt: DateTime.fromMillisecondsSinceEpoch(json['createdAt'] as int),
      coverImageUrl: json['coverImageUrl'] as String?,
    );
  }

  Playlist copyWith({
    String? id,
    String? name,
    String? userId,
    List<Song>? songs,
    DateTime? createdAt,
    String? coverImageUrl,
  }) {
    return Playlist(
      id: id ?? this.id,
      name: name ?? this.name,
      userId: userId ?? this.userId,
      songs: songs ?? this.songs,
      createdAt: createdAt ?? this.createdAt,
      coverImageUrl: coverImageUrl ?? this.coverImageUrl,
    );
  }
}
