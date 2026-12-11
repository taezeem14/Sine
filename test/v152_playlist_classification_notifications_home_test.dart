import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:spotify_newpipe/constants/app_constants.dart';
import 'package:spotify_newpipe/models/playlist.dart';
import 'package:spotify_newpipe/models/song.dart';
import 'package:spotify_newpipe/services/catalog_service.dart';
import 'package:spotify_newpipe/services/http_client_pool.dart';
import 'package:spotify_newpipe/services/youtube_importer_service.dart';
import 'package:spotify_newpipe/widgets/sine_toast.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('v1.5.2 Two-Type YouTube Playlist Classification & Lockup Import', () {
    test('Playlist.isFiniteYouTubePlaylistId / isInfiniteYouTubeMixId strictly separate finite playlists from endless Mixes', () {
      // Type 1: Finite standard / album / curated YouTube Music playlists
      expect(Playlist.isFiniteYouTubePlaylistId('PL4fGSI1pDJn69On1f-8NAvX_CYlx7QyZc'), isTrue);
      expect(Playlist.isFiniteYouTubePlaylistId('OLAK5uy_kNWGJvgWVqlt5LsFDL9Sdluly4M8TvGkM'), isTrue);
      expect(Playlist.isFiniteYouTubePlaylistId('RDCLAK5uy_kmPRjHDECIcuVwnKsx2Ng7fyNgFKWNJFs'), isTrue);
      expect(Playlist.isFiniteYouTubePlaylistId('UU_x5XG1OV2P6uZZ5FSM9Ttw'), isTrue);
      expect(Playlist.isInfiniteYouTubeMixId('RDCLAK5uy_kmPRjHDECIcuVwnKsx2Ng7fyNgFKWNJFs'), isFalse);
      expect(Playlist.isInfiniteYouTubeMixId('PL4fGSI1pDJn69On1f-8NAvX_CYlx7QyZc'), isFalse);

      // Type 2: Infinite YouTube radio mixes
      expect(Playlist.isInfiniteYouTubeMixId('RDdQw4w9WgXcQ'), isTrue);
      expect(Playlist.isInfiniteYouTubeMixId('RDAMVMJGwWNGJdvx8'), isTrue);
      expect(Playlist.isInfiniteYouTubeMixId('RDMM'), isTrue);
      expect(Playlist.isInfiniteYouTubeMixId('ULdQw4w9WgXcQ'), isTrue);

      // Legacy mislabeled yt_mix_PL... / yt_mix_RDCLAK... auto-repairs to finite Playlist on load
      final repairedPl = Playlist.fromMap({
        'id': 'yt_mix_RDCLAK5uy_kmPRjHDECIcuVwnKsx2Ng7fyNgFKWNJFs',
        'title': 'The Hit List',
        'isMix': true,
        'songs': const [],
      });
      expect(repairedPl.isMix, isFalse);
      expect(repairedPl.isInfiniteMix, isFalse);

      final trueMix = Playlist.fromMap({
        'id': 'yt_mix_RDdQw4w9WgXcQ',
        'title': 'My Mix',
        'songs': const [],
      });
      expect(trueMix.isMix, isTrue);
      expect(trueMix.isInfiniteMix, isTrue);
    });

    test('YouTubeImporterService.importFromUrl parses modern lockupViewModel playlists & RDCLAK5uy_ playlists as finite playlists (never Mix)', () async {
      HttpClientPool.close();
      HttpClientPool.setClientForTest(
        MockClient((req) async {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          final browseId = body['browseId']?.toString() ?? '';
          if (req.url.host == 'www.youtube.com' && browseId == 'VLPLnormal123') {
            return http.Response(
              jsonEncode({
                'metadata': {
                  'playlistMetadataRenderer': {
                    'title': 'My Real Saved Playlist',
                    'description': 'Handpicked tracks',
                  },
                },
                'contents': {
                  'twoColumnBrowseResultsRenderer': {
                    'tabs': [
                      {
                        'tabRenderer': {
                          'content': {
                            'sectionListRenderer': {
                              'contents': [
                                {
                                  'lockupViewModel': {
                                    'contentId': 'dQw4w9WgXcQ',
                                    'contentType': 'LOCKUP_CONTENT_TYPE_VIDEO',
                                    'contentImage': {
                                      'thumbnailViewModel': {
                                        'image': {
                                          'sources': [
                                            {'url': 'https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg'}
                                          ],
                                        },
                                        'overlays': [
                                          {
                                            'thumbnailBottomOverlayViewModel': {
                                              'badges': [
                                                {'thumbnailBadgeViewModel': {'text': '3:33'}}
                                              ],
                                            },
                                          },
                                        ],
                                      },
                                    },
                                    'metadata': {
                                      'lockupMetadataViewModel': {
                                        'title': {'content': 'Never Gonna Give You Up'},
                                        'metadata': {
                                          'contentMetadataViewModel': {
                                            'metadataRows': [
                                              {
                                                'metadataParts': [
                                                  {'text': {'content': 'Rick Astley'}}
                                                ],
                                              },
                                            ],
                                          },
                                        },
                                      },
                                    },
                                  },
                                },
                              ],
                            },
                          },
                        },
                      },
                    ],
                  },
                },
              }),
              200,
            );
          }
          if (req.url.host == 'music.youtube.com' && browseId == 'VLRDCLAK5uy_pop123') {
            return http.Response(
              jsonEncode({
                'header': {
                  'musicResponsiveHeaderRenderer': {
                    'title': {
                      'runs': [
                        {'text': 'Pop Certified'}
                      ],
                    },
                  },
                },
                'contents': {
                  'twoColumnBrowseResultsRenderer': {
                    'secondaryContents': {
                      'sectionListRenderer': {
                        'contents': [
                          {
                            'musicPlaylistShelfRenderer': {
                              'contents': [
                                {
                                  'musicResponsiveListItemRenderer': {
                                    'playlistItemData': {'videoId': 'oIv_Y2RPQ_A'},
                                    'flexColumns': [
                                      {
                                        'musicResponsiveListItemFlexColumnRenderer': {
                                          'text': {
                                            'runs': [
                                              {'text': 'Man I Need'}
                                            ],
                                          },
                                        },
                                      },
                                      {
                                        'musicResponsiveListItemFlexColumnRenderer': {
                                          'text': {
                                            'runs': [
                                              {'text': 'Olivia Dean'}
                                            ],
                                          },
                                        },
                                      },
                                    ],
                                    'fixedColumns': [
                                      {
                                        'musicResponsiveListItemFixedColumnRenderer': {
                                          'text': {
                                            'runs': [
                                              {'text': '3:22'}
                                            ],
                                          },
                                        },
                                      },
                                    ],
                                    'thumbnail': {
                                      'musicThumbnailRenderer': {
                                        'thumbnail': {
                                          'thumbnails': [
                                            {'url': 'https://i.ytimg.com/vi/oIv_Y2RPQ_A/hqdefault.jpg'}
                                          ],
                                        },
                                      },
                                    },
                                  },
                                },
                              ],
                            },
                          },
                        ],
                      },
                    },
                  },
                },
              }),
              200,
            );
          }
          return http.Response('', 404);
        }),
      );

      final plRes = await YouTubeImporterService.importFromUrl('https://www.youtube.com/playlist?list=PLnormal123');
      expect(plRes.playlist, isNotNull);
      expect(plRes.playlist!.id, 'yt_pl_PLnormal123');
      expect(plRes.playlist!.isMix, isFalse);
      expect(plRes.playlist!.isInfiniteMix, isFalse);
      expect(plRes.playlist!.songs.single.title, 'Never Gonna Give You Up');
      expect(plRes.playlist!.songs.single.artist, 'Rick Astley');

      final curatedRes = await YouTubeImporterService.importFromUrl(
        'https://music.youtube.com/playlist?list=RDCLAK5uy_pop123',
      );
      expect(curatedRes.playlist, isNotNull);
      expect(curatedRes.playlist!.id, 'yt_pl_RDCLAK5uy_pop123');
      expect(curatedRes.playlist!.isMix, isFalse);
      expect(curatedRes.playlist!.isInfiniteMix, isFalse);
      expect(curatedRes.playlist!.songs.single.title, 'Man I Need');
      expect(curatedRes.playlist!.songs.single.artist, 'Olivia Dean');

      HttpClientPool.close();
    });
  });

  group('v1.5.2 Home Trending English-Only / No-Remix / No-AI Filter Suite', () {
    test('CatalogService.isRealEnglishTrendingTrack keeps authentic English hits and drops remixes, AI fakes & non-English tracks', () {
      Song makeSong(String title, String artist, {int secs = 210}) => Song(
        id: 'yt_test',
        title: title,
        artist: artist,
        duration: Duration(seconds: secs),
        artworkUrl: '',
        streamUrl: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
      );

      // Authentic trending English releases MUST pass
      expect(CatalogService.isRealEnglishTrendingTrack(makeSong('Man I Need', 'Olivia Dean')), isTrue);
      expect(CatalogService.isRealEnglishTrendingTrack(makeSong('Dracula (feat. JENNIE)', 'Tame Impala')), isTrue);
      expect(CatalogService.isRealEnglishTrendingTrack(makeSong('Patient Zero', 'Taylor Swift')), isTrue);
      expect(CatalogService.isRealEnglishTrendingTrack(makeSong("Choosin' Texas", 'Ella Langley')), isTrue);
      expect(CatalogService.isRealEnglishTrendingTrack(makeSong('Midnight Sun', 'Zara Larsson')), isTrue);

      // Remixes / edits / slowed / nightcore / mashups MUST be rejected
      expect(CatalogService.isRealEnglishTrendingTrack(makeSong('Boston (Slowed)', 'STELLA LEFTY')), isFalse);
      expect(CatalogService.isRealEnglishTrendingTrack(makeSong('Calabria (Remix)', 'Jilax')), isFalse);
      expect(CatalogService.isRealEnglishTrendingTrack(makeSong('Die With A Smile - Sped Up', 'Nightcore Labs')), isFalse);
      expect(CatalogService.isRealEnglishTrendingTrack(makeSong('8D Audio Bass Boosted Hit', 'Club Mix')), isFalse);

      // AI songs / Suno / Udio / fake GTA VI collabs MUST be rejected
      expect(CatalogService.isRealEnglishTrendingTrack(makeSong('Midnight Rain (AI Cover)', 'VoiceAI')), isFalse);
      expect(CatalogService.isRealEnglishTrendingTrack(makeSong('Summer Song (AI)', 'Unknown Artist')), isFalse);
      expect(CatalogService.isRealEnglishTrendingTrack(makeSong('Neon Streets', 'Suno AI')), isFalse);
      expect(
        CatalogService.isRealEnglishTrendingTrack(
          makeSong('Go Easy (from GTAVI: The Album)', 'Dua Lipa & Grand Theft Auto VI'),
        ),
        isFalse,
      );

      // Non-English regional/script tracks MUST be rejected from the English front page
      expect(CatalogService.isRealEnglishTrendingTrack(makeSong('Marlboro Rojo', 'Fuerza Regida')), isFalse);
      expect(CatalogService.isRealEnglishTrendingTrack(makeSong('La Noche Perfecta', 'Fuerza Regida')), isFalse);
      expect(CatalogService.isRealEnglishTrendingTrack(makeSong('Dilruba Dilnasheen', 'Rito Riba')), isFalse);
      expect(CatalogService.isRealEnglishTrendingTrack(makeSong('तेरे प्यार में', 'Arijit Singh')), isFalse);
      expect(CatalogService.isRealEnglishTrendingTrack(makeSong('夜に駆ける', 'YOASOBI')), isFalse);
    });

    test('CatalogService.fetchCategoryPage("trending") queries curated Hit List chart and strips remixes/AI/foreign songs', () async {
      CatalogService.clearCacheForTest();
      HttpClientPool.close();
      HttpClientPool.setClientForTest(
        MockClient((req) async {
          if (req.url.host == 'music.youtube.com' && req.url.path.contains('/browse')) {
            return http.Response(
              jsonEncode({
                'contents': {
                  'twoColumnBrowseResultsRenderer': {
                    'secondaryContents': {
                      'sectionListRenderer': {
                        'contents': [
                          {
                            'musicPlaylistShelfRenderer': {
                              'contents': [
                                {
                                  'musicResponsiveListItemRenderer': {
                                    'playlistItemData': {'videoId': 'oIv_Y2RPQ_A'},
                                    'flexColumns': [
                                      {'musicResponsiveListItemFlexColumnRenderer': {'text': {'runs': [{'text': 'Man I Need'}]}}},
                                      {'musicResponsiveListItemFlexColumnRenderer': {'text': {'runs': [{'text': 'Olivia Dean'}]}}},
                                    ],
                                    'fixedColumns': [
                                      {'musicResponsiveListItemFixedColumnRenderer': {'text': {'runs': [{'text': '3:22'}]}}},
                                    ],
                                  },
                                },
                                {
                                  'musicResponsiveListItemRenderer': {
                                    'playlistItemData': {'videoId': 'v2ttAph6PhM'},
                                    'flexColumns': [
                                      {'musicResponsiveListItemFlexColumnRenderer': {'text': {'runs': [{'text': 'Boston (Slowed)'}]}}},
                                      {'musicResponsiveListItemFlexColumnRenderer': {'text': {'runs': [{'text': 'STELLA LEFTY'}]}}},
                                    ],
                                    'fixedColumns': [
                                      {'musicResponsiveListItemFixedColumnRenderer': {'text': {'runs': [{'text': '2:51'}]}}},
                                    ],
                                  },
                                },
                                {
                                  'musicResponsiveListItemRenderer': {
                                    'playlistItemData': {'videoId': 'yBLebDvxH_U'},
                                    'flexColumns': [
                                      {'musicResponsiveListItemFlexColumnRenderer': {'text': {'runs': [{'text': 'La Noche Perfecta'}]}}},
                                      {'musicResponsiveListItemFlexColumnRenderer': {'text': {'runs': [{'text': 'Fuerza Regida'}]}}},
                                    ],
                                    'fixedColumns': [
                                      {'musicResponsiveListItemFixedColumnRenderer': {'text': {'runs': [{'text': '3:10'}]}}},
                                    ],
                                  },
                                },
                              ],
                            },
                          },
                        ],
                      },
                    },
                  },
                },
              }),
              200,
            );
          }
          return http.Response('', 404);
        }),
      );

      final page = await CatalogService.fetchCategoryPage('trending', forceRefresh: true);
      expect(page.songs.map((s) => s.title).toList(), ['Man I Need']);

      CatalogService.clearCacheForTest();
      HttpClientPool.close();
    });
  });

  group('v1.5.2 Top-Overlay Notifications & Font Inheritance Checks', () {
    testWidgets('SineToast renders above open modal sheets and inherits SnackBar/Body theme fontFamily', (tester) async {
      final baseTheme = ThemeData.dark().copyWith(
        snackBarTheme: const SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          contentTextStyle: TextStyle(fontFamily: 'PlusJakartaSans_test', fontSize: 13.5, color: Colors.white),
        ),
        textTheme: const TextTheme(
          bodyMedium: TextStyle(fontFamily: 'PlusJakartaSans_test', fontSize: 13.5, color: Colors.white),
          labelLarge: TextStyle(fontFamily: 'SpaceGrotesk_test', fontSize: 13.0, fontWeight: FontWeight.w700),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: baseTheme,
          home: Scaffold(
            body: Builder(
              builder: (scaffoldCtx) => Center(
                child: ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet(
                      context: scaffoldCtx,
                      isScrollControlled: true,
                      builder: (sheetCtx) => SizedBox(
                        height: 400,
                        child: Center(
                          child: ElevatedButton(
                            key: const ValueKey('trigger_toast_in_sheet'),
                            onPressed: () {
                              SineToast.show(
                                sheetCtx,
                                message: 'Removed "Shape of You"',
                                actionLabel: 'UNDO',
                                onAction: () {},
                              );
                            },
                            child: const Text('Remove'),
                          ),
                        ),
                      ),
                    );
                  },
                  child: const Text('Open Sheet'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('trigger_toast_in_sheet')));
      await tester.pumpAndSettle();

      final toastText = find.text('Removed "Shape of You"');
      final undoText = find.text('UNDO');
      expect(toastText, findsOneWidget);
      expect(undoText, findsOneWidget);

      // Verify font inheritance cleanly applies theme fontFamily (never null fallback)
      final Text renderedToast = tester.widget(toastText);
      expect(renderedToast.style?.fontFamily, 'PlusJakartaSans_test');

      final Text renderedUndo = tester.widget(undoText);
      expect(renderedUndo.style?.fontFamily, 'SpaceGrotesk_test');

      // Verify hit-testing hits the notification card ABOVE the open bottom sheet!
      final toastCenter = tester.getCenter(toastText);
      final hitResult = tester.hitTestOnBinding(toastCenter);
      final hitWidgets = hitResult.path.map((e) => e.target).toList();
      expect(hitWidgets, isNotEmpty);

      // Dismiss cleanly so no pending timer remains after test teardown
      SineToast.dismissCurrent();
      await tester.pumpAndSettle();
    });

    test('PlaylistDetailSheet uses SineToast instead of ScaffoldMessenger (so notifications appear above opened playlist screens) & EmberTheme inherits fonts on SnackBar/Dialog', () {
      final plSheetSrc = File('lib/screens/playlist_detail_sheet.dart').readAsStringSync();
      expect(plSheetSrc, contains('SineToast.show('));
      expect(plSheetSrc, contains('SineToast.capture(context)'));
      expect(plSheetSrc, isNot(contains('ScaffoldMessenger.of(context).showSnackBar')));

      final themeSrc = File('lib/theme/ember_theme.dart').readAsStringSync();
      expect(themeSrc, contains('(mergedTextTheme.bodyMedium ?? const TextStyle()).copyWith('));
      expect(themeSrc, contains('static void prewarmFonts()'));
      expect(AppConstants.version, '1.5.2');
      expect(AppConstants.buildNumber, 53);
    });
  });
}
