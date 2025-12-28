import 'dart:math';
import 'package:firebase_database/firebase_database.dart';
import '../models/room.dart';
import '../models/user.dart';
import '../models/queue_item.dart';

class FirebaseService {
  final DatabaseReference _database = FirebaseDatabase.instance.ref();

  // Generate a random 6-digit room code
  String generateRoomCode() {
    final random = Random();
    return (100000 + random.nextInt(900000)).toString();
  }

  // Create a new room
  Future<Room> createRoom(User user) async {
    String code = generateRoomCode();

    // Check if code already exists, generate new one if needed
    bool exists = await roomExists(code);
    while (exists) {
      code = generateRoomCode();
      exists = await roomExists(code);
    }

    final room = Room(
      code: code,
      users: [user],
      queue: [],
      currentSongIndex: null,
      isPlaying: false,
      positionMs: 0,
      lastUpdated: DateTime.now(),
    );

    await _database.child('rooms/$code').set(room.toJson());
    return room;
  }

  // Check if room exists
  Future<bool> roomExists(String code) async {
    final snapshot = await _database.child('rooms/$code').get();
    return snapshot.exists;
  }

  // Join an existing room
  Future<Room?> joinRoom(String code, User user) async {
    final snapshot = await _database.child('rooms/$code').get();

    if (!snapshot.exists) {
      return null;
    }

    final roomData = Map<String, dynamic>.from(snapshot.value as Map);
    final room = Room.fromJson(roomData);

    if (room.isFull) {
      throw Exception('Room is full');
    }

    // Check if user already in room
    if (room.users.any((u) => u.id == user.id)) {
      return room;
    }

    // CRITICAL FIX: Use transaction to prevent race condition
    // when multiple users join simultaneously
    final usersRef = _database.child('rooms/$code/users');

    await usersRef.runTransaction((currentValue) {
      if (currentValue == null) {
        // Room was deleted, abort
        return Transaction.abort();
      }

      final currentUsers = (currentValue as List)
          .map((u) => User.fromJson(Map<String, dynamic>.from(u as Map)))
          .toList();

      // Double-check user not already added by another transaction
      if (currentUsers.any((u) => u.id == user.id)) {
        return Transaction.success(currentValue);
      }

      // Add user atomically
      final updatedUsers = [...currentUsers, user];
      return Transaction.success(
        updatedUsers.map((u) => u.toJson()).toList()
      );
    });

    // Fetch updated room
    final updatedSnapshot = await _database.child('rooms/$code').get();
    final updatedRoomData = Map<String, dynamic>.from(updatedSnapshot.value as Map);
    return Room.fromJson(updatedRoomData);
  }

  // Leave room
  Future<void> leaveRoom(String code, String userId) async {
    final snapshot = await _database.child('rooms/$code').get();

    if (!snapshot.exists) return;

    final roomData = Map<String, dynamic>.from(snapshot.value as Map);
    final room = Room.fromJson(roomData);

    final updatedUsers = room.users.where((u) => u.id != userId).toList();

    if (updatedUsers.isEmpty) {
      // Delete room if no users left
      await _database.child('rooms/$code').remove();
    } else {
      await _database
          .child('rooms/$code/users')
          .set(updatedUsers.map((u) => u.toJson()).toList());
    }
  }

  // Listen to room updates
  Stream<Room?> listenToRoom(String code) {
    return _database.child('rooms/$code').onValue.map((event) {
      if (!event.snapshot.exists) return null;

      final data = Map<String, dynamic>.from(event.snapshot.value as Map);
      return Room.fromJson(data);
    });
  }

  // Update playback state
  Future<void> updatePlaybackState({
    required String code,
    bool? isPlaying,
    int? positionMs,
    int? currentSongIndex,
  }) async {
    final updates = <String, dynamic>{
      'lastUpdated': DateTime.now().millisecondsSinceEpoch,
    };

    if (isPlaying != null) updates['isPlaying'] = isPlaying;
    if (positionMs != null) updates['positionMs'] = positionMs;
    if (currentSongIndex != null) {
      updates['currentSongIndex'] = currentSongIndex;
    }

    await _database.child('rooms/$code').update(updates);
  }

  // Add song to queue
  Future<void> addToQueue(
    String code,
    QueueItem item, {
    bool addNext = false,
  }) async {
    final snapshot = await _database.child('rooms/$code/queue').get();

    List<QueueItem> queue = [];
    bool wasEmpty =
        !snapshot.exists || (snapshot.value as List?)?.isEmpty == true;

    if (snapshot.exists && snapshot.value != null) {
      final queueData = List<Map<String, dynamic>>.from(
        (snapshot.value as List).map((e) => Map<String, dynamic>.from(e)),
      );
      queue = queueData.map((q) => QueueItem.fromJson(q)).toList();
    }

    if (addNext) {
      // Get current index
      final currentSnapshot = await _database
          .child('rooms/$code/currentSongIndex')
          .get();
      final currentIndex = currentSnapshot.value as int? ?? -1;

      // Insert after current song
      queue.insert(currentIndex + 1, item);
    } else {
      queue.add(item);
    }

    // Update queue
    await _database
        .child('rooms/$code/queue')
        .set(queue.map((q) => q.toJson()).toList());

    // If this was the first song added, set currentSongIndex to 0 AND start playing
    if (wasEmpty && queue.isNotEmpty) {
      await updatePlaybackState(
        code: code,
        currentSongIndex: 0,
        isPlaying: true,
        positionMs: 0,
      );
    }
  }

  // Remove song from queue
  Future<void> removeFromQueue(String code, String itemId) async {
    final snapshot = await _database.child('rooms/$code').get();

    if (!snapshot.exists) return;

    final roomData = Map<String, dynamic>.from(snapshot.value as Map);
    final room = Room.fromJson(roomData);

    // Find the index of the item to remove
    final removeIndex = room.queue.indexWhere((q) => q.id == itemId);
    if (removeIndex == -1) return; // Item not found

    final currentIndex = room.currentSongIndex;

    // Remove the item from queue
    final updatedQueue = List<QueueItem>.from(room.queue);
    updatedQueue.removeAt(removeIndex);

    // Determine new current index
    int? newCurrentIndex;

    if (currentIndex == null) {
      // No song was playing
      newCurrentIndex = null;
    } else if (removeIndex < currentIndex) {
      // Removed a song before current - shift index down
      newCurrentIndex = currentIndex - 1;
    } else if (removeIndex == currentIndex) {
      // Removed the CURRENTLY PLAYING song - skip to next
      if (updatedQueue.isEmpty) {
        // Queue is now empty
        newCurrentIndex = null;
      } else if (currentIndex >= updatedQueue.length) {
        // Was last song, wrap to first or stop
        newCurrentIndex = null; // Stop playback
      } else {
        // Play the song that's now at the current index
        newCurrentIndex = currentIndex;
      }
    } else {
      // Removed a song after current - index stays the same
      newCurrentIndex = currentIndex;
    }

    // Update the database
    final updates = <String, dynamic>{
      'queue': updatedQueue.map((q) => q.toJson()).toList(),
      'lastUpdated': DateTime.now().millisecondsSinceEpoch,
    };

    if (removeIndex == currentIndex) {
      // If we removed current song, reset position
      updates['positionMs'] = 0;

      if (newCurrentIndex == null) {
        // Stop playing if queue is empty
        updates['isPlaying'] = false;
        updates['currentSongIndex'] = null;
      } else {
        // Continue playing next song
        updates['currentSongIndex'] = newCurrentIndex;
        updates['isPlaying'] = true;
      }
    } else {
      // Just update the index
      updates['currentSongIndex'] = newCurrentIndex;
    }

    await _database.child('rooms/$code').update(updates);
  }

  // Reorder queue
  Future<void> reorderQueue(String code, int oldIndex, int newIndex) async {
    final snapshot = await _database.child('rooms/$code').get();

    if (!snapshot.exists) return;

    final roomData = Map<String, dynamic>.from(snapshot.value as Map);
    final room = Room.fromJson(roomData);

    final queue = List<QueueItem>.from(room.queue);
    final currentIndex = room.currentSongIndex;

    if (oldIndex < newIndex) {
      newIndex -= 1;
    }

    final item = queue.removeAt(oldIndex);
    queue.insert(newIndex, item);

    // Adjust current song index if needed
    int? adjustedCurrentIndex = currentIndex;
    if (currentIndex != null) {
      if (oldIndex == currentIndex) {
        // Moving the current song
        adjustedCurrentIndex = newIndex;
      } else if (oldIndex < currentIndex && newIndex >= currentIndex) {
        // Moving a song from before to after current
        adjustedCurrentIndex = currentIndex - 1;
      } else if (oldIndex > currentIndex && newIndex <= currentIndex) {
        // Moving a song from after to before current
        adjustedCurrentIndex = currentIndex + 1;
      }
    }

    final updates = <String, dynamic>{
      'queue': queue.map((q) => q.toJson()).toList(),
      'lastUpdated': DateTime.now().millisecondsSinceEpoch,
    };

    if (adjustedCurrentIndex != currentIndex) {
      updates['currentSongIndex'] = adjustedCurrentIndex;
    }

    await _database.child('rooms/$code').update(updates);
  }

  // Skip to next song
  Future<void> skipToNext(String code) async {
    // CRITICAL: Use transaction to prevent double-skip race condition
    final roomRef = _database.child('rooms/$code');

    await roomRef.runTransaction((currentValue) {
      if (currentValue == null) return Transaction.abort();

      final roomData = Map<String, dynamic>.from(currentValue as Map);
      final room = Room.fromJson(roomData);

      if (room.currentSongIndex == null) {
        if (room.queue.isNotEmpty) {
          roomData['currentSongIndex'] = 0;
          roomData['positionMs'] = 0;
          roomData['isPlaying'] = true;
        }
      } else {
        final nextIndex = room.currentSongIndex! + 1;
        if (nextIndex < room.queue.length) {
          roomData['currentSongIndex'] = nextIndex;
          roomData['positionMs'] = 0;
          roomData['isPlaying'] = true;
        } else {
          // End of queue
          roomData['isPlaying'] = false;
          roomData['positionMs'] = 0;
        }
      }

      roomData['lastUpdated'] = ServerValue.timestamp;
      return Transaction.success(roomData);
    });
  }

  // Skip to previous song
  Future<void> skipToPrevious(String code) async {
    // CRITICAL: Use transaction to prevent double-skip race condition
    final roomRef = _database.child('rooms/$code');

    await roomRef.runTransaction((currentValue) {
      if (currentValue == null) return Transaction.abort();

      final roomData = Map<String, dynamic>.from(currentValue as Map);
      final room = Room.fromJson(roomData);

      if (room.currentSongIndex == null || room.currentSongIndex! <= 0) {
        // Already at first song or no song playing, restart current song
        roomData['positionMs'] = 0;
        roomData['isPlaying'] = true;
      } else {
        // Go to previous song
        final previousIndex = room.currentSongIndex! - 1;
        roomData['currentSongIndex'] = previousIndex;
        roomData['positionMs'] = 0;
        roomData['isPlaying'] = true;
      }

      roomData['lastUpdated'] = ServerValue.timestamp;
      return Transaction.success(roomData);
    });
  }

  // Clear queue
  Future<void> clearQueue(String code) async {
    await _database.child('rooms/$code').update({
      'queue': [],
      'currentSongIndex': null,
      'isPlaying': false,
      'positionMs': 0,
      'lastUpdated': DateTime.now().millisecondsSinceEpoch,
    });
  }

  // Jump to specific song in queue
  Future<void> jumpToSong(String code, int index) async {
    final snapshot = await _database.child('rooms/$code').get();

    if (!snapshot.exists) return;

    final roomData = Map<String, dynamic>.from(snapshot.value as Map);
    final room = Room.fromJson(roomData);

    if (index < 0 || index >= room.queue.length) return;

    await updatePlaybackState(
      code: code,
      currentSongIndex: index,
      positionMs: 0,
      isPlaying: true,
    );
  }
}
