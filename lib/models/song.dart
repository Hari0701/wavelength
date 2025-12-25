class Song {
  final String videoId;
  final String title;
  final String channelName;
  final String thumbnailUrl;
  final Duration duration;

  Song({
    required this.videoId,
    required this.title,
    required this.channelName,
    required this.thumbnailUrl,
    required this.duration,
  });

  Map<String, dynamic> toJson() {
    return {
      'videoId': videoId,
      'title': title,
      'channelName': channelName,
      'thumbnailUrl': thumbnailUrl,
      'durationSeconds': duration.inSeconds,
    };
  }

  factory Song.fromJson(Map<String, dynamic> json) {
    return Song(
      videoId: json['videoId'] ?? '',
      title: json['title'] ?? '',
      channelName: json['channelName'] ?? '',
      thumbnailUrl: json['thumbnailUrl'] ?? '',
      duration: Duration(seconds: json['durationSeconds'] ?? 0),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Song && other.videoId == videoId;
  }

  @override
  int get hashCode => videoId.hashCode;
}
