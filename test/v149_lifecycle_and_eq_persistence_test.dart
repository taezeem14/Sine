import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:spotify_newpipe/constants/app_constants.dart';
import 'package:spotify_newpipe/models/song.dart';
import 'package:spotify_newpipe/providers/player_provider.dart';
import 'package:spotify_newpipe/services/audio_handler.dart';
import 'package:spotify_newpipe/services/storage_service.dart';
import 'package:spotify_newpipe/widgets/spotify_graph_equalizer.dart';

void _mockDspMethodChannel() {
  const dspChannel = MethodChannel('com.taezeem.spotify_newpipe/dsp');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(dspChannel, (_) async => null);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('v1.5.5 Version Alignment Checks', () {
    test('All version artifacts strictly match 1.5.5+56 / v1.5.5', () {
      expect(AppConstants.version, '1.5.5');
      expect(AppConstants.buildNumber, 56);
      expect(AppConstants.fullVersion, '1.5.5+56');
      expect(AppConstants.releaseTag, 'v1.5.5');

      expect(File('pubspec.yaml').readAsStringSync(), contains('version: 1.5.5+56'));
      final yml = File('metadata/com.taezeem.spotify_newpipe.spotify_newpipe.yml')
          .readAsStringSync();
      expect(yml, contains('CurrentVersion: 1.5.5'));
      expect(yml, contains('CurrentVersionCode: 56'));
      expect(
        File('scripts/fetch_cloud_release.py').readAsStringSync(),
        contains("'v1.5.5'"),
      );
      expect(
        File('README.md').readAsStringSync(),
        allOf(contains('v1.5.5'), contains('Sine-v1.5.5.apk'), contains('Build%2056')),
      );
      expect(
        File('index.html').readAsStringSync(),
        allOf(contains('v1.5.5'), contains('Sine-v1.5.5.apk'), contains('Build 56')),
      );
    });
  });

  group('v1.5.4 Background Task Removal & Smart Recents Survival', () {
    test('AndroidManifest configures AudioService stopWithTask="false" for background survival', () {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      final serviceIdx =
          manifest.indexOf('com.ryanheise.audioservice.AudioService');
      expect(serviceIdx, isNot(-1));
      final serviceBlock = manifest.substring(serviceIdx, serviceIdx + 260);
      expect(serviceBlock, contains('android:stopWithTask="false"'));
      expect(serviceBlock, isNot(contains('android:stopWithTask="true"')));
    });

    test('AudioServiceConfig and SineAudioHandler preserve active playback & honor stopOnTaskRemoved',
        () {
      final handlerCode = File('lib/services/audio_handler.dart').readAsStringSync();
      expect(handlerCode, contains('androidStopForegroundOnPause: true'));
      expect(handlerCode, isNot(contains('androidStopForegroundOnPause: false')));
      expect(handlerCode, contains('Future<void> onTaskRemoved()'));
      expect(handlerCode, contains('Future<void> onNotificationDeleted()'));

      final shellCode =
          File('lib/screens/pulsepipe_shell_screen.dart').readAsStringSync();
      expect(shellCode, contains('AppLifecycleState.detached'));
      expect(shellCode, contains('flushPendingPersistence()'));
      expect(shellCode, contains('player.stopOnTaskRemoved'));
    });

    test('onTaskRemoved keeps active playback alive when disabled, stops when idle or opted in, and onNotificationDeleted always halts',
        () async {
      SharedPreferences.setMockInitialValues({});
      _mockDspMethodChannel();
      final storage = await StorageService.init();
      final handler = SineAudioHandler();
      final player = PlayerProvider(handler, storage);
      addTearDown(player.dispose);

      const testSong = Song(
        id: 'yt_task_test',
        title: 'Task Removal Verification',
        artist: 'Sine',
        duration: Duration(minutes: 3),
        artworkUrl: '',
        streamUrl: 'file:///tmp/sine_task_test.m4a',
      );

      player.seedQueueForTest(const [testSong], currentIndex: 0);
      await Future<void>.delayed(Duration.zero);

      // 1. Default (stopOnTaskRemoved == false) while actively playing -> survives Recents swipe
      expect(handler.stopOnTaskRemoved, isFalse);
      handler.simulateActivePlaybackForTest(testSong, playing: true);
      await handler.onTaskRemoved();
      expect(handler.playbackState.value.playing, isTrue);
      expect(handler.mediaItem.value?.id, testSong.id);

      // 2. When paused/idle -> cleans up even when stopOnTaskRemoved == false
      handler.simulateActivePlaybackForTest(testSong, playing: false);
      await handler.onTaskRemoved();
      expect(handler.playbackState.value.processingState, AudioProcessingState.idle);
      expect(handler.playbackState.value.playing, isFalse);
      expect(handler.mediaItem.value, isNull);
      expect(handler.activeStreamUrl, isNull);
      expect(player.isPlaying, isFalse);

      // 3. When user opts into stopOnTaskRemoved == true -> stops active playback immediately
      handler.setStopOnTaskRemoved(true);
      handler.simulateActivePlaybackForTest(testSong, playing: true);
      await handler.onTaskRemoved();
      expect(handler.playbackState.value.processingState, AudioProcessingState.idle);
      expect(handler.playbackState.value.playing, isFalse);
      expect(handler.mediaItem.value, isNull);

      // 4. Notification dismissal always stops playback regardless of toggle
      handler.setStopOnTaskRemoved(false);
      handler.simulateActivePlaybackForTest(testSong, playing: true);
      await handler.onNotificationDeleted();
      expect(handler.playbackState.value.processingState, AudioProcessingState.idle);
      expect(handler.playbackState.value.playing, isFalse);
    });
  });

  group('v1.4.9 Native & Dart Equalizer Persistence', () {
    test('just_audio AndroidEqualizer supports live re-querying instead of latching empty bands',
        () {
      final justAudioSrc =
          File('packages/just_audio/lib/just_audio.dart').readAsStringSync();
      expect(justAudioSrc, contains('Future<AndroidEqualizerParameters> getLiveParameters()'));
      expect(justAudioSrc, contains('cached.bands.isNotEmpty'));
      expect(
        justAudioSrc,
        contains('Completer<AndroidEqualizerParameters> _parametersCompleter'),
      );
      expect(
        justAudioSrc,
        isNot(contains('final Completer<AndroidEqualizerParameters> _parametersCompleter')),
      );
    });

    test('AudioPlayer.java persists EQ state across resets and recovers control on route/resume',
        () {
      final javaSrc = File(
        'packages/just_audio/android/src/main/java/com/ryanheise/just_audio/AudioPlayer.java',
      ).readAsStringSync();

      expect(javaSrc, contains('sineEqEnabled'));
      expect(javaSrc, contains('sineEqBandLevels'));
      expect(javaSrc, contains('sineLoudnessEnabled'));
      expect(javaSrc, contains('sineLoudnessGainMb'));
      expect(javaSrc, contains('ensureEqAndLoudnessIntegrity'));
      expect(javaSrc, contains('hasControl()'));
      expect(javaSrc, contains('registerSineAudioDeviceCallback'));
      expect(javaSrc, contains('unregisterSineAudioDeviceCallback'));
      expect(javaSrc, contains('final boolean forceRebind'));

      final bridgeSrc = File(
        'packages/just_audio/android/src/main/java/com/ryanheise/just_audio/SineDspBridge.java',
      ).readAsStringSync();
      expect(bridgeSrc, contains('boolean forceRebind'));

      final ktSrc = File(
        'android/app/src/main/kotlin/com/taezeem/spotify_newpipe/spotify_newpipe/MainActivity.kt',
      ).readAsStringSync();
      expect(ktSrc, contains('call.argument<Boolean>("forceRebind")'));

      final handlerSrc = File('lib/services/audio_handler.dart').readAsStringSync();
      expect(handlerSrc, contains('getLiveParameters()'));
      // play() must re-arm hardware EQ after interruptions / pauses
      final playIdx = handlerSrc.indexOf('Future<void> play() async');
      expect(playIdx, isNot(-1));
      final playBody = handlerSrc.substring(playIdx, playIdx + 220);
      expect(playBody, contains('forceRebindEq: true'));
    });

    test('Debounced EQ, Hearth Bass & Vocal Clarity flush immediately on slider release & restart',
        () async {
      final backingStore = <String, Object>{};
      SharedPreferences.setMockInitialValues(backingStore);
      _mockDspMethodChannel();

      final storage1 = await StorageService.init();
      final handler1 = SineAudioHandler();
      final player1 = PlayerProvider(handler1, storage1);

      // Flush-on-release saves synchronously without waiting for 160ms debounce
      await player1.setBandGain(0, 5.5, flush: true);
      await player1.setBandGain(4, 4.0, flush: true);
      await player1.setBassBoost(0.62, flush: true);
      await player1.setVocalBoost(0.74, flush: true);
      await player1.setBassExciterLevel(0.40);
      await player1.setSpatializerLevel(0.35);

      expect(storage1.loadEqualizerEnabled(), isTrue);
      expect(storage1.loadEqualizerPreset(), 'Custom');
      expect(storage1.loadBandGains()[0], closeTo(5.5, 1e-6));
      expect(storage1.loadBandGains()[4], closeTo(4.0, 1e-6));
      expect(storage1.loadBassBoost(), closeTo(0.62, 1e-6));
      expect(storage1.loadVocalBoost(), closeTo(0.74, 1e-6));

      // Also verify non-flushed drag edits are saved on flushPendingPersistence() BEFORE timer fires
      await player1.setBandGain(2, -2.5, flush: false);
      await player1.setBassBoost(0.78, flush: false);
      await player1.setVocalBoost(0.81, flush: false);
      await player1.flushPendingPersistence();

      // Snapshot SharedPreferences cleanly into a brand new session ("cold restart")
      final prefs = await SharedPreferences.getInstance();
      final persistedSnapshot = <String, Object>{};
      for (final key in prefs.getKeys()) {
        final v = prefs.get(key);
        if (v != null) persistedSnapshot[key] = v;
      }
      player1.dispose();

      SharedPreferences.setMockInitialValues(persistedSnapshot);
      final storage2 = await StorageService.init();
      final handler2 = SineAudioHandler();
      final player2 = PlayerProvider(handler2, storage2);
      addTearDown(player2.dispose);

      expect(player2.eqEnabled, isTrue);
      expect(player2.eqPreset, 'Custom');
      expect(player2.bandGains[0], closeTo(5.5, 1e-6));
      expect(player2.bandGains[2], closeTo(-2.5, 1e-6));
      expect(player2.bandGains[4], closeTo(4.0, 1e-6));
      expect(player2.bassBoost, closeTo(0.78, 1e-6));
      expect(player2.vocalBoost, closeTo(0.81, 1e-6));
      expect(player2.bassExciterLevel, closeTo(0.40, 1e-6));
      expect(player2.spatializerLevel, closeTo(0.35, 1e-6));
    });

    testWidgets('SpotifyGraphEqualizer live-syncs on eqRevision changes even when staying on Custom',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      _mockDspMethodChannel();
      final storage = await StorageService.init();
      final handler = SineAudioHandler();
      final player = PlayerProvider(handler, storage);

      await tester.pumpWidget(
        ChangeNotifierProvider<PlayerProvider>.value(
          value: player,
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SpotifyGraphEqualizer(),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      final revBefore = player.eqRevision;
      unawaited(player.setBandGain(0, 6.0, flush: true));
      await tester.pump(const Duration(milliseconds: 80));
      expect(player.eqPreset, 'Custom');
      expect(player.eqRevision, greaterThan(revBefore));

      // Apply Mastering Profile (also 'Custom'!) and ensure widget & revision update without mismatch
      unawaited(player.applyMasteringProfile('hearth_vocals'));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.pump(const Duration(milliseconds: 80));
      expect(player.eqPreset, 'Custom');
      expect(player.bandGains[0], closeTo(4.0, 1e-6));
      expect(find.text('Live DSP Output'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      player.dispose();
      await tester.pump(const Duration(milliseconds: 600));
    });
  });
}
