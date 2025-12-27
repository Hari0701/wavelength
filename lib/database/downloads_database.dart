import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/downloaded_song.dart';

class DownloadsDatabase {
  static final DownloadsDatabase instance = DownloadsDatabase._internal();
  static Database? _database;

  DownloadsDatabase._internal();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'downloads.db');

    return await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE downloads(
            videoId TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            channelName TEXT NOT NULL,
            thumbnailUrl TEXT NOT NULL,
            durationSeconds INTEGER NOT NULL,
            localFilePath TEXT,
            fileSizeBytes INTEGER NOT NULL DEFAULT 0,
            status INTEGER NOT NULL DEFAULT 0,
            progress REAL NOT NULL DEFAULT 0.0,
            downloadedAt INTEGER NOT NULL,
            errorMessage TEXT
          )
        ''');
      },
    );
  }

  // Insert or update download
  Future<void> insertDownload(DownloadedSong download) async {
    final db = await database;
    await db.insert(
      'downloads',
      download.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // Get download by videoId
  Future<DownloadedSong?> getDownload(String videoId) async {
    final db = await database;
    final maps = await db.query(
      'downloads',
      where: 'videoId = ?',
      whereArgs: [videoId],
    );

    if (maps.isEmpty) return null;
    return DownloadedSong.fromMap(maps.first);
  }

  // Get all downloads
  Future<List<DownloadedSong>> getAllDownloads() async {
    final db = await database;
    final maps = await db.query(
      'downloads',
      orderBy: 'downloadedAt DESC',
    );

    return maps.map((map) => DownloadedSong.fromMap(map)).toList();
  }

  // Get downloads by status
  Future<List<DownloadedSong>> getDownloadsByStatus(DownloadStatus status) async {
    final db = await database;
    final maps = await db.query(
      'downloads',
      where: 'status = ?',
      whereArgs: [status.index],
      orderBy: 'downloadedAt DESC',
    );

    return maps.map((map) => DownloadedSong.fromMap(map)).toList();
  }

  // Update download status
  Future<void> updateDownloadStatus(
    String videoId,
    DownloadStatus status, {
    double? progress,
    String? errorMessage,
  }) async {
    final db = await database;
    final Map<String, dynamic> values = {
      'status': status.index,
    };

    if (progress != null) values['progress'] = progress;
    if (errorMessage != null) values['errorMessage'] = errorMessage;

    await db.update(
      'downloads',
      values,
      where: 'videoId = ?',
      whereArgs: [videoId],
    );
  }

  // Update download file info
  Future<void> updateDownloadFile(
    String videoId,
    String filePath,
    int fileSize,
  ) async {
    final db = await database;
    await db.update(
      'downloads',
      {
        'localFilePath': filePath,
        'fileSizeBytes': fileSize,
        'status': DownloadStatus.completed.index,
        'progress': 1.0,
      },
      where: 'videoId = ?',
      whereArgs: [videoId],
    );
  }

  // Delete download
  Future<void> deleteDownload(String videoId) async {
    final db = await database;
    await db.delete(
      'downloads',
      where: 'videoId = ?',
      whereArgs: [videoId],
    );
  }

  // Check if song is downloaded
  Future<bool> isDownloaded(String videoId) async {
    final download = await getDownload(videoId);
    return download != null && download.status == DownloadStatus.completed;
  }

  // Get total storage used
  Future<int> getTotalStorageUsed() async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT SUM(fileSizeBytes) as total FROM downloads WHERE status = ?',
      [DownloadStatus.completed.index],
    );

    return (result.first['total'] as int?) ?? 0;
  }

  // Get download count
  Future<int> getDownloadCount() async {
    final db = await database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM downloads WHERE status = ?',
      [DownloadStatus.completed.index],
    );

    return Sqflite.firstIntValue(result) ?? 0;
  }

  // Clear all downloads
  Future<void> clearAll() async {
    final db = await database;
    await db.delete('downloads');
  }
}
