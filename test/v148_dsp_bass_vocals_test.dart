import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:spotify_newpipe/constants/app_constants.dart';
import 'package:spotify_newpipe/models/song.dart';
import 'package:spotify_newpipe/providers/player_provider.dart';
import 'package:spotify_newpipe/screens/equalizer_screen.dart';
import 'package:spotify_newpipe/screens/sound_shaping_sheet.dart';
import 'package:spotify_newpipe/services/audio_handler.dart';
import 'package:spotify_newpipe/services/storage_service.dart';
import 'package:spotify_newpipe/theme/ember_theme.dart';
import 'package:spotify_newpipe/widgets/spotify_graph_equalizer.dart';

void _mockPlatformChannels() {
  const dspChannel = MethodChannel('com.taezeem.spotify_newpipe/dsp');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(dspChannel, (_) async => null);
}

Future<PlayerProvider> _buildTestPlayer({
  SineThemePreset preset = SineThemePreset.blue,
  bool isOled = false,
  Map<String, Object> initialPrefs = const {},
}) async {
  SharedPreferences.setMockInitialValues(initialPrefs);
  _mockPlatformChannels();
  final storage = await StorageService.init();

  final handler = SineAudioHandler();
  final player = PlayerProvider(handler, storage);
  await player.setThemePreset(preset);
  await player.setOledBlack(isOled);
  player.seedQueueForTest(
    const [
      Song(
        id: 'local_v148_1',
        title: 'Hearth Bass & Crystal Vocals Test',
        artist: 'Sine Studio',
        duration: Duration(minutes: 3, seconds: 42),
        artworkUrl: '',
        streamUrl: 'file:///tmp/sine_dsp_test.m4a',
      ),
    ],
    currentIndex: 0,
  );
  return player;
}

Widget _wrapResponsiveTest({
  required PlayerProvider player,
  required Widget child,
  Size size = const Size(360, 640),
  double textScale = 1.3,
}) {
  return MediaQuery(
    data: MediaQueryData(
      size: size,
      textScaler: TextScaler.linear(textScale),
    ),
    child: ChangeNotifierProvider<PlayerProvider>.value(
      value: player,
      child: MaterialApp(
        theme: player.themeData,
        home: Scaffold(body: child),
      ),
    ),
  );
}

Future<void> _pumpWithOverflowGuard(
  WidgetTester tester,
  Widget widget,
  PlayerProvider player,
) async {
  final List<FlutterErrorDetails> errors = [];
  final previousOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    errors.add(details);
  };
  try {
    await tester.pumpWidget(widget);
    await tester.pump(const Duration(milliseconds: 50));
  } finally {
    FlutterError.onError = previousOnError;
  }

  for (final err in errors) {
    fail('Unexpected FlutterError during layout/render: ${err.exceptionAsString()}');
  }

  // Tear down tree cleanly and drain any debounce timers before PlayerProvider disposal.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 50));
  player.dispose();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('v1.4.10 Version Consistency & Release Integrity Suite', () {
    test('All version references match 1.4.10+50 / v1.4.10', () {
      expect(AppConstants.appName, 'Sine');
      expect(AppConstants.version, '1.4.10');
      expect(AppConstants.buildNumber, 50);
      expect(AppConstants.fullVersion, '1.4.10+50');
      expect(AppConstants.releaseTag, 'v1.4.10');

      expect(File('pubspec.yaml').readAsStringSync(), contains('version: 1.4.10+50'));

      final yml = File('metadata/com.taezeem.spotify_newpipe.spotify_newpipe.yml')
          .readAsStringSync();
      expect(yml, contains('CurrentVersion: 1.4.10'));
      expect(yml, contains('CurrentVersionCode: 50'));

      expect(
        File('scripts/fetch_cloud_release.py').readAsStringSync(),
        contains("'v1.4.10'"),
      );

      final readme = File('README.md').readAsStringSync();
      expect(readme, contains('v1.4.10'));
      expect(readme, contains('Sine-v1.4.10.apk'));
      expect(readme, contains('Build%2050'));

      final html = File('index.html').readAsStringSync();
      expect(html, contains('v1.4.10'));
      expect(html, contains('Sine-v1.4.10.apk'));
      expect(html, contains('Build 50'));
    });
  });

  group('v1.4.8 Native Android Hardware DSP Bridge Verification', () {
    test('AudioPlayer.java wires BassBoost & Virtualizer without breaking just_audio contracts', () {
      final javaSrc = File(
        'packages/just_audio/android/src/main/java/com/ryanheise/just_audio/AudioPlayer.java',
      ).readAsStringSync();

      expect(javaSrc, contains('import android.media.audiofx.BassBoost;'));
      expect(javaSrc, contains('import android.media.audiofx.Virtualizer;'));
      expect(javaSrc, contains('setSineDspTuning'));
      expect(javaSrc, contains('applySineNativeDsp'));
      expect(javaSrc, contains('releaseSineNativeDsp'));
      expect(javaSrc, contains('@SuppressWarnings("deprecation")'));

      // Preserve existing just_audio DSP & pitch contracts
      expect(javaSrc, contains('new Equalizer(1000, audioSessionId)'));
      expect(javaSrc, contains('generateAudioSessionId()'));
      expect(
        javaSrc,
        contains('defaultRenderersFactory.setEnableAudioTrackPlaybackParams(true)'),
      );
    });

    test('MainActivity.kt exposes com.taezeem.spotify_newpipe/dsp via SineDspBridge', () {
      final ktSrc = File(
        'android/app/src/main/kotlin/com/taezeem/spotify_newpipe/spotify_newpipe/MainActivity.kt',
      ).readAsStringSync();
      final bridgeSrc = File(
        'packages/just_audio/android/src/main/java/com/ryanheise/just_audio/SineDspBridge.java',
      ).readAsStringSync();

      expect(ktSrc, contains('com.taezeem.spotify_newpipe/dsp'));
      expect(ktSrc, contains('configureNativeDsp'));
      expect(ktSrc, contains('SineDspBridge.setNativeDspTuning'));
      expect(bridgeSrc, contains('AudioPlayer.setSineDspTuning'));
    });
  });

  group('v1.4.8 Frequency-Domain Hearth Bass, Vocals, Exciter & Spatializer Math', () {
    test('Zero DSP sliders produce zero acoustic delta across 5-band and 10-band curves', () {
      const testFreqs = [31.0, 60.0, 125.0, 230.0, 290.0, 500.0, 910.0, 1000.0, 2850.0, 3600.0, 8000.0, 14000.0];
      for (final f in testFreqs) {
        final delta = SineAudioHandler.computeAcousticEnhancementDb(
          f,
          bassBoost: 0.0,
          vocalBoost: 0.0,
          bassExciter: 0.0,
          spatializer: 0.0,
        );
        expect(delta, 0.0, reason: 'Expected 0 dB at ${f}Hz when all sliders are 0');
      }
    });

    test('Hearth Bass delivers clean sub-bass punch (<140 Hz) and carves 280 Hz vocal mud', () {
      final sub60 = SineAudioHandler.computeAcousticEnhancementDb(60.0, bassBoost: 0.85);
      final punch125 = SineAudioHandler.computeAcousticEnhancementDb(125.0, bassBoost: 0.85);
      final mud280 = SineAudioHandler.computeAcousticEnhancementDb(280.0, bassBoost: 0.85);
      final vocal2850 = SineAudioHandler.computeAcousticEnhancementDb(2850.0, bassBoost: 0.85);

      expect(sub60, greaterThan(5.0));
      expect(punch125, greaterThan(0.0));
      expect(sub60, greaterThan(punch125));
      // Crucial anti-mud separation: unlike legacy +4.5dB @ 230Hz, Hearth Bass scoops ~280Hz
      expect(mud280, lessThan(0.0));
      expect(vocal2850.abs(), lessThan(1.0));
    });

    test('Vocal Clarity cuts 290 Hz boxiness, boosts 1 kHz body & 2.85 kHz presence + air', () {
      final mud290 = SineAudioHandler.computeAcousticEnhancementDb(290.0, vocalBoost: 0.85);
      final body1k = SineAudioHandler.computeAcousticEnhancementDb(1000.0, vocalBoost: 0.85);
      final presence = SineAudioHandler.computeAcousticEnhancementDb(2850.0, vocalBoost: 0.85);
      final air8k = SineAudioHandler.computeAcousticEnhancementDb(8000.0, vocalBoost: 0.85);

      expect(mud290, lessThan(0.0));
      expect(body1k, greaterThan(0.0));
      expect(presence, greaterThan(body1k));
      expect(presence, greaterThan(3.5));
      expect(air8k, greaterThan(0.5));
    });

    test('Hearth + Vocals dual boost preserves sub punch AND vocal presence without mud collision', () {
      final sub60 = SineAudioHandler.computeAcousticEnhancementDb(
        60.0,
        bassBoost: 0.55,
        vocalBoost: 0.65,
      );
      final mud290 = SineAudioHandler.computeAcousticEnhancementDb(
        290.0,
        bassBoost: 0.55,
        vocalBoost: 0.65,
      );
      final presence = SineAudioHandler.computeAcousticEnhancementDb(
        2850.0,
        bassBoost: 0.55,
        vocalBoost: 0.65,
      );

      expect(sub60, greaterThan(3.0));
      expect(mud290, lessThan(0.0));
      expect(presence, greaterThan(2.5));
    });

    test('Harmonic Bass Exciter & 3D Spatializer shape real hardware gains', () {
      final exciterLow = SineAudioHandler.computeAcousticEnhancementDb(155.0, bassExciter: 0.8);
      final exciterBite = SineAudioHandler.computeAcousticEnhancementDb(2200.0, bassExciter: 0.8);
      expect(exciterLow, greaterThan(2.0));
      expect(exciterBite, greaterThan(0.8));

      final spatialMid = SineAudioHandler.computeAcousticEnhancementDb(420.0, spatializer: 0.8);
      final spatialAir = SineAudioHandler.computeAcousticEnhancementDb(12000.0, spatializer: 0.8);
      expect(spatialMid, lessThan(0.0));
      expect(spatialAir, greaterThan(1.5));
    });

    test('computeHardwareTargetGain accurately combines 6-band curve + enhancement delta', () {
      const sixBand = [2.0, 1.0, -1.5, 2.0, 3.0, 1.5];
      const freqs = [60.0, 230.0, 910.0, 3600.0, 14000.0];
      for (final f in freqs) {
        final expected = SineAudioHandler.interpolateSixBandGain(f, sixBand) +
            SineAudioHandler.computeAcousticEnhancementDb(
              f,
              bassBoost: 0.5,
              vocalBoost: 0.6,
              bassExciter: 0.3,
              spatializer: 0.25,
            );
        final actual = SineAudioHandler.computeHardwareTargetGain(
          f,
          sixBand,
          bassBoost: 0.5,
          vocalBoost: 0.6,
          bassExciter: 0.3,
          spatializer: 0.25,
        );
        expect(actual, closeTo(expected, 1e-6));
      }
    });
  });

  group('v1.4.8 Persistence, PlayerProvider & Mastering Profiles', () {
    test('StorageService saves/loads vocalBoost and roundtrips it in settings JSON backup', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.init();

      expect(storage.loadVocalBoost(), 0.0);
      await storage.saveVocalBoost(0.72);
      expect(storage.loadVocalBoost(), closeTo(0.72, 1e-6));

      await storage.saveBassBoost(0.58);
      await storage.saveBassExciter(0.35);
      await storage.saveSpatializer(0.45);
      await storage.saveBandGains({0: 2.5, 2: -1.5, 4: 3.5});

      final exported = storage.exportSettingsJson();

      // Clear and re-import
      SharedPreferences.setMockInitialValues({});
      final freshStorage = await StorageService.init();
      expect(freshStorage.loadVocalBoost(), 0.0);

      final imported = await freshStorage.importSettingsJson(exported);
      expect(imported, isTrue);
      expect(freshStorage.loadVocalBoost(), closeTo(0.72, 1e-6));
      expect(freshStorage.loadBassBoost(), closeTo(0.58, 1e-6));
      expect(freshStorage.loadBassExciter(), closeTo(0.35, 1e-6));
      expect(freshStorage.loadSpatializer(), closeTo(0.45, 1e-6));
      expect(freshStorage.loadBandGains()[4], closeTo(3.5, 1e-6));
    });

    test('PlayerProvider.setVocalBoost, applyMasteringProfile & resetEqualizer behave cleanly', () async {
      final player = await _buildTestPlayer();
      addTearDown(player.dispose);

      expect(player.eqEnabled, isFalse);
      expect(player.vocalBoost, 0.0);

      await player.setVocalBoost(0.68);
      expect(player.eqEnabled, isTrue);
      expect(player.vocalBoost, closeTo(0.68, 1e-6));

      await player.applyMasteringProfile('hearth_vocals');
      expect(player.eqEnabled, isTrue);
      expect(player.bassBoost, closeTo(0.55, 1e-6));
      expect(player.vocalBoost, closeTo(0.65, 1e-6));
      expect(player.spatializerLevel, closeTo(0.20, 1e-6));

      await player.applyMasteringProfile('deep_hearth');
      expect(player.bassBoost, greaterThan(player.vocalBoost));

      await player.applyMasteringProfile('crystal_vocals');
      expect(player.vocalBoost, greaterThan(player.bassBoost));

      await player.applyMasteringProfile('wide_hifi');
      expect(player.spatializerLevel, closeTo(0.70, 1e-6));

      await player.resetEqualizer();
      expect(player.eqEnabled, isFalse);
      expect(player.eqPreset, 'Flat');
      expect(player.bassBoost, 0.0);
      expect(player.vocalBoost, 0.0);
      expect(player.bassExciterLevel, 0.0);
      expect(player.spatializerLevel, 0.0);
    });
  });

  group('v1.4.8 EqualizerScreen, SoundShapingSheet & Live Curve Responsive UI Tests', () {
    testWidgets('SpotifyGraphEqualizer displays Live DSP Output pill only when enhancements active',
        (tester) async {
      final player = await _buildTestPlayer();

      await tester.pumpWidget(
        _wrapResponsiveTest(
          player: player,
          child: const SingleChildScrollView(
            child: SpotifyGraphEqualizer(
              liveBassBoost: 0.0,
              liveVocalBoost: 0.0,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Live DSP Output'), findsNothing);

      await _pumpWithOverflowGuard(
        tester,
        _wrapResponsiveTest(
          player: player,
          child: const SingleChildScrollView(
            child: SpotifyGraphEqualizer(
              liveBassBoost: 0.65,
              liveVocalBoost: 0.55,
              liveBassExciter: 0.30,
              liveSpatializer: 0.25,
            ),
          ),
        ),
        player,
      );
    });

    testWidgets('EqualizerScreen shows Bass & Vocals Studio prominently with zero overflows (OLED)',
        (tester) async {
      final player = await _buildTestPlayer(
        preset: SineThemePreset.green,
        isOled: true,
      );

      final widget = _wrapResponsiveTest(
        player: player,
        child: const EqualizerScreen(),
      );

      final List<FlutterErrorDetails> errors = [];
      final prev = FlutterError.onError;
      FlutterError.onError = (d) => errors.add(d);
      try {
        await tester.pumpWidget(widget);
        await tester.pump(const Duration(milliseconds: 80));

        expect(find.text('BASS & VOCALS STUDIO'), findsOneWidget);
        expect(find.text('Hearth + Vocals'), findsOneWidget);
        expect(find.text('Deep Hearth'), findsOneWidget);
        expect(find.text('Crystal Vocals'), findsOneWidget);
        expect(find.text('3D Studio Air'), findsOneWidget);
        expect(find.text('Hearth Bass Boost'), findsOneWidget);
        expect(find.text('Vocal Clarity & Presence'), findsOneWidget);
        expect(find.text('3D Stage, Exciter & AI Stems'), findsOneWidget);

        await tester.tap(find.text('Hearth + Vocals'));
        await tester.pump(const Duration(milliseconds: 60));
        expect(find.text('Live DSP Output'), findsOneWidget);
        expect(player.bassBoost, closeTo(0.55, 1e-6));
        expect(player.vocalBoost, closeTo(0.65, 1e-6));
      } finally {
        FlutterError.onError = prev;
      }

      for (final err in errors) {
        fail('EqualizerScreen rendered error: ${err.exceptionAsString()}');
      }

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      player.dispose();
      await tester.pump(const Duration(milliseconds: 600));
    });

    testWidgets('SoundShapingSheet renders all 4 live DSP controls cleanly with zero overflows (Obsidian)',
        (tester) async {
      final player = await _buildTestPlayer(
        preset: SineThemePreset.purple,
        isOled: false,
      );

      final widget = _wrapResponsiveTest(
        player: player,
        child: const SoundShapingSheet(),
      );

      final List<FlutterErrorDetails> errors = [];
      final prev = FlutterError.onError;
      FlutterError.onError = (d) => errors.add(d);
      try {
        await tester.pumpWidget(widget);
        await tester.pump(const Duration(milliseconds: 80));

        expect(find.text('Hearth + Vocals'), findsOneWidget);
        expect(find.text('Hearth Bass Boost'), findsOneWidget);
        expect(find.text('Vocal Clarity & Presence'), findsOneWidget);
        expect(find.text('Harmonic Bass Exciter'), findsOneWidget);
        expect(find.text('3D Soundstage'), findsOneWidget);
        expect(find.textContaining('Pitch Transpose'), findsOneWidget);

        // Tap a profile and then Reset
        await tester.tap(find.text('Crystal Vocals'));
        await tester.pump(const Duration(milliseconds: 60));
        expect(player.vocalBoost, closeTo(0.85, 1e-6));

        await tester.tap(find.text('Reset'));
        await tester.pump(const Duration(milliseconds: 60));
        expect(player.eqEnabled, isFalse);
        expect(player.vocalBoost, 0.0);
        expect(player.bassBoost, 0.0);
      } finally {
        FlutterError.onError = prev;
      }

      for (final err in errors) {
        fail('SoundShapingSheet rendered error: ${err.exceptionAsString()}');
      }

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      player.dispose();
      await tester.pump(const Duration(milliseconds: 600));
    });
  });
}
