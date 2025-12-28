import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import 'services/firebase_service.dart';
import 'services/audio_service.dart';
import 'services/sync_service.dart';
import 'services/remote_config_service.dart';
import 'providers/room_provider.dart';
import 'providers/playback_provider.dart';
import 'providers/library_provider.dart';
import 'screens/welcome_screen.dart';
import 'theme/app_theme.dart';

const bool kRunServerDiagnosticsOnStartup = false;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();

  // Initialize Remote Config
  await RemoteConfigService().initialize();

  runApp(const WavelengthApp());
}

class WavelengthApp extends StatefulWidget {
  const WavelengthApp({super.key});

  @override
  State<WavelengthApp> createState() => _WavelengthAppState();
}

class _WavelengthAppState extends State<WavelengthApp> {
  late AudioPlayerService audioService;
  late FirebaseService firebaseService;
  late SyncService syncService;

  @override
  void initState() {
    super.initState();

    audioService = AudioPlayerService();
    firebaseService = FirebaseService();
    syncService = SyncService(firebaseService, audioService);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeServices();
    });
  }

  Future<void> _initializeServices() async {
    try {
      // Request notification permission (Android 13+)
      await _requestNotificationPermission();

      await audioService.initialize();

      if (kDebugMode && kRunServerDiagnosticsOnStartup) {
        print('Running server diagnostics');
      }

      setState(() {});

      print('All services initialized');
    } catch (e) {
      print('Service initialization error: $e');
    }
  }

  Future<void> _requestNotificationPermission() async {
    final status = await Permission.notification.status;

    if (status.isDenied) {
      print('📱 Requesting notification permission...');
      final result = await Permission.notification.request();

      if (result.isGranted) {
        print('✅ Notification permission granted');
      } else if (result.isDenied) {
        print('❌ Notification permission denied');
      } else if (result.isPermanentlyDenied) {
        print('❌ Notification permission permanently denied');
        // Show dialog to open settings
        if (mounted) {
          _showPermissionDialog();
        }
      }
    } else if (status.isGranted) {
      print('✅ Notification permission already granted');
    }
  }

  void _showPermissionDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Notification Permission Required'),
        content: const Text(
          'Wavelength needs notification permission to show playback controls. '
          'Please enable notifications in your device settings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              openAppSettings();
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    audioService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => RoomProvider(firebaseService, syncService),
        ),
        ChangeNotifierProvider(
          create: (_) => PlaybackProvider(audioService, syncService),
        ),
        ChangeNotifierProvider(
          create: (_) => LibraryProvider(),
        ),
      ],
      child: MaterialApp(
        title: 'Wavelength',
        theme: AppTheme.darkTheme,
        debugShowCheckedModeBanner: false,
        home: const WelcomeScreen(),
      ),
    );
  }
}
