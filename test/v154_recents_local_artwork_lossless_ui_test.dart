import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spotify_newpipe/constants/app_constants.dart';
import 'package:spotify_newpipe/models/song.dart';
import 'package:spotify_newpipe/providers/player_provider.dart';
import 'package:spotify_newpipe/services/audio_handler.dart';
import 'package:spotify_newpipe/services/local_artwork_extractor.dart';
import 'package:spotify_newpipe/services/lossless_stream_service.dart';
import 'package:spotify_newpipe/services/storage_service.dart';
import 'package:spotify_newpipe/services/stream_resolver_service.dart';
import 'package:spotify_newpipe/theme/ember_theme.dart';
import 'package:spotify_newpipe/widgets/mini_player.dart';
import 'package:spotify_newpipe/widgets/song_artwork.dart';

/// Minimal valid 1x1 PNG image bytes for testing artwork extraction & Image.file rendering.
final Uint8List _kTinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

/// Synthesizes a valid FLAC header with a RFC 9639 `METADATA_BLOCK_PICTURE` (type 6).
Uint8List _buildFlacWithPicture(Uint8List imageBytes, {String mime = 'image/png'}) {
  final mimeBytes = ascii.encode(mime);
  final pic = BytesBuilder();
  void u32(BytesBuilder b, int v) {
    b.add([(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF]);
  }

  u32(pic, 3); // picture type: Front Cover
  u32(pic, mimeBytes.length);
  pic.add(mimeBytes);
  u32(pic, 0); // description length
  u32(pic, 1); // width
  u32(pic, 1); // height
  u32(pic, 32); // color depth
  u32(pic, 0); // indexed colors
  u32(pic, imageBytes.length);
  pic.add(imageBytes);
  final picBytes = pic.takeBytes();

  final flac = BytesBuilder();
  flac.add(ascii.encode('fLaC'));
  // Last metadata block flag (0x80) | block type 6 (METADATA_BLOCK_PICTURE)
  flac.add([
    0x86,
    (picBytes.length >> 16) & 0xFF,
    (picBytes.length >> 8) & 0xFF,
    picBytes.length & 0xFF,
  ]);
  flac.add(picBytes);
  // Trailing dummy bytes to satisfy minimum length
  flac.add(List<int>.filled(32, 0));
  return flac.takeBytes();
}

/// Synthesizes a valid MP3 ID3v2.3 header containing an `APIC` frame.
Uint8List _buildId3v23WithApic(Uint8List imageBytes, {String mime = 'image/png'}) {
  final mimeBytes = ascii.encode(mime);
  final framePayload = BytesBuilder();
  framePayload.addByte(0x00); // ISO-8859-1 encoding
  framePayload.add(mimeBytes);
  framePayload.addByte(0x00); // null-terminated MIME
  framePayload.addByte(0x03); // Front cover
  framePayload.addByte(0x00); // empty null-terminated description
  framePayload.add(imageBytes);
  final payloadBytes = framePayload.takeBytes();

  final tagBody = BytesBuilder();
  tagBody.add(ascii.encode('APIC'));
  tagBody.add([
    (payloadBytes.length >> 24) & 0xFF,
    (payloadBytes.length >> 16) & 0xFF,
    (payloadBytes.length >> 8) & 0xFF,
    payloadBytes.length & 0xFF,
  ]);
  tagBody.add([0x00, 0x00]); // flags
  tagBody.add(payloadBytes);
  final bodyBytes = tagBody.takeBytes();

  int s = bodyBytes.length;
  final syncSafe = [
    (s >> 21) & 0x7F,
    (s >> 14) & 0x7F,
    (s >> 7) & 0x7F,
    s & 0x7F,
  ];

  final out = BytesBuilder();
  out.add(ascii.encode('ID3'));
  out.add([0x03, 0x00, 0x00]); // v2.3.0, flags = 0
  out.add(syncSafe);
  out.add(bodyBytes);
  out.add(List<int>.filled(16, 0));
  return out.takeBytes();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('v1.5.5 Version Consistency Suite', () {
    test('All release artifacts strictly match v1.5.5+56', () {
      expect(AppConstants.version, '1.5.5');
      expect(AppConstants.buildNumber, 56);
      expect(AppConstants.fullVersion, '1.5.5+56');
      expect(AppConstants.releaseTag, 'v1.5.5');

      expect(File('pubspec.yaml').readAsStringSync(), contains('version: 1.5.5+56'));
      expect(
        File('metadata/com.taezeem.spotify_newpipe.spotify_newpipe.yml').readAsStringSync(),
        allOf(contains('CurrentVersion: 1.5.5'), contains('CurrentVersionCode: 56')),
      );
      expect(File('scripts/fetch_cloud_release.py').readAsStringSync(), contains("'v1.5.5'"));
      expect(
        File('README.md').readAsStringSync(),
        allOf(contains('v1.5.5'), contains('Sine-v1.5.5.apk'), contains('Build%2056')),
      );
      final html = File('index.html').readAsStringSync();
      expect(
        html,
        allOf(
          contains('v1.5.5'),
          contains('Sine-v1.5.5.apk'),
          contains('Build 56'),
          contains('"softwareVersion": "1.5.5"'),
        ),
      );
    });
  });

  group('v1.5.4 Background Playback from Recents Toggle & Persistence', () {
    test('stopOnTaskRemoved defaults to false (keep playing) and persists cleanly', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.init();
      expect(storage.loadStopOnTaskRemoved(), isFalse);

      await storage.saveStopOnTaskRemoved(true);
      expect(storage.loadStopOnTaskRemoved(), isTrue);

      await storage.saveStopOnTaskRemoved(false);
      expect(storage.loadStopOnTaskRemoved(), isFalse);
    });

    test('PlayerProvider syncs keepPlayingOnTaskRemoved to SineAudioHandler', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.init();
      final handler = SineAudioHandler();
      final player = PlayerProvider(handler, storage);
      addTearDown(player.dispose);

      expect(player.stopOnTaskRemoved, isFalse);
      expect(player.keepPlayingOnTaskRemoved, isTrue);
      expect(handler.stopOnTaskRemoved, isFalse);

      await player.setStopOnTaskRemoved(true);
      expect(player.stopOnTaskRemoved, isTrue);
      expect(player.keepPlayingOnTaskRemoved, isFalse);
      expect(handler.stopOnTaskRemoved, isTrue);
      expect(storage.loadStopOnTaskRemoved(), isTrue);
    });

    test('Settings backup omits OpenSubsonic password while storing preferLosslessServer & stopOnTaskRemoved', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.init();
      await storage.saveStopOnTaskRemoved(true);
      await storage.saveSubsonicConfig(
        url: 'https://navidrome.example.com',
        username: 'audiophile',
        password: 'super-secret-password',
        preferLossless: false,
      );

      final encoded = storage.exportSettingsJson();
      final decoded = jsonDecode(encoded) as Map<String, dynamic>;
      final settings = (decoded['settings'] as Map<String, dynamic>?) ?? decoded;
      expect(settings['stopOnTaskRemoved'], isTrue);
      expect(settings['preferLosslessServer'], isFalse);
      expect(encoded, isNot(contains('super-secret-password')));
    });
  });

  group('v1.5.4 Local Library Artwork Extraction & SongArtwork Rendering', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('sine_v154_art_');
      LocalArtworkExtractor.clearMemoryCacheForTest();
    });

    tearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    test('extractEmbeddedPictureBytes parses FLAC METADATA_BLOCK_PICTURE', () {
      final flacFile = File('${tempDir.path}${Platform.pathSeparator}track.flac');
      flacFile.writeAsBytesSync(_buildFlacWithPicture(_kTinyPng));

      final extracted = LocalArtworkExtractor.extractEmbeddedPictureBytes(flacFile);
      expect(extracted, isNotNull);
      expect(extracted, equals(_kTinyPng));
    });

    test('extractEmbeddedPictureBytes parses MP3 ID3v2.3 APIC frame', () {
      final mp3File = File('${tempDir.path}${Platform.pathSeparator}track.mp3');
      mp3File.writeAsBytesSync(_buildId3v23WithApic(_kTinyPng));

      final extracted = LocalArtworkExtractor.extractEmbeddedPictureBytes(mp3File);
      expect(extracted, isNotNull);
      expect(extracted, equals(_kTinyPng));
    });

    test('buildLocalArtUri encodes id, filePath, contentUri and albumId cleanly', () {
      final uri = LocalArtworkExtractor.buildLocalArtUri(
        id: 'local_42',
        contentUri: 'content://media/external/audio/media/42',
        filePath: '/storage/emulated/0/Music/test.flac',
        albumId: 99,
      );
      expect(uri, startsWith('sine-local-art://'));
      expect(LocalArtworkExtractor.isLocalArtworkScheme(uri), isTrue);
      final parsed = Uri.parse(uri);
      expect(parsed.queryParameters['albumId'], '99');
      expect(parsed.queryParameters['path'], '/storage/emulated/0/Music/test.flac');
    });

    testWidgets('SongArtwork and MiniPlayer render real local image files cleanly', (tester) async {
      final coverFile = File('${tempDir.path}${Platform.pathSeparator}cover.png');
      coverFile.writeAsBytesSync(_kTinyPng);

      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.init();
      final handler = SineAudioHandler();
      final player = PlayerProvider(handler, storage);

      player.seedQueueForTest(
        [
          Song(
            id: 'local_cover_test',
            title: 'Local FLAC Track',
            artist: 'Lossless Test Artist',
            duration: const Duration(minutes: 4),
            artworkUrl: coverFile.path,
            streamUrl: 'file://${coverFile.path}',
            source: 'device',
          ),
        ],
        currentIndex: 0,
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<PlayerProvider>.value(
          value: player,
          child: MaterialApp(
            theme: EmberTheme.darkTheme,
            home: Scaffold(
              body: Column(
                children: [
                  SongArtwork(
                    artworkUrl: coverFile.path,
                    width: 48,
                    height: 48,
                  ),
                  const MiniPlayer(),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(Image), findsAtLeastNWidgets(1));
      expect(find.text('Local FLAC Track'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      player.dispose();
      await tester.pump(const Duration(milliseconds: 600));
    });
  });

  group('v1.5.4 Lossless FLAC & ALAC Streaming Engine', () {
    test('describeSongCodec reports honest formats without fake badges', () {
      const flac24 = Song(
        id: 'f24',
        title: 'Master',
        artist: 'Artist',
        duration: Duration(minutes: 3),
        artworkUrl: '',
        streamUrl: 'https://example.com/a.flac',
        source: 'lossless_flac_24',
      );
      final spec24 = LosslessStreamService.describeSongCodec(flac24);
      expect(spec24.codec, 'FLAC');
      expect(spec24.label, contains('24-BIT FLAC'));
      expect(spec24.isLossless, isTrue);

      const alac = Song(
        id: 'alac1',
        title: 'Apple Lossless',
        artist: 'Artist',
        duration: Duration(minutes: 3),
        artworkUrl: '',
        streamUrl: 'https://example.com/song.alac',
        source: 'lossless_alac',
      );
      expect(LosslessStreamService.describeSongCodec(alac).codec, 'ALAC');
      expect(LosslessStreamService.describeSongCodec(alac).isLossless, isTrue);

      const localFlac = Song(
        id: 'lf1',
        title: 'Local',
        artist: 'Artist',
        duration: Duration(minutes: 3),
        artworkUrl: '',
        streamUrl: 'file:///Music/album/01.flac',
        source: 'device',
      );
      final localSpec = LosslessStreamService.describeSongCodec(localFlac);
      expect(localSpec.codec, 'FLAC');
      expect(localSpec.isLossless, isTrue);
      expect(localSpec.isLocal, isTrue);

      const ytOpus = Song(
        id: 'yt1',
        title: 'Stream',
        artist: 'Artist',
        duration: Duration(minutes: 3),
        artworkUrl: '',
        streamUrl: 'https://rr1.googlevideo.com/videoplayback?itag=251&mime=audio%2Fwebm',
      );
      final opusSpec = LosslessStreamService.describeSongCodec(ytOpus);
      expect(opusSpec.codec, 'OPUS');
      expect(opusSpec.isLossless, isFalse);
    });

    test('searchArchiveLossless parses FLAC, 24-bit FLAC & ALAC items via MockClient', () async {
      final client = MockClient((req) async {
        if (req.url.path == '/advancedsearch.php') {
          return http.Response(
            jsonEncode({
              'response': {
                'docs': [
                  {
                    'identifier': 'demo_lossless_album',
                    'title': 'Demo Lossless Album',
                    'creator': 'Open Artist',
                  },
                ],
              },
            }),
            200,
          );
        }
        if (req.url.path == '/metadata/demo_lossless_album') {
          return http.Response(
            jsonEncode({
              'metadata': {'creator': 'Open Artist'},
              'files': [
                {'name': '01_track.flac', 'format': 'Flac', 'title': 'Lossless One', 'length': '210'},
                {'name': '02_track.alac', 'format': 'Apple Lossless', 'title': 'Lossless Two', 'length': '03:45'},
                {'name': '03_lossy.mp3', 'format': 'VBR MP3', 'title': 'Skip Me', 'length': '180'},
              ],
            }),
            200,
          );
        }
        return http.Response('not found', 404);
      });

      final results = await LosslessStreamService.searchArchiveLossless(
        'ambient',
        client: client,
      );
      expect(results, hasLength(2));
      expect(results[0].source, 'lossless_flac');
      expect(results[0].title, 'Lossless One');
      expect(results[1].source, 'lossless_alac');
      expect(results[1].title, 'Lossless Two');
      expect(results[1].duration, const Duration(minutes: 3, seconds: 45));
    });

    test('OpenSubsonic ping & search3 return authenticated raw FLAC stream URLs', () async {
      final client = MockClient((req) async {
        if (req.url.path.endsWith('/rest/ping.view')) {
          expect(req.url.queryParameters['u'], 'listener');
          expect(req.url.queryParameters['t'], isNotEmpty);
          expect(req.url.queryParameters['s'], isNotEmpty);
          return http.Response(
            jsonEncode({
              'subsonic-response': {
                'status': 'ok',
                'type': 'navidrome',
                'serverVersion': '0.53.3',
              },
            }),
            200,
          );
        }
        if (req.url.path.endsWith('/rest/search3.view')) {
          return http.Response(
            jsonEncode({
              'subsonic-response': {
                'status': 'ok',
                'searchResult3': {
                  'song': [
                    {
                      'id': 'nav-101',
                      'title': 'Midnight Master',
                      'artist': 'Studio Quartet',
                      'duration': 240,
                      'suffix': 'flac',
                      'contentType': 'audio/flac',
                      'coverArt': 'al-55',
                    },
                  ],
                },
              },
            }),
            200,
          );
        }
        return http.Response('bad path', 404);
      });

      final ping = await LosslessStreamService.pingSubsonicServer(
        baseUrl: 'https://music.example.org',
        username: 'listener',
        password: 'secret',
        client: client,
      );
      expect(ping.ok, isTrue);
      expect(ping.message, contains('navidrome'));

      final tracks = await LosslessStreamService.searchSubsonicLossless(
        'midnight',
        baseUrl: 'https://music.example.org',
        username: 'listener',
        password: 'secret',
        client: client,
      );
      expect(tracks, hasLength(1));
      expect(tracks.first.source, 'subsonic_flac');
      expect(tracks.first.streamUrl, contains('/rest/stream.view'));
      expect(tracks.first.streamUrl, contains('format=raw'));
      expect(tracks.first.streamUrl, contains('maxBitRate=0'));
      expect(tracks.first.artworkUrl, contains('/rest/getCoverArt.view'));
    });

    test('StreamResolverService routes direct FLAC/ALAC URLs without YouTube lookup', () async {
      const flacUrl = 'https://stream.radioparadise.com/flacm';
      const flacSong = Song(
        id: 'flac_radio_rp_main',
        title: 'Radio Paradise — Main Mix',
        artist: 'Radio Paradise',
        duration: Duration.zero,
        artworkUrl: '',
        streamUrl: flacUrl,
        source: 'lossless_flac',
      );
      final candidates = await StreamResolverService.resolvePlayableStreamCandidates(flacSong);
      expect(candidates, contains(flacUrl));
      expect(LosslessStreamService.isDirectAudioStreamUrl(flacUrl), isTrue);
    });
  });

  group('v1.5.4 Editorial UI Refinement Guards', () {
    test('Removes fake codec badge spam, neon banners & AI-buzzword copy', () {
      final homeSrc = File('lib/screens/tabs/pulsepipe_home_tab.dart').readAsStringSync();
      final searchSrc = File('lib/screens/tabs/pulsepipe_search_tab.dart').readAsStringSync();
      final nowPlayingSrc = File('lib/screens/now_playing_screen.dart').readAsStringSync();
      final settingsSrc = File('lib/screens/settings_screen.dart').readAsStringSync();
      final librarySrc = File('lib/screens/tabs/pulsepipe_library_tab.dart').readAsStringSync();

      expect(homeSrc, isNot(contains('Scroll down for infinite tracks streaming via NewPipe')));
      expect(homeSrc, contains("'Lossless FLAC'"));
      expect(homeSrc, contains('SongArtwork('));

      expect(searchSrc, isNot(contains('Sine Hi-Fi')));
      expect(searchSrc, isNot(contains("'Opus HQ'")));
      expect(searchSrc, contains('Lossless (FLAC / ALAC)'));
      expect(searchSrc, contains('SongArtwork('));

      expect(nowPlayingSrc, isNot(contains('AI Karaoke Active')));
      expect(nowPlayingSrc, isNot(contains('AI Acapella Active')));
      expect(nowPlayingSrc, contains('SongArtwork('));
      expect(nowPlayingSrc, contains('describeSongCodec'));

      expect(settingsSrc, isNot(contains('Lossless/HD')));
      expect(settingsSrc, isNot(contains('Exclusive world-record SDR neural space')));
      expect(settingsSrc, isNot(contains('Automatic SOTA')));
      expect(settingsSrc, contains('Keep Playing When Closed from Recents'));
      expect(settingsSrc, contains('Lossless Streaming (FLAC / ALAC)'));
      expect(settingsSrc, contains('Opus 48 kHz / AAC'));

      expect(librarySrc, contains('SongArtwork('));
      expect(librarySrc, contains('Play Direct Stream URL (FLAC / ALAC)'));
    });
  });
}
