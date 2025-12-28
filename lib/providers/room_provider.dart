import 'dart:async';
import 'package:flutter/material.dart';
import '../models/room.dart';
import '../models/user.dart';
import '../models/queue_item.dart';
import '../services/firebase_service.dart';
import '../services/sync_service.dart';

class RoomProvider with ChangeNotifier {
  final FirebaseService _firebaseService;
  final SyncService _syncService;

  RoomProvider(this._firebaseService, this._syncService);

  Room? _currentRoom;
  User? _currentUser;
  StreamSubscription<Room?>? _roomSubscription;

  Room? get currentRoom => _currentRoom;
  User? get currentUser => _currentUser;
  bool get isInRoom => _currentRoom != null;
  String? get roomCode => _currentRoom?.code;

  // Create a new room
  Future<void> createRoom(User user) async {
    try {
      _currentUser = user;
      _currentRoom = await _firebaseService.createRoom(user);
      _listenToRoom();
      _syncService.startSync(_currentRoom!.code, user.id);
      notifyListeners();
    } catch (e) {
      print('Error creating room: $e');
      rethrow;
    }
  }

  // Join an existing room
  Future<void> joinRoom(String code, User user) async {
    try {
      _currentUser = user;
      _currentRoom = await _firebaseService.joinRoom(code, user);

      if (_currentRoom == null) {
        throw Exception('Room not found');
      }

      _listenToRoom();
      _syncService.startSync(code, user.id);
      notifyListeners();
    } catch (e) {
      print('Error joining room: $e');
      rethrow;
    }
  }

  // Leave the current room
  Future<void> leaveRoom() async {
    if (_currentRoom == null || _currentUser == null) return;

    try {
      await _firebaseService.leaveRoom(_currentRoom!.code, _currentUser!.id);
      _roomSubscription?.cancel();
      _syncService.stopSync();
      _currentRoom = null;
      _currentUser = null;
      notifyListeners();
    } catch (e) {
      print('Error leaving room: $e');
    }
  }

  // Listen to room updates
  void _listenToRoom() {
    if (_currentRoom == null) return;

    _roomSubscription = _firebaseService
        .listenToRoom(_currentRoom!.code)
        .listen((room) {
          if (room != null) {
            _currentRoom = room;
            notifyListeners();
          }
        });
  }

  // Add song to queue
  Future<void> addToQueue(QueueItem item, {bool addNext = false}) async {
    if (_currentRoom == null) return;

    try {
      await _firebaseService.addToQueue(
        _currentRoom!.code,
        item,
        addNext: addNext,
      );
    } catch (e) {
      print('Error adding to queue: $e');
      rethrow;
    }
  }

  // Remove song from queue
  Future<void> removeFromQueue(String itemId) async {
    if (_currentRoom == null) return;

    try {
      await _firebaseService.removeFromQueue(_currentRoom!.code, itemId);
    } catch (e) {
      print('Error removing from queue: $e');
    }
  }

  // Reorder queue
  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    if (_currentRoom == null) return;

    try {
      await _firebaseService.reorderQueue(
        _currentRoom!.code,
        oldIndex,
        newIndex,
      );
    } catch (e) {
      print('Error reordering queue: $e');
    }
  }

  // Clear queue
  Future<void> clearQueue() async {
    if (_currentRoom == null) return;

    try {
      await _firebaseService.clearQueue(_currentRoom!.code);
    } catch (e) {
      print('Error clearing queue: $e');
    }
  }

  Future<void> playQueueItem(int index) async {
    await _syncService.jumpToSong(index);
  }

  // Update playback state (play/pause/position)
  Future<void> updatePlaybackState({
    bool? isPlaying,
    int? positionMs,
  }) async {
    if (_currentRoom == null) return;

    try {
      await _firebaseService.updatePlaybackState(
        code: _currentRoom!.code,
        isPlaying: isPlaying,
        positionMs: positionMs,
      );
    } catch (e) {
      print('Error updating playback state: $e');
    }
  }

  @override
  void dispose() {
    _roomSubscription?.cancel();
    super.dispose();
  }
}
