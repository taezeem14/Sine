import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'providers/player_provider.dart';
import 'screens/pulsepipe_shell_screen.dart';
import 'services/audio_handler.dart';
import 'services/http_client_pool.dart';
import 'services/storage_service.dart';
import 'services/youtube_importer_service.dart';
import 'theme/ember_theme.dart';
import 'widgets/performance_hud_overlay.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  HttpClientPool.prewarmYouTube().ignore();
  YouTubeImporterService.prewarmVisitorData().ignore();
  EmberTheme.prewarmFonts();

  // Set system navigation & status bar transparent for uniform Android 11–16 edge-to-edge obsidian immersion
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarBrightness: Brightness.dark,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarContrastEnforced: false,
    ),
  );

  debugPrint = (String? message, {int? wrapWidth}) {
    if (message != null) {
      // ignore: avoid_print
      print(message);
    }
  };

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('Sine Flutter Error: ${details.exception}');
  };

  SineAudioHandler audioHandler;
  try {
    final rawHandler = await initAudioHandler();
    audioHandler = rawHandler is SineAudioHandler ? rawHandler : SineAudioHandler();
  } catch (e) {
    debugPrint('AudioHandler init fallback: $e');
    audioHandler = SineAudioHandler();
  }

  StorageService storageService;
  try {
    storageService = await StorageService.init();
  } catch (e) {
    debugPrint('StorageService init fallback: $e');
    storageService = StorageService(null);
  }

  runApp(
    SineMobileApp(
      audioHandler: audioHandler,
      storageService: storageService,
    ),
  );
}

typedef EmberMobileApp = SineMobileApp;

class SineMobileApp extends StatelessWidget {
  final SineAudioHandler audioHandler;
  final StorageService storageService;

  const SineMobileApp({
    super.key,
    required this.audioHandler,
    required this.storageService,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => PlayerProvider(audioHandler, storageService),
        ),
      ],
      child: Selector<PlayerProvider, ThemeData>(
        selector: (_, player) => player.themeData,
        builder: (context, themeData, _) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarBrightness: Brightness.dark,
            statusBarIconBrightness: Brightness.light,
            systemNavigationBarColor: themeData.scaffoldBackgroundColor,
            systemNavigationBarDividerColor: Colors.transparent,
            systemNavigationBarIconBrightness: Brightness.light,
            systemNavigationBarContrastEnforced: false,
          ),
          child: MaterialApp(
            title: 'Sine',
            debugShowCheckedModeBanner: false,
            theme: themeData,
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              // Keep typography & layout density visually persistent across devices,
              // DPIs, and aggressive OEM font-size overrides while preserving accessibility.
              final clampedScaler = mq.textScaler.clamp(
                minScaleFactor: 0.90,
                maxScaleFactor: 1.15,
              );
              return MediaQuery(
                data: mq.copyWith(textScaler: clampedScaler),
                child: PerformanceHudOverlay(
                  child: child ?? const SizedBox.shrink(),
                ),
              );
            },
            home: const PulsePipeShellScreen(),
          ),
        ),
      ),
    );
  }
}
