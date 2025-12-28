import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

class NotificationService {
  static Future<bool> requestPermission() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return true; // iOS doesn't need explicit permission for audio notifications
    }

    final status = await Permission.notification.status;

    if (status.isGranted) {
      debugPrint('✅ Notification permission already granted');
      return true;
    }

    if (status.isDenied) {
      debugPrint('📱 Requesting notification permission...');
      final result = await Permission.notification.request();

      if (result.isGranted) {
        debugPrint('✅ Notification permission granted');
        return true;
      } else {
        debugPrint('❌ Notification permission denied');
        return false;
      }
    }

    if (status.isPermanentlyDenied) {
      debugPrint('❌ Notification permission permanently denied');
      return false;
    }

    return false;
  }

  static Future<bool> checkPermission() async {
    final status = await Permission.notification.status;
    return status.isGranted;
  }

  static Future<void> openSettings() async {
    await openAppSettings();
  }
}
