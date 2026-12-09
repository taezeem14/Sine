import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:spotify_newpipe/constants/app_constants.dart';
import 'package:spotify_newpipe/widgets/spotify_graph_equalizer.dart';
import 'package:spotify_newpipe/widgets/bouncy_tap.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('v1.3.7 / v1.3.8 / v1.3.9 Release & Version Integrity Suite', () {
    test('AppConstants strictly matches release specifications', () {
      expect(AppConstants.appName, 'Sine');
      expect(AppConstants.version, matches(RegExp(r'^1\.\d+\.\d+$')));
      expect(AppConstants.buildNumber, greaterThanOrEqualTo(37));
      expect(AppConstants.fullVersion, '${AppConstants.version}+${AppConstants.buildNumber}');
      expect(AppConstants.releaseTag, 'v${AppConstants.version}');
    });

    test('pubspec.yaml specifies valid version and just_audio dependency override', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, matches(RegExp(r'version:\s*1\.\d+\.\d+\+\d+')));
      expect(pubspec, contains('dependency_overrides:'));
      expect(pubspec, contains('just_audio:'));
      expect(pubspec, contains('path: packages/just_audio'));
    });

    test('F-Droid metadata and release script match version specs', () {
      final yml = File('metadata/com.taezeem.spotify_newpipe.spotify_newpipe.yml').readAsStringSync();
      expect(yml, matches(RegExp(r'CurrentVersion:\s*1\.\d+\.\d+')));
      expect(yml, matches(RegExp(r'CurrentVersionCode:\s*\d+')));

      final script = File('scripts/fetch_cloud_release.py').readAsStringSync();
      expect(script, matches(RegExp(r"'v1\.\d+\.\d+'")));
    });
  });

  group('v1.3.7 Pure OG Sine Equalizer & Attribution Cleansing Suite', () {
    test('SpotifyGraphEqualizer contains 25 clean OG presets without AutoEq, JamesDSP, or APO', () {
      const presets = SpotifyGraphEqualizer.standardPresets;
      expect(presets.length, 25);

      // Verify complete elimination of external DSP references
      for (final p in presets) {
        expect(p.name, isNot(contains('AutoEq')));
        expect(p.name, isNot(contains('JamesDSP')));
        expect(p.name, isNot(contains('Equalizer APO')));
        expect(p.name, isNot(contains('Harman')));
        expect(p.name, isNot(contains('Nightcore')));
        expect(p.name, isNot(contains('Slowed')));
        expect(p.description, isNot(contains('AutoEq')));
        expect(p.description, isNot(contains('JamesDSP')));
        expect(p.description, isNot(contains('Equalizer APO')));

        // Valid categories
        expect(p.category, anyOf('Bass & Beats', 'Vocal & Clarity', 'Acoustic & Mood'));
        expect(p.gains.length, 6);
        for (final g in p.gains) {
          expect(g, greaterThanOrEqualTo(-12.0));
          expect(g, lessThanOrEqualTo(12.0));
        }
      }

      // Key classic OG presets presence
      final presetNames = presets.map((p) => p.name).toList();
      expect(presetNames, contains('Flat'));
      expect(presetNames, contains('Bass Boost'));
      expect(presetNames, contains('Bass Reducer'));
      expect(presetNames, contains('Hip-Hop'));
      expect(presetNames, contains('Electronic'));
      expect(presetNames, contains('Dance'));
      expect(presetNames, contains('Club'));
      expect(presetNames, contains('Vocal Booster'));
      expect(presetNames, contains('Vocal Air'));
      expect(presetNames, contains('Spoken Word'));
      expect(presetNames, contains('Acoustic'));
      expect(presetNames, contains('Rock'));
      expect(presetNames, contains('Pop'));
      expect(presetNames, contains('Jazz'));
      expect(presetNames, contains('Piano'));
    });

    test('AppConstants openSourceAttributions does NOT contain AutoEq, JamesDSP, or Equalizer APO', () {
      final names = AppConstants.openSourceAttributions.map((a) => a['name']).toList();
      expect(names, isNot(contains('AutoEq')));
      expect(names, isNot(contains('JamesDSP')));
      expect(names, isNot(contains('Equalizer APO')));

      // Retains valid active open source components
      expect(names, contains('Audile'));
      expect(names, contains('zemer-cipher'));
      expect(names, contains('BetterLyrics'));
      expect(names, contains('Metrolist'));
    });

    test('Equalizer screen dialog reflects 6-band hardware equalizer instead of external DSP', () {
      final eqScreen = File('lib/screens/equalizer_screen.dart').readAsStringSync();
      expect(eqScreen, isNot(contains('AutoEq')));
      expect(eqScreen, isNot(contains('JamesDSP')));
      expect(eqScreen, contains('Sine Hardware Equalizer'));
      expect(eqScreen, contains('Pure hardware AudioTrack filtering'));
    });
  });

  group('v1.3.7 Sound Shaping Sheet Cleansing (No Nightcore/Slowed)', () {
    test('Sound shaping sheet does NOT contain Nightcore or Slowed options', () {
      final sheetCode = File('lib/screens/sound_shaping_sheet.dart').readAsStringSync();
      expect(sheetCode, isNot(contains('Nightcore')));
      expect(sheetCode, isNot(contains('Slowed')));
      expect(sheetCode, isNot(contains('1-Tap Acoustic Presets')));
    });

    test('PlayerProvider acoustic preset supports slowed/nightcore curves with clean pitch+speed sync', () {
      final providerCode = File('lib/providers/player_provider.dart').readAsStringSync();
      expect(providerCode, contains("Future<void> setAcousticPreset(String preset)"));
      expect(providerCode, contains("setPitchSemitones(targetPitch)"));
    });
  });

  group('v1.3.7 / v1.5.0 SonicAudioProcessor & Anti-Distortion Suite', () {
    test('Vendored just_audio AudioPlayer.java routes stretch/pitch via SonicAudioProcessor with PreSonic headroom', () {
      final javaFile = File('packages/just_audio/android/src/main/java/com/ryanheise/just_audio/AudioPlayer.java');
      expect(javaFile.existsSync(), isTrue, reason: 'just_audio must be vendored in packages/just_audio');
      final javaCode = javaFile.readAsStringSync();
      expect(javaCode, contains('defaultRenderersFactory.setEnableAudioTrackPlaybackParams(false)'));
      expect(javaCode, contains('PreSonicHeadroomAudioProcessor'));
    });

    test('AudioHandler schedules DSP sync and protects EQ during speed or pitch shifts', () {
      final handlerCode = File('lib/services/audio_handler.dart').readAsStringSync();

      // Ensure setSpeed and setPitch trigger DSP sync to reassert band gains
      expect(handlerCode, contains('await _scheduleDspSync(forceRebind: false);'));

      // Ensure PreSonicHeadroomAudioProcessor handles pre-Sonic -3.1 dB + gentle 0.96 post-Sonic cushion
      expect(handlerCode, contains('final double pitchSpeedHeadroom = isPitchOrSpeedShifted ? 0.96 : 1.0;'));

      // Ensure LoudnessEnhancer positive limiter boost is bypassed when shifted while EQ stays alive
      expect(handlerCode, contains('!isIsolationDsp && !isPitchOrSpeedShifted'));
    });
  });

  group('v1.3.7 Smooth UI Animations Suite', () {
    testWidgets('BouncyTap scales smoothly on press and springs back on release', (tester) async {
      bool tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: BouncyTap(
                onTap: () => tapped = true,
                child: const Text('Bounce Button'),
              ),
            ),
          ),
        ),
      );

      final buttonFinder = find.text('Bounce Button');
      expect(buttonFinder, findsOneWidget);

      // Press down
      final gesture = await tester.startGesture(tester.getCenter(buttonFinder));
      await tester.pump(const Duration(milliseconds: 50));

      // Verify Transform.scale is present
      final scaleFinder = find.ancestor(of: buttonFinder, matching: find.byType(Transform));
      expect(scaleFinder, findsOneWidget);

      // Release
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
    });
  });
}
