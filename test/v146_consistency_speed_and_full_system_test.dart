import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:spotify_newpipe/constants/app_constants.dart';
import 'package:spotify_newpipe/models/playlist.dart';
import 'package:spotify_newpipe/models/song.dart';
import 'package:spotify_newpipe/providers/player_provider.dart';
import 'package:spotify_newpipe/screens/app_lock_screen.dart';
import 'package:spotify_newpipe/screens/car_mode_screen.dart';
import 'package:spotify_newpipe/screens/equalizer_screen.dart';
import 'package:spotify_newpipe/screens/passkey_gate_screen.dart';
import 'package:spotify_newpipe/screens/playback_speed_sheet.dart';
import 'package:spotify_newpipe/screens/queue_discovery_screen.dart';
import 'package:spotify_newpipe/screens/sound_shaping_sheet.dart';
import 'package:spotify_newpipe/services/app_lock_service.dart';
import 'package:spotify_newpipe/services/audio_handler.dart';
import 'package:spotify_newpipe/services/catalog_service.dart';
import 'package:spotify_newpipe/services/cover_color_service.dart';
import 'package:spotify_newpipe/services/http_client_pool.dart';
import 'package:spotify_newpipe/services/lyrics_service.dart';
import 'package:spotify_newpipe/services/playlist_import_service.dart';
import 'package:spotify_newpipe/services/storage_service.dart';
import 'package:spotify_newpipe/services/widget_service.dart';
import 'package:spotify_newpipe/services/youtube_importer_service.dart';
import 'package:spotify_newpipe/theme/ember_theme.dart';
import 'package:spotify_newpipe/widgets/aesthetic_playlist_cover.dart';
import 'package:spotify_newpipe/widgets/ambient_glow.dart';
import 'package:spotify_newpipe/widgets/fluid_mesh_gradient.dart';
import 'package:spotify_newpipe/widgets/lyric_story_card.dart';
import 'package:spotify_newpipe/widgets/mini_player.dart';
import 'package:spotify_newpipe/widgets/music_detector_sheet.dart';
import 'package:spotify_newpipe/widgets/performance_hud_overlay.dart';
import 'package:spotify_newpipe/widgets/sine_qr_code_sheet.dart';
import 'package:spotify_newpipe/widgets/spectrum_bars.dart';
import 'package:spotify_newpipe/widgets/spotify_graph_equalizer.dart';
import 'package:spotify_newpipe/widgets/track_metadata_sheet.dart';
import 'package:spotify_newpipe/widgets/upi_donation_view.dart';
import 'package:spotify_newpipe/widgets/vinyl_disc.dart';

Future<PlayerProvider> _createTestPlayerProvider({
  SineThemePreset preset = SineThemePreset.blue,
  Color? customAccent,
  bool isOled = false,
  Song? activeSong,
  List<Song>? queue,
}) async {
  final seedSong = activeSong ??
      const Song(
        id: 'local_seed_1',
        title: 'Never Gonna Give You Up (Very Long Title To Verify Ellipsis & Zero Overflow)',
        artist: 'Rick Astley & The Orchestra Featuring Extra Long Subtitle',
        duration: Duration(minutes: 3, seconds: 33),
        artworkUrl: '',
        streamUrl: 'https://direct.example.com/track1.mp3',
      );
  final queueList = queue ??
      [
        seedSong,
        const Song(
          id: 'local_seed_2',
          title: 'Second Queue Item With Extended Title For Narrow Phone Viewport',
          artist: 'Wiz Khalifa',
          duration: Duration(minutes: 3, seconds: 50),
          artworkUrl: '',
          streamUrl: 'https://direct.example.com/track2.mp3',
        ),
      ];

  SharedPreferences.setMockInitialValues({});
  final storage = await StorageService.init();
  await storage.saveThemePreset(preset.name);
  if (customAccent != null) {
    await storage.saveCustomThemeColor(customAccent.toARGB32());
  }
  await storage.saveOledBlack(isOled);

  final handler = SineAudioHandler();
  final player = PlayerProvider(handler, storage);
  player.seedQueueForTest(queueList, currentIndex: 0);
  return player;
}

Future<void> _disposeAndDrainTimers(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 6));
}

Widget _wrapForResponsiveAudit({
  required PlayerProvider player,
  required Widget child,
  double textScale = 1.3,
}) {
  return ChangeNotifierProvider<PlayerProvider>.value(
    value: player,
    child: MaterialApp(
      theme: player.themeData,
      builder: (context, innerChild) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(textScale)),
          child: innerChild!,
        );
      },
      home: child,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  const widgetChannel = MethodChannel('com.taezeem.spotify_newpipe/widget');

  setUp(() {
    SineWidgetService.resetCache();
    SharedPreferences.setMockInitialValues({});
    AppLockService.finishTransientSystemFlow(grace: Duration.zero);
    HttpClientPool.setClientForTest(
      MockClient((request) async => http.Response('', 204)),
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(widgetChannel, (_) async => null);
  });

  tearDown(() {
    AppLockService.finishTransientSystemFlow(grace: Duration.zero);
    HttpClientPool.setClientForTest(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(widgetChannel, null);
  });

  group('v1.4.6 Release Artifacts & Version Consistency Suite', () {
    test('All version artifacts strictly match v1.4.6+46', () {
      expect(AppConstants.version, '1.4.6');
      expect(AppConstants.buildNumber, 46);
      expect(AppConstants.fullVersion, '1.4.6+46');
      expect(AppConstants.releaseTag, 'v1.4.6');

      expect(File('pubspec.yaml').readAsStringSync(), contains('version: 1.4.6+46'));
      expect(
        File('metadata/com.taezeem.spotify_newpipe.spotify_newpipe.yml').readAsStringSync(),
        allOf(contains('CurrentVersion: 1.4.6'), contains('CurrentVersionCode: 46')),
      );
      expect(File('scripts/fetch_cloud_release.py').readAsStringSync(), contains("'v1.4.6'"));
      expect(
        File('README.md').readAsStringSync(),
        allOf(contains('v1.4.6'), contains('Sine-v1.4.6.apk'), contains('Build%2046')),
      );
      expect(
        File('index.html').readAsStringSync(),
        allOf(contains('v1.4.6'), contains('Sine-v1.4.6.apk'), contains('Build 46')),
      );
    });
  });

  group('v1.4.6 Unified Single-Theme & Spotify-Level Consistency Suite', () {
    test('EmberColors.onAccent computes adaptive foreground contrast across all presets & custom colors', () {
      expect(EmberColors.onAccent(SineThemePreset.yellow.accentColor), EmberColors.obsidianBase);
      expect(EmberColors.onAccent(SineThemePreset.monochrome.accentColor), EmberColors.obsidianBase);
      expect(EmberColors.onAccent(const Color(0xFFFFFFFF)), EmberColors.obsidianBase);
      expect(EmberColors.onAccent(SineThemePreset.green.accentColor), EmberColors.obsidianBase);

      expect(EmberColors.onAccent(SineThemePreset.blue.accentColor), EmberColors.textPrimary);
      expect(EmberColors.onAccent(SineThemePreset.red.accentColor), EmberColors.textPrimary);
      expect(EmberColors.onAccent(SineThemePreset.purple.accentColor), EmberColors.textPrimary);
      expect(EmberColors.onAccent(const Color(0xFF1A237E)), EmberColors.textPrimary);
    });

    test('EmberTheme.buildTheme enforces unified Dialog/Sheet/SnackBar/Switch/OLED tokens for all 8 presets', () {
      for (final preset in SineThemePreset.values) {
        for (final isOled in const [false, true]) {
          final accent = preset == SineThemePreset.custom
              ? const Color(0xFFE91E63)
              : preset.accentColor;
          final theme = EmberTheme.buildTheme(
            accentColor: accent,
            isOledBlack: isOled,
            useGoogleFonts: false,
          );

          expect(theme.colorScheme.primary, accent);
          expect(theme.colorScheme.onPrimary, EmberColors.obsidianBase);
          expect(
            theme.scaffoldBackgroundColor,
            isOled ? EmberColors.pitchBlack : EmberColors.obsidianBase,
          );
          expect(theme.snackBarTheme.behavior, SnackBarBehavior.floating);
          expect(theme.snackBarTheme.backgroundColor, EmberColors.elevatedSurface(isOled));
          expect(theme.dialogTheme.backgroundColor, EmberColors.dialogSurface(isOled));
          expect(
            theme.bottomSheetTheme.backgroundColor,
            isOled ? EmberColors.pitchBlack : EmberColors.obsidianBase,
          );
          expect(
            theme.switchTheme.thumbColor?.resolve({WidgetState.selected}),
            EmberColors.onAccent(accent),
          );
          expect(
            theme.elevatedButtonTheme.style?.foregroundColor?.resolve({}),
            EmberColors.onAccent(accent),
          );
        }
      }
    });

    test('No lib/ file pairs non-uniform Border(top: ...) with BoxDecoration.borderRadius', () {
      final libDir = Directory('lib');
      final dartFiles = libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'));
      for (final f in dartFiles) {
        final content = f.readAsStringSync();
        expect(
          content.contains('Border(top:'),
          isFalse,
          reason: '${f.path} must use uniform Border.all instead of Border(top:) to avoid BoxDecoration assertion errors',
        );
      }
    });

    test('lib/main.dart syncs system chrome bar with active theme and preserves Selector isolation', () {
      final mainCode = File('lib/main.dart').readAsStringSync();
      expect(mainCode, contains('Selector<PlayerProvider, ThemeData>'));
      expect(mainCode, contains('AnnotatedRegion<SystemUiOverlayStyle>'));
      expect(mainCode, contains('systemNavigationBarColor: themeData.scaffoldBackgroundColor'));
    });

    test('OG MiniPlayer remains preserved with reactive button contrast and 120 FPS swipes', () {
      final miniCode = File('lib/widgets/mini_player.dart').readAsStringSync();
      expect(miniCode, contains('VinylDisc('));
      expect(miniCode, contains('EmberColors.surfaceContainerLow.withValues(alpha: 0.95)'));
      expect(miniCode, contains('EmberColors.onAccent(accentColor)'));
      expect(miniCode, contains('onHorizontalDragEnd'));
      expect(miniCode, contains('onVerticalDragEnd'));
    });
  });

  group('v1.4.6 Compact 360dp + 1.3x Font Scale Overflow & Multi-Preset Widget Audit', () {
    const testSong = Song(
      id: 'local_audit_1',
      title: 'Super Extended Orchestral Track Title To Stress Layout Fitting',
      artist: 'Very Long Featured Artist & Ensemble Collective',
      duration: Duration(minutes: 4, seconds: 12),
      artworkUrl: '',
      streamUrl: 'https://direct.example.com/audit.mp3',
    );

    final testPlaylist = Playlist(
      id: 'pl_v146',
      title: 'Late Night Synthwave & Audiophile Essentials Mix',
      description: 'Curated OLED Test Playlist',
      songs: const [testSong],
      createdAt: DateTime.utc(2026, 12, 2),
    );

    testWidgets('OG MiniPlayer & reusable painter widgets render cleanly at 360x640 (1.3x text)', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final player = await _createTestPlayerProvider(
        preset: SineThemePreset.green,
        isOled: true,
        activeSong: testSong,
      );

      await tester.pumpWidget(
        _wrapForResponsiveAudit(
          player: player,
          child: const Scaffold(
            body: Column(
              children: [
                VinylDisc(size: 42, isPlaying: false),
                SpectrumBars(isPlaying: false, barCount: 5),
                AmbientGlow(isPlaying: false, child: SizedBox(width: 48, height: 48)),
                AestheticPlaylistCover(coverUrl: 'aesthetic:cyber', size: 64),
                PerformanceHudOverlay(child: SizedBox(width: 100, height: 40)),
                MiniPlayer(),
              ],
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.takeException(), isNull);
      expect(find.byType(MiniPlayer), findsOneWidget);
      expect(find.byType(VinylDisc), findsNWidgets(2));
      expect(find.byType(SpectrumBars), findsOneWidget);
      await _disposeAndDrainTimers(tester);
    });

    testWidgets('SpotifyGraphEqualizer & EqualizerScreen render with zero RenderFlex overflow at 360dp', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final player = await _createTestPlayerProvider(
        preset: SineThemePreset.yellow,
        isOled: true,
      );

      await tester.pumpWidget(
        _wrapForResponsiveAudit(
          player: player,
          child: const EqualizerScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.takeException(), isNull);
      expect(find.byType(SpotifyGraphEqualizer), findsOneWidget);
      await _disposeAndDrainTimers(tester);
    });

    testWidgets('QueueDiscoveryScreen, PlaybackSpeedSheet & SoundShapingSheet render with zero overflow at 360dp', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final player = await _createTestPlayerProvider(
        preset: SineThemePreset.orange,
        isOled: false,
      );

      await tester.pumpWidget(
        _wrapForResponsiveAudit(
          player: player,
          child: const QueueDiscoveryScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _wrapForResponsiveAudit(
          player: player,
          child: const Scaffold(body: PlaybackSpeedSheet()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _wrapForResponsiveAudit(
          player: player,
          child: const Scaffold(body: SoundShapingSheet()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.takeException(), isNull);
      await _disposeAndDrainTimers(tester);
    });

    testWidgets('TrackMetadataSheet, SineQrCodeSheet, UpiDonationView, MusicDetectorSheet & LyricStoryCardSheet render cleanly at 360dp', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final player = await _createTestPlayerProvider(
        preset: SineThemePreset.purple,
        isOled: true,
        activeSong: testSong,
      );

      await tester.pumpWidget(
        _wrapForResponsiveAudit(
          player: player,
          child: const Scaffold(body: TrackMetadataSheet(song: testSong)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _wrapForResponsiveAudit(
          player: player,
          child: Scaffold(body: SingleChildScrollView(child: SineQrCodeSheet(playlist: testPlaylist))),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _wrapForResponsiveAudit(
          player: player,
          child: const Scaffold(body: UpiDonationView()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _wrapForResponsiveAudit(
          player: player,
          child: const Scaffold(body: MusicDetectorSheet()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _wrapForResponsiveAudit(
          player: player,
          child: const Scaffold(
            body: LyricStoryCardSheet(
              song: testSong,
              initialSelectedLines: [
                LyricLine(timestamp: Duration(seconds: 5), text: 'Waiting in a car'),
              ],
              allLyrics: [
                LyricLine(timestamp: Duration(seconds: 5), text: 'Waiting in a car'),
                LyricLine(timestamp: Duration(seconds: 10), text: 'Waiting for a ride in the dark'),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      await _disposeAndDrainTimers(tester);
    });

    testWidgets('CarModeScreen, AppLockScreen, PasskeyGateScreen & FluidMeshGradientBackground render cleanly with custom accent', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final player = await _createTestPlayerProvider(
        preset: SineThemePreset.custom,
        customAccent: const Color(0xFF00E5FF),
        isOled: true,
        activeSong: testSong,
      );

      await tester.pumpWidget(
        _wrapForResponsiveAudit(
          player: player,
          child: const CarModeScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _wrapForResponsiveAudit(
          player: player,
          child: const AppLockScreen(mode: AppLockMode.unlock),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _wrapForResponsiveAudit(
          player: player,
          child: const PasskeyGateScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _wrapForResponsiveAudit(
          player: player,
          child: const Scaffold(
            body: FluidMeshGradientBackground(
              isPlaying: true,
              palette: CoverPalette(
                dominant: Color(0xFF00E5FF),
                secondary: Color(0xFFD500F9),
                accent: Color(0xFFFF6D00),
                isExtracted: true,
              ),
              child: Center(child: Text('Fluid')),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      await _disposeAndDrainTimers(tester);
    });
  });

  group('v1.4.6 Metrolist Instant Playback & HTTP Pooling Suite', () {
    test('HttpClientPool reuses shared client and prewarmYouTube sends single HEAD generate_204', () async {
      int headCalls = 0;
      HttpClientPool.close();
      HttpClientPool.setClientForTest(
        MockClient((req) async {
          if (req.method == 'HEAD' && req.url.toString() == 'https://www.youtube.com/generate_204') {
            headCalls++;
          }
          return http.Response('', 204);
        }),
      );

      final c1 = HttpClientPool.client;
      final c2 = HttpClientPool.client;
      expect(identical(c1, c2), isTrue);

      await HttpClientPool.prewarmYouTube();
      await HttpClientPool.prewarmYouTube();
      expect(headCalls, 1);

      HttpClientPool.close();
    });

    test('YouTubeImporterService.parseDirectInnerTubeAudioFormats prioritizes Opus WebM -> AAC MP4 ahead of 360p video', () {
      final playerPayload = {
        'playabilityStatus': {'status': 'OK'},
        'streamingData': {
          'formats': [
            {
              'itag': 18,
              'mimeType': 'video/mp4; codecs="avc1.42001E, mp4a.40.2"',
              'bitrate': 500000,
              'url': 'https://rr1.googlevideo.com/videoplayback?itag=18',
            },
          ],
          'adaptiveFormats': [
            {
              'itag': 137,
              'mimeType': 'video/mp4; codecs="avc1.640028"',
              'bitrate': 2500000,
              'url': 'https://rr1.googlevideo.com/videoplayback?itag=137',
            },
            {
              'itag': 140,
              'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
              'bitrate': 129000,
              'url': 'https://rr1.googlevideo.com/videoplayback?itag=140',
            },
            {
              'itag': 250,
              'mimeType': 'audio/webm; codecs="opus"',
              'bitrate': 70000,
              'url': 'https://rr1.googlevideo.com/videoplayback?itag=250',
            },
            {
              'itag': 251,
              'mimeType': 'audio/webm; codecs="opus"',
              'bitrate': 160000,
              'url': 'https://rr1.googlevideo.com/videoplayback?itag=251',
            },
          ],
        },
      };

      final defaultUrls = YouTubeImporterService.parseDirectInnerTubeAudioFormats(playerPayload);
      expect(defaultUrls.length, 3);
      expect(defaultUrls[0], contains('itag=251'));
      expect(defaultUrls[1], contains('itag=140'));
      expect(defaultUrls[2], contains('itag=18'));

      final mp4FirstUrls = YouTubeImporterService.parseDirectInnerTubeAudioFormats(
        playerPayload,
        preferProgressiveMp4: true,
      );
      expect(mp4FirstUrls[0], contains('itag=140'));
      expect(mp4FirstUrls[1], contains('itag=18'));
      expect(mp4FirstUrls[2], contains('itag=251'));
    });

    test('YouTubeImporterService.getAudioStreamUrls resolves via Tier 0 direct InnerTube POST without cipher overhead', () async {
      int playerPostCount = 0;
      HttpClientPool.setClientForTest(
        MockClient((req) async {
          if (req.method == 'POST' && req.url.path.contains('/youtubei/v1/player')) {
            playerPostCount++;
            return http.Response(
              jsonEncode({
                'playabilityStatus': {'status': 'OK'},
                'streamingData': {
                  'adaptiveFormats': [
                    {
                      'itag': 251,
                      'mimeType': 'audio/webm; codecs="opus"',
                      'bitrate': 160000,
                      'url': 'https://fast-tier0.example.com/opus251',
                    },
                    {
                      'itag': 140,
                      'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                      'bitrate': 129000,
                      'url': 'https://fast-tier0.example.com/aac140',
                    },
                  ],
                },
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('', 404);
        }),
      );

      final urls = await YouTubeImporterService.getAudioStreamUrls('mockFast001');
      expect(playerPostCount, 1);
      expect(urls.first, 'https://fast-tier0.example.com/opus251');
      expect(urls, contains('https://fast-tier0.example.com/aac140'));
    });

    test('parseDirectInnerTubeAudioFormats rejects non-playable payloads and skips ciphered streams cleanly', () {
      final unplayable = {
        'playabilityStatus': {'status': 'LOGIN_REQUIRED'},
        'streamingData': {
          'adaptiveFormats': [
            {
              'itag': 251,
              'mimeType': 'audio/webm',
              'bitrate': 160000,
              'url': 'https://example.com/should-not-emit',
            }
          ],
        },
      };
      expect(YouTubeImporterService.parseDirectInnerTubeAudioFormats(unplayable), isEmpty);

      final mixedCiphered = {
        'playabilityStatus': {'status': 'OK'},
        'streamingData': {
          'adaptiveFormats': [
            {
              'itag': 251,
              'mimeType': 'audio/webm',
              'bitrate': 160000,
              'signatureCipher': 's=abc&url=https://ciphered.example.com',
            },
            {
              'itag': 140,
              'mimeType': 'audio/mp4',
              'bitrate': 129000,
              'url': 'https://direct.example.com/itag140',
            },
          ],
        },
      };
      final urls = YouTubeImporterService.parseDirectInnerTubeAudioFormats(mixedCiphered);
      expect(urls, ['https://direct.example.com/itag140']);
    });

    test('SineAudioHandler enforces 400ms playback buffer & non-blocking DSP restore + deferred SponsorBlock', () {
      final audioHandlerCode = File('lib/services/audio_handler.dart').readAsStringSync();
      expect(audioHandlerCode, contains('bufferForPlaybackDuration: Duration(milliseconds: 400)'));
      expect(audioHandlerCode, contains('bufferForPlaybackAfterRebufferDuration: Duration(milliseconds: 1200)'));
      expect(audioHandlerCode, contains('unawaited(_restorePlaybackParameters(forceRebindEq: false))'));
      expect(audioHandlerCode, contains('handleInterruptions: false'));
      expect(audioHandlerCode, contains('Future.delayed(const Duration(milliseconds: 650)'));
    });
  });

  group('v1.4.6 Full Feature & Core Bug-Fix Regression Suite', () {
    test('AppLockService transient OS flow suppression and <2s dwell handling prevent spurious lockouts', () {
      AppLockService.finishTransientSystemFlow(grace: Duration.zero);
      AppLockService.markAppPaused();
      expect(
        AppLockService.consumeShouldRelockOnResume(minBackgroundDuration: Duration.zero),
        isTrue,
      );

      AppLockService.markAppPaused();
      expect(
        AppLockService.consumeShouldRelockOnResume(
          minBackgroundDuration: const Duration(seconds: 10),
        ),
        isFalse,
      );

      AppLockService.suppressNextLifecycleLock(window: const Duration(seconds: 30));
      AppLockService.markAppPaused();
      expect(
        AppLockService.consumeShouldRelockOnResume(minBackgroundDuration: Duration.zero),
        isFalse,
      );
    });

    test('PlaylistImportService.decodeHtmlEntities decodes named, decimal & hex HTML entities cleanly', () {
      expect(
        PlaylistImportService.decodeHtmlEntities('Tom &amp; Jerry&#39;s &#x27;Mix&#x27; &quot;2026&quot;'),
        "Tom & Jerry's 'Mix' \"2026\"",
      );
      expect(
        PlaylistImportService.decodeHtmlEntities('Can&#8217;t Stop \u0026amp; Won&apos;t Stop&nbsp;'),
        "Can’t Stop & Won't Stop",
      );
      expect(
        PlaylistImportService.decodeHtmlEntities('Track &#x2019; Remix &lt;Live&gt;'),
        'Track ’ Remix <Live>',
      );
    });

    test('Android 10+ Scoped Storage & non-intrusive DownloadService startup sync', () {
      final mainActivityKt = File(
        'android/app/src/main/kotlin/com/taezeem/spotify_newpipe/spotify_newpipe/MainActivity.kt',
      ).readAsStringSync();
      expect(mainActivityKt, contains('saveMediaToPublicCollection'));
      expect(mainActivityKt, contains('scanMediaFile'));
      expect(mainActivityKt, contains('MediaStore.Audio.Media'));

      final downloadCode = File('lib/services/download_service.dart').readAsStringSync();
      expect(downloadCode, contains('bool requestPermission = true'));
      expect(downloadCode, contains('requestPermission: false'));
      expect(downloadCode, isNot(contains('Permission.manageExternalStorage.request()')));

      final localMusicCode = File('lib/services/local_music_service.dart').readAsStringSync();
      expect(localMusicCode, contains('static String _canonicalPath'));
      expect(localMusicCode, contains("norm.startsWith('/sdcard/')"));
      expect(localMusicCode, contains("norm.substring('/sdcard/'.length)"));
    });

    test('StorageService settings + theme + OLED + EQ band gains full roundtrip', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.init();

      await storage.saveThemePreset('green');
      await storage.saveCustomThemeColor(0xFFE91E63);
      await storage.saveOledBlack(true);
      await storage.saveBandGains({0: 4.5, 1: 2.0, 2: -1.5, 3: 0.0, 4: 3.0, 5: 5.5});

      final exportedSettings = storage.exportSettingsJson();
      expect(StorageService.detectJsonFormat(exportedSettings), 'SINE_SETTINGS');

      final settingsMap = jsonDecode(exportedSettings) as Map<String, dynamic>;
      expect(settingsMap['format'], 'SINE_SETTINGS');
      final ok = await storage.importSettingsJson(exportedSettings);
      expect(ok, isTrue);
      expect(storage.loadThemePreset(), 'green');
      expect(storage.loadOledBlack(), isTrue);
      expect(storage.loadBandGains()[5], 5.5);
    });

    test('PlayerProvider queue mutations, equalizer bands & reactive theme state update consistently', () async {
      final player = await _createTestPlayerProvider();
      expect(player.queue.length, 2);
      expect(player.currentSong?.id, 'local_seed_1');

      player.reorderQueue(0, 2);
      expect(player.queue[1].id, 'local_seed_1');
      expect(player.currentIndex, 1);

      await player.setThemePreset(SineThemePreset.yellow);
      await player.setOledBlack(true);
      expect(player.themeData.colorScheme.primary, SineThemePreset.yellow.accentColor);
      expect(player.themeData.scaffoldBackgroundColor, EmberColors.pitchBlack);
      expect(EmberColors.currentPrimary, SineThemePreset.yellow.accentColor);

      await player.setEqualizerEnabled(true);
      await player.setBandGain(2, 6.0);
      expect(player.eqEnabled, isTrue);
      expect(player.bandGains[2], 6.0);

      await player.setPitchSemitones(2);
      await player.setSpeed(1.25);
      await player.setVolumeNormalizationEnabled(true);
      expect(player.pitchSemitones, 2);
      expect(player.speed, 1.25);
      expect(player.isLoudnessNormalizationEnabled, isTrue);
    });

    test('PlayerProvider category & search guards + CatalogService normalization', () {
      final providerCode = File('lib/providers/player_provider.dart').readAsStringSync();
      expect(providerCode, contains('_homeCategoryRequestId'));
      expect(providerCode, contains('_searchRequestId'));
      expect(providerCode, contains('unawaited(HttpClientPool.prewarmYouTube())'));

      expect(CatalogService.normalizeCategoryKey('Top Hits'), 'top_hits');
      expect(CatalogService.normalizeCategoryKey('Electronic'), 'electronic');
    });
  });
}
