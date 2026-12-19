import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spotify_newpipe/constants/app_constants.dart';
import 'package:spotify_newpipe/models/song.dart';
import 'package:spotify_newpipe/services/audio_handler.dart';
import 'package:spotify_newpipe/services/catalog_service.dart';
import 'package:spotify_newpipe/services/lossless_stream_service.dart';
import 'package:spotify_newpipe/services/youtube_importer_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('v1.5.5 Version Consistency', () {
    test('Matches v1.5.5+56 across all release metadata', () {
      expect(AppConstants.version, '1.5.5');
      expect(AppConstants.buildNumber, 56);
      expect(File('pubspec.yaml').readAsStringSync(), contains('version: 1.5.5+56'));
    });
  });

  group('v1.5.5 Compilation & Countdown Filtering in Categories', () {
    test('Blocks Top 10/20/50/100, spelled-out countdowns, playlists, and mixes', () {
      const blockedTitles = [
        'Top 10 Pop Songs 2026',
        'Top 20 English Hits',
        'Top-50 Global Tracks',
        'Top Ten Hits of the Year',
        'Top Twenty Songs Right Now',
        'Greatest Hits Collection',
        'Best Songs 2025',
        '30 min workout mix',
        '2026 Hits Playlist',
        '50 Songs Non-Stop',
        'Throwback Hits Mixtape',
        '1-10 Best Tracks',
      ];
      for (final title in blockedTitles) {
        expect(
          YouTubeImporterService.isCompilationOrCountdownTitle(title),
          isTrue,
          reason: 'Expected compilation filter to block "$title"',
        );
        final song = Song(
          id: 'yt_${title.hashCode}',
          title: title,
          artist: 'Chart Channel',
          duration: const Duration(minutes: 3, seconds: 30),
          artworkUrl: '',
          streamUrl: '',
        );
        expect(CatalogService.isValidMusicTrack(song), isFalse);
      }

      // Real singles must still pass cleanly
      const allowedTitles = [
        'Blinding Lights',
        'Die With A Smile',
        'Espresso',
        'Seven',
        '1999',
        '24K Magic',
      ];
      for (final title in allowedTitles) {
        expect(
          YouTubeImporterService.isCompilationOrCountdownTitle(title),
          isFalse,
          reason: 'Expected real single "$title" to pass',
        );
      }
    });

    test('Category label no longer advertises "Global Top 50"', () {
      expect(
        CatalogService.categories.any((c) => c.title.contains('Top 50')),
        isFalse,
      );
      expect(
        CatalogService.categories.firstWhere((c) => c.key == 'top_hits').title,
        'Popular Hits',
      );
    });
  });

  group('v1.5.5 Live FLAC Radio Thumbnails & Archive Artwork Fallback', () {
    setUp(() {
      LosslessStreamService.clearRadioCacheForTest();
    });

    test('curatedFlacRadioStreams replaces dead Mother Earth Radio with JB Radio-2', () {
      final urls = LosslessStreamService.curatedFlacRadioStreams.map((s) => s.streamUrl).toList();
      expect(urls.any((u) => u.contains('motherearth')), isFalse);
      expect(urls.any((u) => u.contains('torontocast.com:8076/flac')), isTrue);
      // No stale hardcoded ASIN cover URLs
      final arts = LosslessStreamService.curatedFlacRadioStreams.map((s) => s.artworkUrl).toList();
      expect(arts.any((u) => u.contains('B000002U82')), isFalse);
    });

    test('fetchCuratedFlacRadioStreams hydrates live Radio Paradise covers & track titles', () async {
      final client = MockClient((req) async {
        if (req.url.host == 'api.radioparadise.com' && req.url.path == '/api/now_playing') {
          final chan = req.url.queryParameters['chan'] ?? '0';
          return http.Response(
            jsonEncode({
              'artist': 'Artist $chan',
              'title': 'Track $chan',
              'cover_med': 'https://img.radioparadise.com/covers/m/live_$chan.jpg',
            }),
            200,
          );
        }
        return http.Response('not found', 404);
      });

      final stations = await LosslessStreamService.fetchCuratedFlacRadioStreams(
        forceRefresh: true,
        client: client,
      );
      expect(stations.first.artworkUrl, 'https://img.radioparadise.com/covers/m/live_0.jpg');
      expect(stations.first.artist, contains('Artist 0 — Track 0'));
      expect(stations[1].artworkUrl, 'https://img.radioparadise.com/covers/m/live_1.jpg');
    });

    test('searchArchiveLossless falls back to iTunes album art when Archive item has no image', () async {
      final client = MockClient((req) async {
        if (req.url.host == 'archive.org' && req.url.path == '/advancedsearch.php') {
          return http.Response(
            jsonEncode({
              'response': {
                'docs': [
                  {
                    'identifier': 'no_cover_item',
                    'title': 'Kind of Blue',
                    'creator': 'Miles Davis',
                  },
                ],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'archive.org' && req.url.path == '/metadata/no_cover_item') {
          return http.Response(
            jsonEncode({
              'metadata': {'creator': 'Miles Davis'},
              'files': [
                {'name': '01_so_what.flac', 'format': 'Flac', 'title': 'So What', 'length': '562'},
              ],
            }),
            200,
          );
        }
        if (req.url.host == 'itunes.apple.com' && req.url.path == '/search') {
          return http.Response(
            jsonEncode({
              'results': [
                {'artworkUrl100': 'https://is1-ssl.mzstatic.com/image/thumb/100x100bb.jpg'},
              ],
            }),
            200,
          );
        }
        return http.Response('not found', 404);
      });

      final tracks = await LosslessStreamService.searchArchiveLossless(
        'miles davis',
        client: client,
      );
      expect(tracks, hasLength(1));
      expect(
        tracks.first.artworkUrl,
        'https://is1-ssl.mzstatic.com/image/thumb/600x600bb.jpg',
      );
    });
  });

  group('v1.5.5 Full-Volume EQ Headroom & Cross-Device UI Consistency', () {
    test('EQ headroom stays >= 0.82 even with simultaneous bass & vocal boosts', () async {
      SharedPreferences.setMockInitialValues({});
      final handler = SineAudioHandler();
      await handler.configureEqualizer(
        enabled: true,
        preset: 'Hearth + Vocals',
        bassBoost: 1.0,
        vocalBoost: 1.0,
        bassExciter: 1.0,
        spatializer: 1.0,
      );
      expect(handler.headroomAttenuation, greaterThanOrEqualTo(0.82));
      expect(handler.headroomAttenuation, lessThanOrEqualTo(1.0));
    });

    test('MainApp clamps textScaler and EmberTheme enables Material 3 standard density', () {
      final mainSrc = File('lib/main.dart').readAsStringSync();
      expect(mainSrc, contains('textScaler.clamp('));
      expect(mainSrc, contains('minScaleFactor: 0.90'));
      expect(mainSrc, contains('maxScaleFactor: 1.15'));

      final themeSrc = File('lib/theme/ember_theme.dart').readAsStringSync();
      expect(themeSrc, contains('useMaterial3: true'));
      expect(themeSrc, contains('visualDensity: VisualDensity.standard'));

      final artworkSrc = File('lib/widgets/song_artwork.dart').readAsStringSync();
      expect(artworkSrc, contains('httpHeaders:'));

      final catSheetSrc = File('lib/widgets/category_detail_sheet.dart').readAsStringSync();
      expect(catSheetSrc, contains('SongArtwork('));
    });
  });
}
