import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';
import 'package:flutter/foundation.dart';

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
