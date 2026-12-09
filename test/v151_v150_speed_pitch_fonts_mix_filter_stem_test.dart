import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:spotify_newpipe/constants/app_constants.dart';
import 'package:spotify_newpipe/models/downloaded_video.dart';
import 'package:spotify_newpipe/models/playlist.dart';
import 'package:spotify_newpipe/models/song.dart';
import 'package:spotify_newpipe/providers/player_provider.dart';
import 'package:spotify_newpipe/services/audio_handler.dart';
import 'package:spotify_newpipe/services/catalog_service.dart';
import 'package:spotify_newpipe/services/http_client_pool.dart';
import 'package:spotify_newpipe/services/lyrics_service.dart';
import 'package:spotify_newpipe/services/storage_service.dart';
import 'package:spotify_newpipe/services/youtube_importer_service.dart';
import 'package:spotify_newpipe/theme/ember_theme.dart';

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

  const MethodChannel widgetChannel = MethodChannel('com.taezeem.spotify_newpipe/widget');

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(widgetChannel, (_) async => null);
  });

  tearDown(() {
    HttpClientPool.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(widgetChannel, null);
  });

  group('v1.5.0 Static Bundled Typography & No-Generic-Font Checks', () {
    test('All 14 static Sora, PlusJakartaSans, and SpaceGrotesk TTF assets exist and are registered', () {
      const expectedFonts = [
        'assets/fonts/Sora-Regular.ttf',
        'assets/fonts/Sora-Medium.ttf',
        'assets/fonts/Sora-SemiBold.ttf',
        'assets/fonts/Sora-Bold.ttf',
        'assets/fonts/Sora-ExtraBold.ttf',
        'assets/fonts/PlusJakartaSans-Regular.ttf',
        'assets/fonts/PlusJakartaSans-Medium.ttf',
        'assets/fonts/PlusJakartaSans-SemiBold.ttf',
        'assets/fonts/PlusJakartaSans-Bold.ttf',
        'assets/fonts/PlusJakartaSans-ExtraBold.ttf',
        'assets/fonts/SpaceGrotesk-Regular.ttf',
        'assets/fonts/SpaceGrotesk-Medium.ttf',
        'assets/fonts/SpaceGrotesk-SemiBold.ttf',
        'assets/fonts/SpaceGrotesk-Bold.ttf',
      ];
      for (final path in expectedFonts) {
        final f = File(path);
        expect(f.existsSync(), isTrue, reason: 'Missing bundled font $path');
        expect(f.lengthSync(), greaterThan(10000), reason: 'Invalid TTF size for $path');
      }

      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('family: Sora'));
      expect(pubspec, contains('family: PlusJakartaSans'));
      expect(pubspec, contains('family: SpaceGrotesk'));
    });

    test('EmberTheme enforces bundled font families offline with zero monospace or GoogleFonts network fallbacks', () {
      final theme = EmberTheme.buildTheme(
        accentColor: EmberColors.primaryAmber,
        isOledBlack: false,
      );
      expect(theme.textTheme.bodyMedium?.fontFamily, EmberTheme.bodyFontFamily);
      expect(theme.textTheme.displayLarge?.fontFamily, EmberTheme.displayFontFamily);
      expect(theme.dialogTheme.titleTextStyle?.fontFamily, EmberTheme.displayFontFamily);
      expect(theme.snackBarTheme.contentTextStyle?.fontFamily, EmberTheme.bodyFontFamily);
      expect(theme.chipTheme.labelStyle?.fontFamily, EmberTheme.monoFontFamily);

      final themeSrc = File('lib/theme/ember_theme.dart').readAsStringSync();
      expect(themeSrc, isNot(contains('package:google_fonts/')));
      expect(themeSrc, isNot(contains('GoogleFonts.')));

      final passkeySrc = File('lib/screens/passkey_gate_screen.dart').readAsStringSync();
      final settingsSrc = File('lib/screens/settings_screen.dart').readAsStringSync();
      expect(passkeySrc, isNot(contains("'monospace'")));
      expect(settingsSrc, isNot(contains("'monospace'")));
    });
  });

  group('v1.5.0 Fast Pooled InnerTube Stream Extraction & Client Headers', () {
    test('Tier-0 pooled InnerTube prioritizes pure AAC/Opus audio ahead of muxed MP4 and attaches matched UA', () async {
      HttpClientPool.close();
      HttpClientPool.setClientForTest(
        MockClient((req) async {
          if (req.url.toString().contains('/youtubei/v1/player')) {
            return http.Response(
              jsonEncode({
                'playabilityStatus': {'status': 'OK'},
                'responseContext': {'visitorData': 'CgtTEST_VISITOR'},
                'streamingData': {
                  'formats': [
                    {
                      'itag': 18,
                      'mimeType': 'video/mp4; codecs="avc1.42001E, mp4a.40.2"',
                      'bitrate': 500000,
                      'url': 'https://rr1---sn.googlevideo.com/videoplayback?itag=18&c=ANDROID',
                    },
                  ],
                  'adaptiveFormats': [
                    {
                      'itag': 251,
                      'mimeType': 'audio/webm; codecs="opus"',
                      'bitrate': 160000,
                      'url': 'https://rr1---sn.googlevideo.com/videoplayback?itag=251&c=ANDROID',
                    },
                    {
                      'itag': 140,
                      'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                      'bitrate': 129000,
                      'url': 'https://rr1---sn.googlevideo.com/videoplayback?itag=140&c=ANDROID',
                    },
                  ],
                },
              }),
              200,
            );
          }
          return http.Response('', 404);
        }),
      );

      YouTubeImporterService.invalidateCache('fastTest1234');
      final urls = await YouTubeImporterService.getAudioStreamUrls('fastTest1234');
      expect(urls.length, 3);
      expect(urls[0], contains('itag=140'));
      expect(urls[1], contains('itag=251'));
      expect(urls[2], contains('itag=18'));

      final matchedHeaders = YouTubeImporterService.headersForStreamUrl(urls.first);
      expect(matchedHeaders, isNotNull);
      expect(matchedHeaders!['User-Agent'], anyOf(contains('YouTube'), contains('youtube')));

      HttpClientPool.close();
    });
  });

  group('v1.5.0 Zero-Clip Slowed & Pitch-Shifted Audio Architecture', () {
    test('AudioPlayer.java uses SonicAudioProcessor, PreSonicHeadroomAudioProcessor & stable codec rate', () {
      final javaSrc = File(
        'packages/just_audio/android/src/main/java/com/ryanheise/just_audio/AudioPlayer.java',
      ).readAsStringSync();

      expect(_countOccurrences(javaSrc, '{'), equals(_countOccurrences(javaSrc, '}')));
      expect(javaSrc, contains('setEnableAudioTrackPlaybackParams(false)'));
      expect(javaSrc, isNot(contains('setEnableAudioTrackPlaybackParams(true)')));
      expect(javaSrc, contains('PreSonicHeadroomAudioProcessor'));
      expect(javaSrc, contains('new AudioProcessor[] { preSonicHeadroomProcessor }'));
      expect(javaSrc, contains('new SonicAudioProcessor()'));
      expect(javaSrc, contains('getCodecOperatingRateV23'));
      expect(javaSrc, contains('setEnableFloatOutput(false)'));
    });

    test('StorageService persists pitchSemitones and clamps speed down to 0.25x on restore', () async {
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);

      await storage.savePitchSemitones(-3);
      expect(storage.loadPitchSemitones(), -3);

      final exported = jsonDecode(storage.exportSettingsJson()) as Map<String, dynamic>;
      expect((exported['settings'] as Map<String, dynamic>)['pitchSemitones'], -3);

      final importedOk = await storage.importSettingsJson(
        jsonEncode({'speed': 0.25, 'pitchSemitones': 4}),
      );
      expect(importedOk, isTrue);
      expect(storage.loadPlaybackSpeed(), 0.25);
      expect(storage.loadPitchSemitones(), 4);
    });
  });

  group('v1.5.0 Home Speaker Removal & Compilation / Top-10 Filtering', () {
    test('Home tab contains zero speaker icon overlays and Top-50 query does not ask for top 50 lists', () {
      final homeSrc = File('lib/screens/tabs/pulsepipe_home_tab.dart').readAsStringSync();
      expect(homeSrc, isNot(contains('FontAwesomeIcons.volumeHigh')));

      final topHits = CatalogService.categories.firstWhere((c) => c.key == 'top_hits');
      expect(topHits.searchQuery.toLowerCase(), isNot(contains('top 50')));
      expect(topHits.searchQuery.toLowerCase(), isNot(contains('top 10')));
    });

    test('CatalogService strictly rejects 1-hour mixes, in-video playlists, and Top-10 countdowns', () {
      final oneHourTrack = Song(
        id: 'yt_1hr',
        title: 'Best Pop Songs 2026 [1 Hour Playlist]',
        artist: 'Mix Channel',
        duration: const Duration(hours: 1, minutes: 5),
        artworkUrl: '',
        streamUrl: '',
      );
      final topTenTrack = Song(
        id: 'yt_top10',
        title: 'Top 10 Songs of the Week',
        artist: 'Countdown TV',
        duration: const Duration(minutes: 4, seconds: 10),
        artworkUrl: '',
        streamUrl: '',
      );
      final validTrack = Song(
        id: 'yt_ok',
        title: 'Midnight Echoes',
        artist: 'Sine Artist',
        duration: const Duration(minutes: 3, seconds: 25),
        artworkUrl: '',
        streamUrl: '',
      );

      expect(CatalogService.isValidMusicTrack(oneHourTrack), isFalse);
      expect(CatalogService.isValidMusicTrack(topTenTrack), isFalse);
      expect(CatalogService.isValidMusicTrack(validTrack), isTrue);

      final catalogSrc = File('lib/services/catalog_service.dart').readAsStringSync();
      expect(catalogSrc, isNot(contains('valid.isNotEmpty ? valid : page.songs')));
    });
  });

  group('v1.5.0 Normal Playlist vs Infinite YouTube Mix Differentiation', () {
    test('Playlist serializes isMix and equality detects mix/cursor updates', () {
      final created = DateTime(2026, 12, 1);
      final mix = Playlist(
        id: 'yt_mix_RD123',
        title: 'My Mix',
        songs: const [],
        createdAt: created,
        nextVideoId: 'vidA',
        isMix: true,
      );
      expect(mix.isInfiniteMix, isTrue);

      final roundTrip = Playlist.fromMap(mix.toMap());
      expect(roundTrip.isMix, isTrue);
      expect(roundTrip.isInfiniteMix, isTrue);
      expect(roundTrip, equals(mix));

      final updatedCursor = mix.copyWith(nextVideoId: 'vidB');
      expect(updatedCursor == mix, isFalse);

      final standardPl = Playlist(
        id: 'pl_custom',
        title: 'Chill Vibes',
        songs: const [],
        createdAt: created,
      );
      expect(standardPl.isInfiniteMix, isFalse);
    });
  });

  group('v1.5.0 Acapella/Karaoke & Full-App Bug Audit Regressions', () {
    test('StemService retired dead abidlabs endpoint & does not cache failed dspFallback', () {
      final stemSrc = File('lib/services/stem_service.dart').readAsStringSync();
      expect(stemSrc, isNot(contains('abidlabs-music-separation.hf.space')));
      expect(stemSrc, contains("currentEvent == 'error'"));

      final handlerSrc = File('lib/services/audio_handler.dart').readAsStringSync();
      expect(handlerSrc, contains('_crossfadeFadeMultiplier'));
      expect(handlerSrc, contains('_isolationDspMode'));
    });

    test('StorageService.deleteDownloadedVideo safely ignores missing ID without deleting list.first', () async {
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);

      await storage.saveDownloadedVideos([
        DownloadedVideo(
          id: 'vid_1',
          title: 'Video 1',
          artist: 'Artist 1',
          filePath: '',
          downloadedAt: DateTime(2026, 12, 1),
        ),
      ]);

      await storage.deleteDownloadedVideo('non_existent_id');
      expect(storage.loadDownloadedVideos().length, 1);
      expect(storage.loadDownloadedVideos().first.id, 'vid_1');
    });

    test('LyricsService handles Anti-Hero / AC/DC & avoids false Reverb tempo rejection', () {
      expect(LyricsService.isTempoModified('Reverb', 'Indie Band'), isFalse);
      expect(LyricsService.isTempoModified('Song (Slowed + Reverb)', 'Artist'), isTrue);

      final antiHero = LyricsService.generateCandidates('Anti-Hero', 'Taylor Swift');
      expect(antiHero.first.title, 'Anti-Hero');
      expect(antiHero.first.artist, 'Taylor Swift');

      final acdc = LyricsService.generateCandidates('Back in Black', 'AC/DC');
      expect(acdc.first.artist, 'AC/DC');
    });

    test('PlayerProvider setAcousticPreset applies slowed_reverb speed/pitch and clearQueue resets index', () async {
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      final handler = SineAudioHandler();
      final player = PlayerProvider(handler, storage);

      await player.setAcousticPreset('slowed_reverb');
      expect(player.acousticPreset, 'slowed_reverb');
      expect(player.speed, 0.84);
      expect(player.pitchSemitones, -2);

      player.clearQueue();
      expect(player.queue, isEmpty);
      expect(player.currentIndex, -1);

      expect(AppConstants.version, '1.5.0');
      expect(AppConstants.buildNumber, 51);
      player.dispose();
    });
  });
}
