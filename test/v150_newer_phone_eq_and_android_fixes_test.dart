import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:spotify_newpipe/constants/app_constants.dart';
import 'package:spotify_newpipe/models/song.dart';
import 'package:spotify_newpipe/providers/player_provider.dart';
import 'package:spotify_newpipe/services/audio_handler.dart';
import 'package:spotify_newpipe/services/storage_service.dart';

int _countOccurrences(String haystack, String needle) {
  int count = 0;
  int idx = 0;
  while (true) {
    final next = haystack.indexOf(needle, idx);
    if (next == -1) break;
    count++;
    idx = next + needle.length;
  }
  return count;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('v1.4.10 Version Consistency Checks', () {
    test('All version artifacts strictly match 1.4.10+50 / v1.4.10', () {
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
      expect(
        File('README.md').readAsStringSync(),
        allOf(contains('v1.4.10'), contains('Sine-v1.4.10.apk'), contains('Build%2050')),
      );
      expect(
        File('index.html').readAsStringSync(),
        allOf(contains('v1.4.10'), contains('Sine-v1.4.10.apk'), contains('Build 50')),
      );
    });
  });

  group('v1.4.10 Newer Android (13-16) EQ & AudioEffect HAL Safety', () {
    test('AudioPlayer.java defers idle effect enabling, guards AIDL IPC, and recovers on TYPE_RENDERER', () {
      final javaSrc = File(
        'packages/just_audio/android/src/main/java/com/ryanheise/just_audio/AudioPlayer.java',
      ).readAsStringSync();

      // Balanced braces sanity check
      expect(_countOccurrences(javaSrc, '{'), equals(_countOccurrences(javaSrc, '}')));

      // Deferred idle-session activation & deferred play/STATE_READY arming
      expect(javaSrc, contains('allowEnableEffectsNow'));
      expect(javaSrc, contains('isPlaybackActiveOrPrepared'));
      expect(javaSrc, contains('scheduleDeferredDspSync'));

      // Android 13-16 AIDL HAL priority & Virtualizer fallback guards
      expect(javaSrc, contains('sinePreferZeroPriorityEffects'));
      expect(javaSrc, contains('sineHalDisableVirtualizer'));
      expect(javaSrc, contains('rendererDspFallbackLevel'));
      expect(javaSrc, contains('Build.VERSION.SDK_INT < 33'));
      expect(javaSrc, contains('lastPreparedMediaSources'));

      // Never throw uncaught exceptions out of Equalizer getter/band setter or TYPE_RENDERER recovery
      expect(javaSrc, contains('applySavedBandsToEqualizer skipped cleanly'));
      expect(javaSrc, contains('Error querying Equalizer parameters cleanly ignored'));
      expect(javaSrc, contains('Recovering from TYPE_RENDERER with DSP fallback level'));
    });

    test('just_audio.dart isolates AudioEffect platform errors so audio loading never aborts', () {
      final justAudioSrc =
          File('packages/just_audio/lib/just_audio.dart').readAsStringSync();

      final activateLoopIdx =
          justAudioSrc.indexOf('for (var audioEffect in _audioPipeline._audioEffects)');
      expect(activateLoopIdx, isNot(-1));
      final activateSnippet = justAudioSrc.substring(activateLoopIdx, activateLoopIdx + 200);
      expect(activateSnippet, contains('try {'));
      expect(activateSnippet, contains('catch (_)'));

      // Both _activate and getLiveParameters must safely complete/recover instead of stalling playback
      expect(justAudioSrc, contains('!_parametersCompleter.isCompleted'));
    });

    test('SineAudioHandler bounds DSP restore wait and runs non-blocking EQ rebind on play()', () {
      final handlerSrc = File('lib/services/audio_handler.dart').readAsStringSync();

      expect(handlerSrc, contains('Future<void> _applyCorePlaybackParams()'));
      expect(handlerSrc, contains('timeout(const Duration(milliseconds: 220)'));

      final playIdx = handlerSrc.indexOf('Future<void> play() async');
      expect(playIdx, isNot(-1));
      final playBody = handlerSrc.substring(playIdx, playIdx + 220);
      expect(playBody, contains('_applyCorePlaybackParams()'));
      expect(playBody, contains('_triggerPlayNonBlocking()'));
      expect(playBody, contains('unawaited(_restorePlaybackParameters(forceRebindEq: true))'));
    });

    test('DSP channel failures and enabled EQ never block or throw in play(), pause(), or seek()', () async {
      SharedPreferences.setMockInitialValues({});
      const dspChannel = MethodChannel('com.taezeem.spotify_newpipe/dsp');
      const widgetChannel = MethodChannel('com.taezeem.spotify_newpipe/widget');

      // Simulate a hostile Android OEM device whose native DSP channel throws PlatformException
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(dspChannel, (_) async {
        throw PlatformException(code: 'HAL_ERROR', message: 'AIDL effect rejected');
      });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(widgetChannel, (_) async => true);

      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(dspChannel, null);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(widgetChannel, null);
      });

      final storage = await StorageService.init();
      final handler = SineAudioHandler();
      final player = PlayerProvider(handler, storage);
      addTearDown(player.dispose);

      player.seedQueueForTest(
        const [
          Song(
            id: 'yt_v150_dsp',
            title: 'Android 16 EQ Play Guard',
            artist: 'Sine',
            duration: Duration(minutes: 3),
            artworkUrl: '',
            streamUrl: 'file:///tmp/sine_v150_test.m4a',
          ),
        ],
        currentIndex: 0,
      );

      // Enable full EQ + Hearth Bass + Vocal Clarity + Spatializer under throwing HAL channel
      await player.applyMasteringProfile('hearth_vocals');
      await player.setEqualizerEnabled(true);
      await player.setBassBoost(0.85, flush: true);
      await player.setVocalBoost(0.75, flush: true);
      await player.setSpatializerLevel(0.60);

      final sw = Stopwatch()..start();
      // play() must return quickly (< 500ms) and never hang or throw even when EQ is ON and HAL throws
      await handler.play();
      sw.stop();

      expect(sw.elapsedMilliseconds, lessThan(500));
      expect(player.eqEnabled, isTrue);

      await handler.pause();
      await handler.stop();
      expect(handler.playbackState.value.processingState, AudioProcessingState.idle);
    });
  });

  group('v1.4.10 Android 12-16 Widget, Storage, Notifications & Edge-to-Edge Fixes', () {
    test('SineMusicWidgetProvider.kt avoids background FGS crash on API 31+ & downsamples bitmaps', () {
      final ktSrc = File(
        'android/app/src/main/kotlin/com/taezeem/spotify_newpipe/spotify_newpipe/SineMusicWidgetProvider.kt',
      ).readAsStringSync();

      expect(_countOccurrences(ktSrc, '{'), equals(_countOccurrences(ktSrc, '}')));
      expect(ktSrc, contains('Build.VERSION.SDK_INT < Build.VERSION_CODES.S'));
      expect(ktSrc, contains('launchMainActivity'));
      expect(ktSrc, contains('inJustDecodeBounds = true'));
      expect(ktSrc, contains('inSampleSize = sampleSize'));
      expect(ktSrc, contains('connection?.disconnect()'));
    });

    test('MainActivity.kt filters IS_PENDING / IS_TRASHED and resolves VOLUME_NAME URIs', () {
      final ktSrc = File(
        'android/app/src/main/kotlin/com/taezeem/spotify_newpipe/spotify_newpipe/MainActivity.kt',
      ).readAsStringSync();

      expect(_countOccurrences(ktSrc, '{'), equals(_countOccurrences(ktSrc, '}')));
      expect(ktSrc, contains('MediaStore.MediaColumns.VOLUME_NAME'));
      expect(ktSrc, contains('MediaStore.MediaColumns.IS_PENDING'));
      expect(ktSrc, contains('MediaStore.MediaColumns.IS_TRASHED'));
      expect(ktSrc, contains('MediaStore.Audio.Media.getContentUri(volName)'));
    });

    test('DownloadService prioritizes Android 13+ media permissions and exports sandboxed paths', () {
      final dlSrc = File('lib/services/download_service.dart').readAsStringSync();

      final audioReqIdx = dlSrc.indexOf('final audioStatus = await Permission.audio.request();');
      final storageReqIdx = dlSrc.indexOf('final storageStatus = await Permission.storage.request();');
      expect(audioReqIdx, isNot(-1));
      expect(storageReqIdx, isNot(-1));
      expect(audioReqIdx, lessThan(storageReqIdx));
      expect(dlSrc, contains('audioStatus.isLimited'));
      expect(dlSrc, contains('!isPublicRoot'));
    });

    test('main.dart & PulsePipeShellScreen enforce edge-to-edge UI and Android 13+ POST_NOTIFICATIONS', () {
      final mainSrc = File('lib/main.dart').readAsStringSync();
      expect(mainSrc, contains('SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge)'));
      expect(mainSrc, contains('systemNavigationBarContrastEnforced: false'));

      final shellSrc = File('lib/screens/pulsepipe_shell_screen.dart').readAsStringSync();
      expect(shellSrc, contains('_ensureAndroidNotificationPermissionOnce'));
      expect(shellSrc, contains('Permission.notification'));
      expect(shellSrc, contains('AppLockService.suppressNextLifecycleLock()'));
    });
  });
}
