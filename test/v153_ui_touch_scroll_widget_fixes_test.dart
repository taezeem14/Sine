import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:spotify_newpipe/constants/app_constants.dart';
import 'package:spotify_newpipe/models/playlist.dart';
import 'package:spotify_newpipe/models/song.dart';
import 'package:spotify_newpipe/providers/player_provider.dart';
import 'package:spotify_newpipe/screens/app_lock_screen.dart';
import 'package:spotify_newpipe/screens/car_mode_screen.dart';
import 'package:spotify_newpipe/screens/lyrics_sheet.dart';
import 'package:spotify_newpipe/screens/now_playing_screen.dart';
import 'package:spotify_newpipe/screens/playlist_detail_sheet.dart';
import 'package:spotify_newpipe/screens/sound_shaping_sheet.dart';
import 'package:spotify_newpipe/services/audio_handler.dart';
import 'package:spotify_newpipe/services/performance_service.dart';
import 'package:spotify_newpipe/services/storage_service.dart';
import 'package:spotify_newpipe/widgets/bouncy_tap.dart';
import 'package:spotify_newpipe/widgets/mini_player.dart';
import 'package:spotify_newpipe/widgets/performance_hud_overlay.dart';
import 'package:spotify_newpipe/widgets/sine_qr_code_sheet.dart';
import 'package:spotify_newpipe/widgets/sine_toast.dart';
import 'package:spotify_newpipe/widgets/smooth_animations.dart';
import 'package:spotify_newpipe/widgets/spotify_graph_equalizer.dart';

void _mockChannels() {
  const dspChannel = MethodChannel('com.taezeem.spotify_newpipe/dsp');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(dspChannel, (_) async => null);
}

Future<PlayerProvider> _createTestPlayer({
  List<Song> queue = const [],
  int currentIndex = -1,
}) async {
  SharedPreferences.setMockInitialValues({});
  _mockChannels();
  final storage = await StorageService.init();
  final handler = SineAudioHandler();
  final player = PlayerProvider(handler, storage);
  if (queue.isNotEmpty) {
    player.seedQueueForTest(queue, currentIndex: currentIndex);
  }
  return player;
}

Future<void> _disposePlayer(WidgetTester tester, PlayerProvider player) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 50));
  player.dispose();
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _pumpNoErrors(WidgetTester tester, Widget widget) async {
  final List<FlutterErrorDetails> errors = [];
  final prev = FlutterError.onError;
  FlutterError.onError = (details) => errors.add(details);
  try {
    await tester.pumpWidget(widget);
    await tester.pump(const Duration(milliseconds: 50));
  } finally {
    FlutterError.onError = prev;
  }
  for (final err in errors) {
    fail('Unexpected FlutterError: ${err.exceptionAsString()}');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('v1.5.3 Accidental Touch, Scrolling & Widget Bug Fixes', () {
    const sampleSong = Song(
      id: 'song_ui_1',
      title: 'Midnight Signal Test Track',
      artist: 'Sine Verification',
      duration: Duration(minutes: 3, seconds: 20),
      artworkUrl: '',
      streamUrl: 'file:///tmp/sine_ui_1.m4a',
    );

    const sampleSong2 = Song(
      id: 'song_ui_2',
      title: 'Submerged Resonance Second Track',
      artist: 'Sine Verification',
      duration: Duration(minutes: 4, seconds: 5),
      artworkUrl: '',
      streamUrl: 'file:///tmp/sine_ui_2.m4a',
    );

    testWidgets('SpotifyGraphEqualizer vertical drag adjusts band without dismissing SoundShapingSheet or scrolling', (tester) async {
      final player = await _createTestPlayer(queue: const [sampleSong], currentIndex: 0);
      expect(player.eqPreset, 'Flat');

      await tester.pumpWidget(
        ChangeNotifierProvider<PlayerProvider>.value(
          value: player,
          child: MaterialApp(
            theme: player.themeData,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => SoundShapingSheet.show(context),
                    child: const Text('Open Sound'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Sound'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.byType(SoundShapingSheet), findsOneWidget);

      final eqFinder = find.byType(SpotifyGraphEqualizer);
      expect(eqFinder, findsOneWidget);
      final graphFinder = find.descendant(
        of: eqFinder,
        matching: find.byType(CustomPaint),
      ).first;
      await tester.ensureVisible(graphFinder);
      await tester.pump();

      // Horizontal graze/scroll cancel inside graph should not corrupt preset
      final center = tester.getCenter(graphFinder);
      final topLeftBand = Offset(center.dx - 110, center.dy - 20);
      await tester.dragFrom(topLeftBand, const Offset(45, 0));
      await tester.pump();
      expect(player.eqPreset, 'Flat');

      // Vertical downward drag inside EQ graph adjusts gain cleanly without dismissing sheet
      await tester.dragFrom(Offset(center.dx - 100, center.dy - 40), const Offset(0, 75));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(SoundShapingSheet), findsOneWidget);
      expect(player.eqPreset, 'Custom');

      await _disposePlayer(tester, player);
    });

    testWidgets('MiniPlayer absorbs long-press on Play button and ignores outer margin taps', (tester) async {
      final player = await _createTestPlayer(queue: const [sampleSong], currentIndex: 0);
      expect(player.currentSong, isNotNull);

      await tester.pumpWidget(
        ChangeNotifierProvider<PlayerProvider>.value(
          value: player,
          child: MaterialApp(
            theme: player.themeData,
            home: const Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: MiniPlayer(),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // Tap outer left margin of MiniPlayer (outside rounded card) -> must NOT open NowPlayingScreen
      final miniRect = tester.getRect(find.byType(MiniPlayer));
      await tester.tapAt(Offset(miniRect.left + 4, miniRect.top + 4));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(NowPlayingScreen), findsNothing);
      expect(player.currentSong, isNotNull);

      // Long press over favorite/play area must NOT stop playback
      final favBtn = find.byType(IconButton).first;
      await tester.longPress(favBtn);
      await tester.pump(const Duration(milliseconds: 250));
      expect(player.currentSong, isNotNull);

      await _disposePlayer(tester, player);
    });

    testWidgets('BouncyTap, SineEntrance & AnimatedIndexedStack clean up timers and animations on unmount', (tester) async {
      bool tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const AnimatedIndexedStack(
                  index: 0,
                  children: [Text('Tab 0'), Text('Tab 1')],
                ),
                SineEntrance(
                  delay: Duration.zero,
                  offsetY: 0,
                  child: BouncyTap(
                    onTap: () => tapped = true,
                    child: const Text('Tap Me'),
                  ),
                ),
                const SineEntrance(
                  delay: Duration(milliseconds: 300),
                  child: Text('Delayed Entry'),
                ),
              ],
            ),
          ),
        ),
      );

      // Settle initial zero-delay entrance, tap BouncyTap while delayed child's timer is pending
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('Tap Me'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tapped, isTrue);

      // Unmount while the delayed SineEntrance timer is still pending -> must cancel cleanly
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('SineToast dismisses & disposes OverlayEntry cleanly across rapid consecutive shows', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  SineToast.show(context, message: 'First toast', duration: const Duration(seconds: 2));
                  SineToast.show(context, message: 'Second toast', duration: const Duration(seconds: 2));
                },
                child: const Text('Trigger Toasts'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Trigger Toasts'));
      await tester.pump();
      expect(find.text('Second toast'), findsOneWidget);
      expect(find.text('First toast'), findsNothing);

      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Second toast'), findsNothing);
    });

    testWidgets('PerformanceHudOverlay inherits TextDecoration.none above MaterialApp', (tester) async {
      PerformanceService.instance.isHudVisibleNotifier.value = true;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => PerformanceHudOverlay(child: child ?? const SizedBox.shrink()),
          home: const Scaffold(body: Text('Home')),
        ),
      );
      await tester.pump();

      final hudText = tester.widget<Text>(find.textContaining('FPS'));
      expect(hudText.style?.decoration, TextDecoration.none);

      PerformanceService.instance.isHudVisibleNotifier.value = false;
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('NowPlayingScreen resets scrubbing state if unmounted mid-drag', (tester) async {
      final player = await _createTestPlayer(queue: const [sampleSong], currentIndex: 0);

      await tester.pumpWidget(
        ChangeNotifierProvider<PlayerProvider>.value(
          value: player,
          child: MaterialApp(
            theme: player.themeData,
            home: const NowPlayingScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      final sliderFinder = find.byType(Slider);
      expect(sliderFinder, findsOneWidget);
      final sliderCenter = tester.getCenter(sliderFinder);
      final gesture = await tester.startGesture(sliderCenter);
      await tester.pump(const Duration(milliseconds: 150));
      expect(player.isScrubbing, isTrue);

      // Unmount NowPlayingScreen while finger is still holding the slider
      await _disposePlayer(tester, player);
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 100));

      expect(player.isScrubbing, isFalse);
    });

    testWidgets('PlaylistDetailSheet Dismissible swipe removes track synchronously without framework crash', (tester) async {
      final player = await _createTestPlayer(queue: const [sampleSong, sampleSong2], currentIndex: 0);
      final playlist = Playlist(
        id: 'pl_dismiss_test',
        title: 'Dismiss Test',
        songs: const [sampleSong, sampleSong2],
        createdAt: DateTime.utc(2026, 12, 12),
      );
      await player.savePlaylist(playlist);

      await tester.pumpWidget(
        ChangeNotifierProvider<PlayerProvider>.value(
          value: player,
          child: MaterialApp(
            theme: player.themeData,
            home: Scaffold(
              body: PlaylistDetailSheet(playlist: playlist),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Midnight Signal Test Track'), findsOneWidget);
      await tester.drag(find.text('Midnight Signal Test Track'), const Offset(-500, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Midnight Signal Test Track'), findsNothing);
      expect(find.text('Submerged Resonance Second Track'), findsOneWidget);
      expect(player.playlists.firstWhere((p) => p.id == 'pl_dismiss_test').songs.length, 1);

      await tester.pump(const Duration(seconds: 4));
      await _disposePlayer(tester, player);
    });

    testWidgets('LyricsSheet displays passed song explicitly even when another song is playing', (tester) async {
      final player = await _createTestPlayer(queue: const [sampleSong], currentIndex: 0);

      await tester.pumpWidget(
        ChangeNotifierProvider<PlayerProvider>.value(
          value: player,
          child: MaterialApp(
            theme: player.themeData,
            home: const Scaffold(
              body: LyricsSheet(song: sampleSong2),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.textContaining('Submerged Resonance Second Track'), findsOneWidget);
      expect(find.text('No song playing'), findsNothing);

      await _disposePlayer(tester, player);
    });

    testWidgets('CarModeScreen & AppLockScreen(changeOld) fit compact landscape without overflow or trap', (tester) async {
      final player = await _createTestPlayer(queue: const [sampleSong], currentIndex: 0);

      await _pumpNoErrors(
        tester,
        MediaQuery(
          data: const MediaQueryData(size: Size(560, 320)),
          child: ChangeNotifierProvider<PlayerProvider>.value(
            value: player,
            child: MaterialApp(
              theme: player.themeData,
              home: const CarModeScreen(),
            ),
          ),
        ),
      );

      await _pumpNoErrors(
        tester,
        MediaQuery(
          data: const MediaQueryData(size: Size(300, 340)),
          child: ChangeNotifierProvider<PlayerProvider>.value(
            value: player,
            child: MaterialApp(
              theme: player.themeData,
              home: const AppLockScreen(mode: AppLockMode.changeOld),
            ),
          ),
        ),
      );
      expect(find.text('Cancel'), findsOneWidget);
      final popScope = tester.widget<PopScope>(find.byType(PopScope));
      expect(popScope.canPop, isTrue);

      await _disposePlayer(tester, player);
    });

    testWidgets('SineQrCodeSheet caps oversized 25-track playlist payload within QR capacity & renders', (tester) async {
      final player = await _createTestPlayer();
      final longSongs = List<Song>.generate(
        25,
        (i) => Song(
          id: 'yt_abcdefghij$i',
          title: 'Very Long Song Title Number $i Featuring Multiple Featured Guest Artists For Overflow Testing',
          artist: 'Very Long Orchestra And Ensemble Artist Name $i',
          duration: const Duration(minutes: 3),
          artworkUrl: '',
          streamUrl: '',
        ),
      );
      final pl = Playlist(
        id: 'pl_qr_cap',
        title: 'Large QR Playlist',
        songs: longSongs,
        createdAt: DateTime.utc(2026, 12, 12),
      );

      await _pumpNoErrors(
        tester,
        ChangeNotifierProvider<PlayerProvider>.value(
          value: player,
          child: MaterialApp(
            theme: player.themeData,
            home: Scaffold(body: SineQrCodeSheet(playlist: pl)),
          ),
        ),
      );
      expect(find.text('QR too large — copy link below'), findsNothing);
      await _disposePlayer(tester, player);
    });

    test('Structural regression guards for shell, home pagination & source-level touch fixes', () {
      final shellSrc = File('lib/screens/pulsepipe_shell_screen.dart').readAsStringSync();
      expect(shellSrc, contains('resizeToAvoidBottomInset: false'));
      expect(shellSrc, contains('FocusManager.instance.primaryFocus?.unfocus()'));

      final homeSrc = File('lib/screens/tabs/pulsepipe_home_tab.dart').readAsStringSync();
      expect(homeSrc, contains('notification.depth == 0'));
      expect(homeSrc, contains('notification.metrics.axis == Axis.vertical'));

      final passkeySrc = File('lib/screens/passkey_gate_screen.dart').readAsStringSync();
      expect(passkeySrc, contains('if (_loading) return;'));

      expect(AppConstants.version, '1.5.3');
      expect(AppConstants.buildNumber, 54);
    });
  });
}
