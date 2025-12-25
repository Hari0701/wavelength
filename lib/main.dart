import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';
import 'services/firebase_service.dart';
import 'services/audio_service.dart';
import 'services/sync_service.dart';
import 'providers/room_provider.dart';
import 'providers/playback_provider.dart';
import 'screens/welcome_screen.dart';
import 'theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase
  await Firebase.initializeApp();

  // Initialize audio service
  final audioService = AudioPlayerService();
  await audioService.initialize();

  runApp(WavelengthApp(audioService: audioService));
}

class WavelengthApp extends StatelessWidget {
  final AudioPlayerService audioService;

  const WavelengthApp({super.key, required this.audioService});

  @override
  Widget build(BuildContext context) {
    // Initialize services
    final firebaseService = FirebaseService();
    final syncService = SyncService(firebaseService, audioService);

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => RoomProvider(firebaseService, syncService),
        ),
        ChangeNotifierProvider(
          create: (_) => PlaybackProvider(audioService, syncService),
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
