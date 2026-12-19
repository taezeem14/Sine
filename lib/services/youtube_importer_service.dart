import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart' hide Playlist;
import '../models/song.dart';
import '../models/playlist.dart';
import 'http_client_pool.dart';
import 'piped_service.dart';
import 'log_service.dart';
import 'youtube_cipher_service.dart';

enum YouTubeImportType { video, playlist, unknown }

class YouTubeImportResult {
  final YouTubeImportType type;
  final Song? song;
  final Playlist? playlist;
  final String? error;

  const YouTubeImportResult({
    required this.type,
    this.song,
    this.playlist,
    this.error,
  });
}

class MixContinuationResult {
  final List<Song> songs;
  final String? continuationToken;
  final String? nextVideoId;
  final String? nextParams;

  const MixContinuationResult({
    required this.songs,
    this.continuationToken,
    this.nextVideoId,
    this.nextParams,
  });
}

class YouTubePageResult {
  final List<Song> songs;
  final String? continuationToken;
  final String? title;
  final String? description;
  final String? coverUrl;

  const YouTubePageResult({
    required this.songs,
    this.continuationToken,
    this.title,
    this.description,
    this.coverUrl,
  });
}

class YouTubeImporterService {
  static YouTubeImportType detectUrlType(String url) {
    final clean = url.trim();
    if (clean.contains('list=') || clean.contains('/playlist')) {
      return YouTubeImportType.playlist;
    }
    if (clean.contains('watch?v=') || clean.contains('youtu.be/') || clean.contains('/shorts/')) {
      return YouTubeImportType.video;
    }
    return YouTubeImportType.unknown;
  }

  static String? extractVideoId(String url) {
    try {
      return VideoId.parseVideoId(url.trim());
    } catch (_) {
      final regExp = RegExp(r'(?:v=|\/)([0-9A-Za-z_-]{11})');
      final match = regExp.firstMatch(url);
      return match?.group(1);
    }
  }

  static String? extractPlaylistId(String url) {
    try {
      return PlaylistId.parsePlaylistId(url.trim());
    } catch (_) {
      final regExp = RegExp(r'list=([0-9A-Za-z_-]+)');
      final match = regExp.firstMatch(url);
      return match?.group(1);
    }
  }

  static Duration parseDurationText(String? text) {
    if (text == null || text.trim().isEmpty) {
      return const Duration(minutes: 3, seconds: 30);
    }
    final parts = text.trim().split(':');
    try {
      if (parts.length == 3) {
        return Duration(
          hours: int.parse(parts[0]),
          minutes: int.parse(parts[1]),
          seconds: int.parse(parts[2]),
        );
      } else if (parts.length == 2) {
        return Duration(
          minutes: int.parse(parts[0]),
          seconds: int.parse(parts[1]),
        );
      }
    } catch (_) {}
    return const Duration(minutes: 3, seconds: 30);
  }

  static final YoutubeExplode _yt = YoutubeExplode();
  static const int _maxCacheEntries = 100;
  static final Map<String, ({List<String> urls, DateTime cachedAt})> _streamCache = {};

  static void _cacheStreams(String cleanId, List<String> urls) {
    if (_streamCache.length >= _maxCacheEntries) {
      _streamCache.remove(_streamCache.keys.first);
    }
    _streamCache[cleanId] = (urls: List.from(urls), cachedAt: DateTime.now());
  }

  /// Invalidate cached stream URLs for a video ID if playback fails
  static void invalidateCache(String videoId) {
    final cleanId = videoId.replaceFirst('yt_', '').trim();
    _streamCache.remove(cleanId);
    _streamCache.remove('${cleanId}_high');
    _streamCache.remove('${cleanId}_medium');
    _streamCache.remove('${cleanId}_dataSaver');
    _streamCache.remove('${cleanId}_mp4');
  }

  /// Clears all stream caches across the application
  static void clearAllCaches() {
    _streamCache.clear();
    _streamPlaybackHeaders.clear();
    _stickyFastClientKey = null;
  }

  /// Resets fast InnerTube state including cached visitorData (used in tests).
  @visibleForTesting
  static void resetFastExtractorStateForTest() {
    _streamCache.clear();
    _streamPlaybackHeaders.clear();
    _cachedVisitorData = null;
    _visitorDataFetchedAt = null;
    _stickyFastClientKey = null;
    _visitorDataInFlight = null;
  }

  /// Safely extracts text from InnerTube runs or simpleText maps
  static String? _extractText(dynamic obj) {
    if (obj is! Map) return null;
    final runs = obj['runs'];
    if (runs is List && runs.isNotEmpty && runs.first is Map) {
      return runs.first['text'] as String?;
    }
    return obj['simpleText'] as String?;
  }

  /// Smart YouTube metadata cleaner: accurately extracts song title & artist,
  /// correcting for inverted "Title - Artist" vs "Artist - Title", stripping YouTube topic/VEVO suffixes,
  /// and handling quotes or "by" patterns.
  static ({String cleanTitle, String cleanArtist, String searchQuery}) parseYouTubeMetadata(String rawTitle, String rawAuthor) {
    // 1. Clean author / channel name
    String cleanAuthor = rawAuthor.trim();
    // Strip " - Topic", " (Topic)", " Topic"
    cleanAuthor = cleanAuthor.replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), '').trim();
    cleanAuthor = cleanAuthor.replaceAll(RegExp(r'\s*\(Topic\)$', caseSensitive: false), '').trim();
    cleanAuthor = cleanAuthor.replaceAll(RegExp(r'\s+Topic$', caseSensitive: false), '').trim();

    // Strip "VEVO" / "vevo" suffix
    if (cleanAuthor.toLowerCase().endsWith('vevo') && cleanAuthor.length > 4) {
      cleanAuthor = cleanAuthor.substring(0, cleanAuthor.length - 4).trim();
    }
    // Strip " Official Channel", " Official"
    cleanAuthor = cleanAuthor.replaceAll(RegExp(r'\s*Official(\s+Channel)?$', caseSensitive: false), '').trim();

    // Strip generic YouTube channel names
    final lowerAuthor = cleanAuthor.toLowerCase();
    final isPublisherOrCurator = lowerAuthor.contains('records') ||
        lowerAuthor.contains('record') ||
        lowerAuthor.contains('series') ||
        lowerAuthor.contains('studio') ||
        lowerAuthor.contains('studios') ||
        lowerAuthor.contains('company') ||
        lowerAuthor.contains('label') ||
        lowerAuthor.contains('nation') ||
        lowerAuthor.contains('clouds') ||
        lowerAuthor.contains('chill') ||
        lowerAuthor.contains('entertainment') ||
        lowerAuthor.contains('media') ||
        lowerAuthor.contains('lofi') ||
        lowerAuthor.contains('slowed') ||
        lowerAuthor.contains('reverb') ||
        lowerAuthor.contains('vibes') ||
        lowerAuthor.contains('edits') ||
        cleanAuthor == 'YouTube' ||
        cleanAuthor == 'Unknown Artist';

    // 2. Initial title cleaning (strip common YouTube junk: official video, audio, 4K, visualizer, etc.)
    var t = rawTitle
        .replaceAll(RegExp(r'\((?:official\s*(?:music\s*)?video|official\s*audio|lyrics?|hd|4k|visualizer|remastered|prod\.|video|audio).*?\)', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[(?:official\s*(?:music\s*)?video|official\s*audio|lyrics?|hd|4k|visualizer|remastered|prod\.|video|audio).*?\]', caseSensitive: false), '')
        .trim();

    String? pipeArtist;
    if (t.contains('|')) {
      final segments = t.split('|').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
      for (int i = 1; i < segments.length; i++) {
        final seg = segments[i];
        final singerMatch = RegExp(r'^(?:singers?|artist|vocals?|performed\s+by|sung\s+by|music|feat\.?|ft\.?)\s*[:\-]?\s*(.+)$', caseSensitive: false).firstMatch(seg);
        if (singerMatch != null) {
          pipeArtist = singerMatch.group(1)?.trim();
          break;
        } else if (cleanAuthor.isNotEmpty && !isPublisherOrCurator && seg.toLowerCase().contains(cleanAuthor.toLowerCase())) {
          pipeArtist = cleanAuthor;
          break;
        }
      }
      if (pipeArtist == null && isPublisherOrCurator && segments.length >= 2) {
        final lastSeg = segments.last;
        if (!lastSeg.toLowerCase().contains('official') && !lastSeg.toLowerCase().contains('video')) {
          pipeArtist = lastSeg;
        }
      }
      t = segments.isNotEmpty ? segments.first : t;
    }

    String candidateArtist = pipeArtist ?? '';
    String candidateTitle = t;

    // Check for "Title" by Artist pattern
    final byMatch = RegExp(r'^(.*?)\s+by\s+(.*?)$', caseSensitive: false).firstMatch(t);
    final delimiterMatch = RegExp(r'\s+[-–—:]\s*|\s*[-–—:]\s+').firstMatch(t);
    if (byMatch != null) {
      candidateTitle = byMatch.group(1)?.trim() ?? t;
      candidateArtist = byMatch.group(2)?.trim() ?? '';
    } else if (delimiterMatch != null) {
      final partA = t.substring(0, delimiterMatch.start).trim();
      final partB = t.substring(delimiterMatch.end).trim();

      if (partA.isNotEmpty && partB.isNotEmpty) {

        // Check if one of the parts is enclosed in quotes -> Quotes ALWAYS indicate Title
        final aQuoted = (partA.startsWith('"') && partA.endsWith('"')) ||
            (partA.startsWith('“') && partA.endsWith('”')) ||
            (partA.startsWith("'") && partA.endsWith("'"));
        final bQuoted = (partB.startsWith('"') && partB.endsWith('"')) ||
            (partB.startsWith('“') && partB.endsWith('”')) ||
            (partB.startsWith("'") && partB.endsWith("'"));

        if (aQuoted && !bQuoted) {
          // "Song Title" - Artist
          candidateTitle = partA;
          candidateArtist = partB;
        } else if (bQuoted && !aQuoted) {
          // Artist - "Song Title"
          candidateArtist = partA;
          candidateTitle = partB;
        } else {
          // Compare both parts against cleanAuthor (if cleanAuthor is an artist)
          final normAuthor = cleanAuthor.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
          final normA = partA.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
          final normB = partB.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

          final matchA = normAuthor.length >= 3 && (normA == normAuthor || normA.contains(normAuthor) || normAuthor.contains(normA));
          final matchB = normAuthor.length >= 3 && (normB == normAuthor || normB.contains(normAuthor) || normAuthor.contains(normB));

          if (matchB && !matchA) {
            // "Song Title - Artist" format! e.g. "Blinding Lights - The Weeknd"
            candidateTitle = partA;
            candidateArtist = partB;
          } else if (matchA && !matchB) {
            // Standard "Artist - Song Title" format! e.g. "The Weeknd - Blinding Lights"
            candidateArtist = partA;
            candidateTitle = partB;
          } else {
            // Check if one part has movie/soundtrack indicators
            final bHasMovieIndicators = RegExp(r'\b(from\s+["“\x27]?|movie|film|soundtrack|ost|brahm[aā]stra|aashiqui|jawan|animal|pathaan|kabir\s+singh|pushpa)\b', caseSensitive: false).hasMatch(partB);
            final aHasMovieIndicators = RegExp(r'\b(from\s+["“\x27]?|movie|film|soundtrack|ost|brahm[aā]stra|aashiqui|jawan|animal|pathaan|kabir\s+singh|pushpa)\b', caseSensitive: false).hasMatch(partA);

            if (bHasMovieIndicators && !aHasMovieIndicators) {
              candidateTitle = partA;
              candidateArtist = pipeArtist ?? (cleanAuthor.isNotEmpty && !isPublisherOrCurator ? cleanAuthor : '');
            } else if (aHasMovieIndicators && !bHasMovieIndicators) {
              candidateTitle = partB;
              candidateArtist = pipeArtist ?? (cleanAuthor.isNotEmpty && !isPublisherOrCurator ? cleanAuthor : '');
            } else {
              // Community / Curator Upload check:
              // Curator channels (lofi, slowed, reverb, studio, edits, records) or titles with audio modifiers
              // almost universally use "Song Title - Artist" (e.g. "Wishes - Hasan Raheem", "Heat Waves - Glass Animals")
              final isCuratorOrRemix = isPublisherOrCurator ||
                  RegExp(r'\b(slowed|reverb|lofi|remix|speed\s*up|sped\s*up|nightcore|flip|edit)\b', caseSensitive: false).hasMatch(rawTitle) ||
                  RegExp(r'\b(slowed|reverb|lofi|remix|speed\s*up|sped\s*up|nightcore|flip|edit)\b', caseSensitive: false).hasMatch(cleanAuthor);

              if (isCuratorOrRemix) {
                // Song Title - Artist format
                candidateTitle = partA;
                candidateArtist = partB;
              } else {
                // Check if one part has explicit title keywords like "Song", "Audio", "Official"
                final aHasTitleKeywords = RegExp(r'\b(song|track|audio|theme|remix|acoustic|live|cover|version)\b', caseSensitive: false).hasMatch(partA);
                final bHasTitleKeywords = RegExp(r'\b(song|track|audio|theme|remix|acoustic|live|cover|version)\b', caseSensitive: false).hasMatch(partB);

                if (aHasTitleKeywords && !bHasTitleKeywords) {
                  candidateTitle = partA;
                  candidateArtist = partB;
                } else {
                  // Default to standard "Artist - Title"
                  candidateArtist = partA;
                  candidateTitle = partB;
                }
              }
            }
          }
        }
      }
    }

    // 3. Fallback artist assignment if title had no delimiter
    String finalArtist = candidateArtist
        .replaceAll(RegExp(r'\(.*\)|\[.*\]', caseSensitive: false), '')
        .trim();
    if (finalArtist.isEmpty && cleanAuthor.isNotEmpty && !isPublisherOrCurator) {
      finalArtist = cleanAuthor.trim();
    }

    // 4. Polish title: strip outer quotes and remaining bracketed video tags
    String finalTitle = candidateTitle
        .replaceAll(RegExp(r'^["“\x27]|["”\x27]$'), '')
        .replaceAll(RegExp(r'\(.*?\)|\[.*?\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\b(?:official|video|audio|lyrics|hd|4k|full song|lyric video)\b', caseSensitive: false), '')
        .trim();

    if (finalTitle.isEmpty) {
      finalTitle = t.isNotEmpty ? t : (rawTitle.trim().isNotEmpty ? rawTitle.trim() : 'YouTube Song');
    }

    // Strip outer quotes and prefixes on artist as well
    finalArtist = finalArtist
        .replaceFirst(RegExp(r'^(?:singers?|artists?)\s*:\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'^["“\x27]|["”\x27]$'), '')
        .trim();

    final searchQuery = finalArtist.isNotEmpty ? '$finalTitle $finalArtist' : finalTitle;
    return (
      cleanTitle: finalTitle,
      cleanArtist: finalArtist,
      searchQuery: searchQuery,
    );
  }

  /// Returns all playable audio streams for a YouTube video ID in order of preference:
  /// 1. MP4 / AAC streams (optimal hardware decoding on Android)
  /// 2. WebM / Opus streams (audiophile audio quality)
  /// 3. Muxed MP4 stream fallback
  static const Duration _streamCacheTtl = Duration(minutes: 30);

  static const int _maxPlaybackHeaderEntries = 200;
  static const Duration _visitorDataTtl = Duration(minutes: 30);
  static const Duration _fastPlayerTimeout = Duration(milliseconds: 5000);
  static final Map<String, Map<String, String>> _streamPlaybackHeaders = {};
  static final Random _cpnRandom = Random();
  static String? _cachedVisitorData;
  static DateTime? _visitorDataFetchedAt;
  static Future<String?>? _visitorDataInFlight;
  static String? _stickyFastClientKey;

  static String _generateCpn(int length) {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
    return List<String>.generate(length, (_) => chars[_cpnRandom.nextInt(chars.length)]).join();
  }

  /// Fast InnerTube client profiles verified across Metrolist (VISIONOS 0.1 +
  /// ANDROID_KIDS 7.36.1) and NewPipeExtractor (VISIONOS 1.04) with live end-to-end
  /// CDN checks: unthrottled (n=False), HTTP 206 across full song seek offsets,
  /// and peak OPUS 251 (48kHz) + M4A 140 (44.1kHz) quality without PoToken/403.
  static const List<_FastInnerTubeProfile> _fastPlayerProfiles = [
    _FastInnerTubeProfile(
      key: 'VISIONOS_0_1',
      clientId: '101',
      clientVersion: '0.1',
      endpointUrl: 'https://music.youtube.com/youtubei/v1/player?prettyPrint=false',
      playerUserAgent:
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 14_6) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15',
      originHeader: 'https://music.youtube.com',
      refererHeader: 'https://music.youtube.com/',
      apiFormatVersion: '1',
      clientContext: {
        'clientName': 'VISIONOS',
        'clientVersion': '0.1',
        'osName': 'VISION_OS',
        'osVersion': '1.3',
        'deviceMake': 'Apple',
        'deviceModel': 'RealityDevice14,1',
        'platform': 'MOBILE',
        'hl': 'en',
        'gl': 'US',
      },
    ),
    _FastInnerTubeProfile(
      key: 'VISIONOS',
      clientId: '101',
      clientVersion: '1.04',
      endpointUrl: 'https://youtubei.googleapis.com/youtubei/v1/player?prettyPrint=false',
      playerUserAgent: 'com.google.visionos.youtube/1.04(RealityDevice17,1; U; CPU visionOS 26_6_0 like Mac OS X; US)',
      apiFormatVersion: '2',
      includeCpnInUrlAndBody: true,
      clientContext: {
        'clientName': 'VISIONOS',
        'clientVersion': '1.04',
        'deviceMake': 'Apple',
        'deviceModel': 'RealityDevice17,1',
        'osName': 'visionOS',
        'osVersion': '26.6.0.23O770',
        'hl': 'en',
        'gl': 'US',
      },
    ),
    _FastInnerTubeProfile(
      key: 'ANDROID_KIDS',
      clientId: '18',
      clientVersion: '7.36.1',
      endpointUrl: 'https://music.youtube.com/youtubei/v1/player?prettyPrint=false',
      playerUserAgent: 'com.google.android.apps.youtube.kids/7.36.1 (Linux; U; Android 11) gzip',
      originHeader: 'https://music.youtube.com',
      refererHeader: 'https://music.youtube.com/',
      apiFormatVersion: '1',
      clientContext: {
        'clientName': 'ANDROID_KIDS',
        'clientVersion': '7.36.1',
        'androidSdkVersion': 30,
        'osName': 'Android',
        'osVersion': '11',
        'hl': 'en',
        'gl': 'US',
      },
    ),
  ];

  /// Fetches and caches YouTube visitorData required by Metrolist VISIONOS_0_1
  /// to eliminate guest throttling and client-rejected streams.
  static Future<String?> ensureVisitorData() async {
    final existing = _cachedVisitorData;
    final fetchedAt = _visitorDataFetchedAt;
    if (existing != null &&
        existing.isNotEmpty &&
        fetchedAt != null &&
        DateTime.now().difference(fetchedAt) < _visitorDataTtl) {
      return existing;
    }

    final inflight = _visitorDataInFlight;
    if (inflight != null) {
      return inflight;
    }

    final future = _fetchVisitorDataInternal();
    _visitorDataInFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_visitorDataInFlight, future)) {
        _visitorDataInFlight = null;
      }
    }
  }

  /// Warms visitorData in the background on app launch without blocking startup.
  static Future<void> prewarmVisitorData() async {
    try {
      await ensureVisitorData();
    } catch (_) {}
  }

  static Future<String?> _fetchVisitorDataInternal() async {
    // Primary: YouTube InnerTube visitor_id endpoint (VISIONOS 1.04)
    try {
      final resp = await HttpClientPool.client
          .post(
            Uri.parse('https://www.youtube.com/youtubei/v1/visitor_id?prettyPrint=false'),
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'User-Agent': 'com.google.visionos.youtube/1.04(RealityDevice17,1; U; CPU visionOS 26_6_0 like Mac OS X; US)',
              'X-Goog-Api-Format-Version': '2',
            },
            body: jsonEncode({
              'context': {
                'client': {
                  'clientName': 'VISIONOS',
                  'clientVersion': '1.04',
                  'deviceMake': 'Apple',
                  'deviceModel': 'RealityDevice17,1',
                  'osName': 'visionOS',
                  'osVersion': '26.6.0.23O770',
                  'hl': 'en',
                  'gl': 'US',
                },
              },
            }),
          )
          .timeout(const Duration(milliseconds: 3000));

      if (resp.statusCode == 200 && resp.body.isNotEmpty) {
        final decoded = jsonDecode(resp.body);
        final rc = decoded is Map ? decoded['responseContext'] : null;
        final vd = rc is Map ? rc['visitorData']?.toString() : null;
        if (vd != null && vd.isNotEmpty) {
          _cachedVisitorData = vd;
          _visitorDataFetchedAt = DateTime.now();
          return vd;
        }
      }
    } catch (_) {}

    // Fallback: Metrolist's /sw.js_data visitorData bootstrap
    try {
      final resp = await HttpClientPool.client
          .get(
            Uri.parse('https://www.youtube.com/sw.js_data'),
            headers: const {
              'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0',
              'Accept': 'application/json,text/plain,*/*',
            },
          )
          .timeout(const Duration(milliseconds: 3000));

      if (resp.statusCode == 200 && resp.body.isNotEmpty) {
        var txt = resp.body;
        if (txt.startsWith(")]}'")) {
          final nl = txt.indexOf('\n');
          if (nl >= 0) txt = txt.substring(nl + 1);
        }
        try {
          final decoded = jsonDecode(txt);
          if (decoded is List && decoded.isNotEmpty) {
            final row = decoded[0];
            if (row is List && row.length > 2) {
              final nested = row[2];
              if (nested is List && nested.isNotEmpty) {
                final inner = nested[0];
                if (inner is List && inner.isNotEmpty) {
                  final leaf = inner[0];
                  if (leaf is List && leaf.length > 13 && leaf[13] is String) {
                    final vd = (leaf[13] as String).trim();
                    if (vd.isNotEmpty) {
                      _cachedVisitorData = vd;
                      _visitorDataFetchedAt = DateTime.now();
                      return vd;
                    }
                  }
                }
              }
            }
          }
        } catch (_) {}

        final match = RegExp(r'"(?:VISITOR_DATA|visitorData)"\s*:\s*"([^"]+)"').firstMatch(txt);
        final vd = match?.group(1);
        if (vd != null && vd.isNotEmpty) {
          _cachedVisitorData = vd;
          _visitorDataFetchedAt = DateTime.now();
          return vd;
        }
      }
    } catch (_) {}

    return _cachedVisitorData;
  }

  static void _registerPlaybackHeaders(String url, Map<String, String> headers) {
    if (url.isEmpty) return;
    if (!_streamPlaybackHeaders.containsKey(url) &&
        _streamPlaybackHeaders.length >= _maxPlaybackHeaderEntries) {
      _streamPlaybackHeaders.remove(_streamPlaybackHeaders.keys.first);
    }
    _streamPlaybackHeaders[url] = Map<String, String>.unmodifiable(headers);
  }

  /// Returns client-matched HTTP playback headers for a resolved YouTube CDN URL.
  /// Returns an empty map (`const {}`) when the client (e.g. VISIONOS, ANDROID_KIDS,
  /// ANDROID_VR) requires zero custom Origin/legacy-UA headers so callers preserve
  /// clean ExoPlayer / default transport headers.
  static Map<String, String>? headersForStreamUrl(String url) {
    final exact = _streamPlaybackHeaders[url];
    if (exact != null) return exact;
    final uri = Uri.tryParse(url);
    final clientParam = uri?.queryParameters['c']?.toUpperCase();
    if (clientParam != null) {
      if (clientParam == 'VISIONOS' || clientParam == 'ANDROID_KIDS' || clientParam == 'ANDROID_VR') {
        return const <String, String>{};
      }
      for (final profile in _fastPlayerProfiles) {
        if (profile.key == clientParam) {
          return profile.playbackHeaders;
        }
      }
    }
    return null;
  }

  static Future<List<String>> _fetchFastProfile(
    String cleanId,
    _FastInnerTubeProfile profile, {
    required bool preferProgressiveMp4,
  }) async {
    try {
      final cpn = profile.includeCpnInUrlAndBody ? _generateCpn(16) : null;
      final endpointUri = profile.includeCpnInUrlAndBody
          ? Uri.parse('${profile.endpointUrl}&t=${_generateCpn(12)}&id=$cleanId')
          : Uri.parse(profile.endpointUrl);

      final resp = await HttpClientPool.client
          .post(
            endpointUri,
            headers: profile.playerHeaders(visitorData: _cachedVisitorData),
            body: jsonEncode({
              'context': {
                'client': {
                  ...profile.clientContext,
                  if (_cachedVisitorData != null && _cachedVisitorData!.isNotEmpty)
                    'visitorData': _cachedVisitorData,
                },
              },
              'videoId': cleanId,
              if (cpn != null) 'cpn': cpn,
              'contentCheckOk': true,
              'racyCheckOk': true,
            }),
          )
          .timeout(_fastPlayerTimeout);

      if (resp.statusCode != 200) return const [];
      final decoded = jsonDecode(resp.body);
      if (decoded is! Map) return const [];

      final respVisitor = decoded['responseContext']?['visitorData']?.toString();
      if (respVisitor != null &&
          respVisitor.isNotEmpty &&
          (_cachedVisitorData == null || _cachedVisitorData!.isEmpty)) {
        _cachedVisitorData = respVisitor;
        _visitorDataFetchedAt = DateTime.now();
      }

      final status = decoded['playabilityStatus']?['status']?.toString();
      if (status != null && status != 'OK') return const [];

      final streamingData = decoded['streamingData'];
      if (streamingData is! Map) return const [];

      final adaptive = (streamingData['adaptiveFormats'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final muxed = (streamingData['formats'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      final webmAudio = <Map<String, dynamic>>[];
      final mp4Audio = <Map<String, dynamic>>[];
      final otherAudio = <Map<String, dynamic>>[];

      for (final fmt in adaptive) {
        final rawUrl = fmt['url']?.toString() ?? '';
        if (rawUrl.isEmpty) continue;
        final mime = (fmt['mimeType']?.toString() ?? '').toLowerCase();
        if (!mime.startsWith('audio/')) continue;
        if (mime.contains('webm') || mime.contains('opus')) {
          webmAudio.add(fmt);
        } else if (mime.contains('mp4') || mime.contains('m4a')) {
          mp4Audio.add(fmt);
        } else {
          otherAudio.add(fmt);
        }
      }

      int byBitrateDesc(Map<String, dynamic> a, Map<String, dynamic> b) =>
          ((b['bitrate'] as num?) ?? 0).compareTo((a['bitrate'] as num?) ?? 0);

      webmAudio.sort(byBitrateDesc);
      mp4Audio.sort(byBitrateDesc);
      otherAudio.sort(byBitrateDesc);

      final muxedMp4 = muxed.where((fmt) {
        final rawUrl = fmt['url']?.toString() ?? '';
        if (rawUrl.isEmpty) return false;
        final mime = (fmt['mimeType']?.toString() ?? '').toLowerCase();
        return mime.startsWith('video/mp4') || fmt['itag'] == 18;
      }).toList()
        ..sort(byBitrateDesc);

      final orderedRaw = <String>[];
      void addUrls(Iterable<Map<String, dynamic>> list, {int limit = 2}) {
        for (final fmt in list.take(limit)) {
          final u = fmt['url']?.toString() ?? '';
          if (u.isNotEmpty && !orderedRaw.contains(u)) {
            orderedRaw.add(u);
          }
        }
      }

      // Highest quality pure audio first (matching Metrolist & InnerTune):
      // OPUS (itag 251, 48kHz ~160kbps) -> AAC-LC (itag 140, 44.1kHz ~128kbps) -> fallback muxed MP4
      if (preferProgressiveMp4) {
        addUrls(muxedMp4, limit: 2);
        addUrls(mp4Audio, limit: 2);
        addUrls(webmAudio, limit: 2);
      } else {
        addUrls(webmAudio, limit: 2);
        addUrls(mp4Audio, limit: 2);
        addUrls(otherAudio, limit: 1);
        addUrls(muxedMp4, limit: 1);
      }

      if (orderedRaw.isEmpty) return const [];

      final resolved = <String>[];
      for (final rawUrl in orderedRaw) {
        final uri = Uri.tryParse(rawUrl);
        final finalUrl = (uri != null && uri.queryParameters.containsKey('n'))
            ? await YouTubeCipherService.unthrottleUrl(rawUrl)
            : rawUrl;
        _registerPlaybackHeaders(rawUrl, profile.playbackHeaders);
        _registerPlaybackHeaders(finalUrl, profile.playbackHeaders);
        resolved.add(finalUrl);
      }
      return resolved;
    } catch (_) {
      return const [];
    }
  }

  static Future<List<String>> _resolveFastPooledInnerTube(
    String cleanId, {
    required bool preferProgressiveMp4,
  }) async {
    await ensureVisitorData();

    final profilesByKey = {for (final p in _fastPlayerProfiles) p.key: p};
    final stickyKey = _stickyFastClientKey;

    if (stickyKey != null && profilesByKey.containsKey(stickyKey)) {
      final urls = await _fetchFastProfile(
        cleanId,
        profilesByKey[stickyKey]!,
        preferProgressiveMp4: preferProgressiveMp4,
      );
      if (urls.isNotEmpty) {
        LogService.stream(
          'YouTubeEngine',
          'Fast sticky InnerTube ($stickyKey) resolved ${urls.length} candidate(s) for $cleanId',
        );
        return urls;
      }
      _stickyFastClientKey = null;
    }

    // Race Metrolist VISIONOS_0_1 + NewPipe VISIONOS 1.04 concurrently over pooled TLS sockets.
    final primaryProfiles = _fastPlayerProfiles
        .where((p) => p.key == 'VISIONOS_0_1' || p.key == 'VISIONOS')
        .where((p) => p.key != stickyKey)
        .toList();

    if (primaryProfiles.isNotEmpty) {
      final completer = Completer<List<String>>();
      var remaining = primaryProfiles.length;

      for (final profile in primaryProfiles) {
        unawaited(
          _fetchFastProfile(
            cleanId,
            profile,
            preferProgressiveMp4: preferProgressiveMp4,
          ).then((urls) {
            if (!completer.isCompleted && urls.isNotEmpty) {
              _stickyFastClientKey = profile.key;
              LogService.stream(
                'YouTubeEngine',
                'Fast race InnerTube (${profile.key}) won for $cleanId (${urls.length} candidate(s))',
              );
              completer.complete(urls);
              return;
            }
            remaining--;
            if (remaining <= 0 && !completer.isCompleted) {
              completer.complete(const []);
            }
          }).catchError((_) {
            remaining--;
            if (remaining <= 0 && !completer.isCompleted) {
              completer.complete(const []);
            }
          }),
        );
      }

      final raceResult = await completer.future;
      if (raceResult.isNotEmpty) return raceResult;
    }

    // Made-for-kids fallback: ANDROID_KIDS 7.36.1 (when VISIONOS returns UNPLAYABLE)
    final kidsProfile = profilesByKey['ANDROID_KIDS'];
    if (kidsProfile != null && kidsProfile.key != stickyKey) {
      final kidsUrls = await _fetchFastProfile(
        cleanId,
        kidsProfile,
        preferProgressiveMp4: preferProgressiveMp4,
      );
      if (kidsUrls.isNotEmpty) {
        _stickyFastClientKey = kidsProfile.key;
        return kidsUrls;
      }
    }

    return const [];
  }

  /// Multi-client InnerTube stream extractor: cascades pooled keep-alive InnerTube -> YoutubeExplode -> Piped
  static Future<List<String>> getAudioStreamUrls(
    String videoId, {
    bool preferProgressiveMp4 = false,
  }) async {
    final cleanId = videoId.replaceFirst('yt_', '').trim();
    if (cleanId.isEmpty) return [];

    final cacheKey = '${cleanId}${preferProgressiveMp4 ? '_mp4' : ''}';
    final cached = _streamCache[cacheKey];
    if (cached != null && cached.urls.isNotEmpty && DateTime.now().difference(cached.cachedAt) < _streamCacheTtl) {
      return List.from(cached.urls);
    }

    // Tier 0: Fast Pooled InnerTube Race/Sticky Extractor (~250-450 ms, zero HEAD probe stall)
    final fastUrls = await _resolveFastPooledInnerTube(
      cleanId,
      preferProgressiveMp4: preferProgressiveMp4,
    );
    if (fastUrls.isNotEmpty) {
      _cacheStreams(cacheKey, fastUrls);
      return fastUrls;
    }

    // Client cascade priority based on yt-dlp / NewPipe resilience:
    // 1. androidSdkless: Standard high-bitrate AAC/Opus, no androidSdkVersion check (avoids PO token)
    // 2. ios: Uses clean iOS InnerTube endpoint, immune to JS signature cipher
    // 3. androidVr: Meta Quest 3 endpoint, often bypasses regular mobile rate-limits
    // 4. androidMusic: YouTube Music endpoint, dedicated audio streams
    final clientProfiles = [
      [YoutubeApiClient.androidVr],
      [YoutubeApiClient.ios],
      [YoutubeApiClient.androidSdkless],
      [YoutubeApiClient.android],
    ];

    for (final clients in clientProfiles) {
      try {
        final clientName = clients.first.payload['context']['client']['clientName'] ?? 'InnerTube';
        LogService.stream('YouTubeEngine', 'Querying InnerTube manifest for $cleanId using $clientName...');

        final manifest = await _yt.videos.streamsClient.getManifest(
          cleanId,
          ytClients: clients,
          requireWatchPage: false,
        ).timeout(const Duration(seconds: 5));

        final candidates = <String>[];

        final muxedMp4 = manifest.muxed.where((s) => s.container.name.toLowerCase() == 'mp4').toList();
        final mp4Audio = manifest.audioOnly.where((s) => s.container.name.toLowerCase() == 'mp4').toList();
        final webmAudio = manifest.audioOnly.where((s) => s.container.name.toLowerCase() == 'webm').toList();

        // Quality & Reliability Ordering for YoutubeExplode fallback:
        // Un-tokenized ANDROID/IOS/ANDROID_VR adaptive formats can 403 past 1 MiB,
        // so progressive muxed MP4 (itag 18) is prioritized when Tier-0 VISIONOS misses.
        if (preferProgressiveMp4 && muxedMp4.isNotEmpty) {
          final itag18 = muxedMp4.firstWhere(
            (s) => s.tag == 18,
            orElse: () => muxedMp4.first,
          );
          candidates.add(itag18.url.toString());
        }

        if (webmAudio.isNotEmpty) {
          candidates.add(webmAudio.withHighestBitrate().url.toString());
        }

        if (mp4Audio.isNotEmpty) {
          candidates.add(mp4Audio.withHighestBitrate().url.toString());
        }

        if (!preferProgressiveMp4 && muxedMp4.isNotEmpty) {
          final itag18 = muxedMp4.firstWhere(
            (s) => s.tag == 18,
            orElse: () => muxedMp4.first,
          );
          candidates.add(itag18.url.toString());
        }

        if (candidates.isNotEmpty) {
          final unthrottled = await Future.wait(
            candidates.map((c) async {
              final uri = Uri.tryParse(c);
              if (uri != null && uri.queryParameters.containsKey('n')) {
                return YouTubeCipherService.unthrottleUrl(c);
              }
              return c;
            }),
          );
          final matchedUa = clientName.toString().toUpperCase();
          for (final u in unthrottled) {
            if (matchedUa == 'ANDROID_VR' || matchedUa == 'VISIONOS' || matchedUa == 'ANDROID_KIDS') {
              _registerPlaybackHeaders(u, const <String, String>{});
            }
          }
          LogService.stream('YouTubeEngine', 'InnerTube resolved ${unthrottled.length} candidate(s) via $clientName for $cleanId');
          _cacheStreams(cacheKey, unthrottled);
          return unthrottled;
        }
      } catch (e) {
        LogService.w('YouTubeEngine', 'InnerTube attempt failed for $cleanId: $e');
        continue;
      }
    }

    // Tier 3: High-speed Piped API proxy fallback
    try {
      LogService.stream('YouTubeEngine', 'Attempting Piped proxy fallback for $cleanId...');
      final pipedUrl = await PipedService.getAudioStream(cleanId);
      if (pipedUrl != null && pipedUrl.isNotEmpty) {
        LogService.stream('YouTubeEngine', 'Piped proxy succeeded for $cleanId');
        _cacheStreams(cacheKey, [pipedUrl]);
        return [pipedUrl];
      }
    } catch (e) {
      LogService.w('YouTubeEngine', 'Piped proxy fallback error for $cleanId: $e');
      debugPrint('[YouTube] Piped proxy fallback error for $cleanId: $e');
    }

    LogService.w('YouTubeEngine', 'No audio stream could be extracted for $cleanId');
    return [];
  }

  /// Resolve direct playable audio stream URL from a YouTube video ID.
  static Future<String?> getAudioStreamUrl(String videoId) async {
    final urls = await getAudioStreamUrls(videoId);
    return urls.isNotEmpty ? urls.first : null;
  }

  /// Non-blocking prefetch of streams for the first few tracks of a playlist
  static void prefetchPlaylistStreams(List<Song> songs) {
    int delay = 0;
    for (final song in songs.take(3)) {
      final vid = extractVideoId(song.streamUrl) ?? (song.id.startsWith('yt_') ? song.id.replaceFirst('yt_', '') : null);
      if (vid != null && vid.isNotEmpty) {
        Future.delayed(Duration(milliseconds: delay), () {
          getAudioStreamUrl(vid).catchError((_) => null);
        });
        delay += 250;
      }
    }
  }

  /// Resolve any song's stream URL into a directly playable media stream
  static Future<String?> resolvePlayableUrl(Song song) async {
    final s = song.streamUrl;
    if (s.contains('youtube.com/watch') || s.contains('youtu.be/') || song.id.startsWith('yt_')) {
      final vid = extractVideoId(s) ?? (song.id.startsWith('yt_') ? song.id.replaceFirst('yt_', '') : null);
      if (vid != null && vid.isNotEmpty) {
        final stream = await getAudioStreamUrl(vid);
        if (stream != null && stream.isNotEmpty) {
          return stream;
        }
      }
      return null; // Return null so audio player never tries to play an HTML webpage
    }
    return s;
  }


  static const Map<String, dynamic> _webClientContext = {
    "client": {
      "clientName": "WEB",
      "clientVersion": "2.20250312.01.00",
      "hl": "en",
      "gl": "US",
    }
  };

  static const Map<String, dynamic> _webRemixClientContext = {
    "client": {
      "clientName": "WEB_REMIX",
      "clientVersion": "1.20250312.01.00",
      "hl": "en",
      "gl": "US",
    }
  };

  static const Map<String, String> _innerTubeJsonHeaders = {
    'Content-Type': 'application/json',
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    'Accept-Language': 'en-US,en;q=0.9',
  };

  static const Map<String, String> _webRemixJsonHeaders = {
    'Content-Type': 'application/json',
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    'Origin': 'https://music.youtube.com',
    'Referer': 'https://music.youtube.com/',
    'Accept-Language': 'en-US,en;q=0.9',
  };

  static final RegExp _durationTokenRegex = RegExp(r'^\d{1,3}:\d{2}(?::\d{2})?$');
  static final RegExp _videoIdRegex = RegExp(r'^[0-9A-Za-z_-]{11}$');

  /// Canonical classifier distinguishing endless YouTube Mixes (`RD...` excluding `RDCLAK`, and `UL...`)
  /// from finite user/album/editorial YouTube playlists (`PL...`, `OLAK5uy_...`, `RDCLAK5uy_...`, `UU...`).
  static bool isMixPlaylistId(String playlistId) => Playlist.isInfiniteYouTubeMixId(playlistId);

  /// Safely extracts full concatenated text from InnerTube runs or simpleText maps
  static String? _extractFullText(dynamic obj) {
    if (obj is! Map) return null;
    if (obj['simpleText'] is String) return obj['simpleText'] as String;
    final runs = obj['runs'];
    if (runs is List && runs.isNotEmpty) {
      final buf = StringBuffer();
      for (final r in runs) {
        if (r is Map && r['text'] != null) {
          buf.write(r['text'].toString());
        }
      }
      final res = buf.toString();
      return res.isNotEmpty ? res : null;
    }
    return null;
  }

  /// Checks if an InnerTube videoRenderer represents a live broadcast (which has no fixed audio track)
  static bool _isLiveRenderer(Map v) {
    final badges = v['badges'];
    if (badges is List) {
      for (final b in badges) {
        if (b is Map) {
          final style = b['metadataBadgeRenderer']?['style']?.toString() ?? '';
          if (style.contains('LIVE')) return true;
        }
      }
    }
    final overlays = v['thumbnailOverlays'];
    if (overlays is List) {
      for (final o in overlays) {
        if (o is Map) {
          final style = o['thumbnailOverlayTimeStatusRenderer']?['style']?.toString() ?? '';
          if (style.toUpperCase() == 'LIVE') return true;
        }
      }
    }
    return false;
  }

  static final RegExp _compilationOrCountdownRegex = RegExp(
    r'\btop[\s\-]*(?:\d+|ten|twenty|thirty|forty|fifty|hundred)\b|'
    r'\btop\s+(?:tracks|songs|hits|charts|singles|music|picks)\b|'
    r'\b(?:#?\d{1,2}\s*[\-–—to]+\s*\d{2,3}\s*(?:songs|tracks|hits|music)?)\b|'
    r'\b\d+\s*(?:songs|tracks|hits)\b|'
    r'\b(?:greatest|biggest|ultimate|essential|best|throwback|party)\s+hits\b|'
    r'\b(?:hits|songs|tracks)\s+(?:of\s+)?20\d{2}\b|'
    r'\b20\d{2}\s+(?:hits|songs|tracks|playlist|mix)\b|'
    r'\bbest\s+of\b|\bbest\s+(?:songs|tracks)\b|'
    r'\b\d+\s*(?:hr|hrs|hour|hours|min|mins|minute|minutes)\b|'
    r'\b(?:full\s*album|jukebox|megamix|mega\s*mix|full\s*playlist|in-video\s*playlist|'
    r'video\s*playlist|playlist\s*mix|music\s*mix|songs?\s*mix|hits?\s*mix|'
    r'workout\s*mix|study\s*mix|chill\s*mix|lofi\s*mix|lo-fi\s*mix|party\s*mix|'
    r'sleep\s*music|study\s*music|non[\s-]*stop|continuous\s*mix|all\s*songs|'
    r'back\s*to\s*back|video\s*mix|countdown|compilation|mashup|medley|'
    r'audio\s*jukebox|full\s*set|dj\s*set|live\s*set|mixtape|'
    r'breaking\s*news|live\s*news|collection)\b',
    caseSensitive: false,
  );

  /// Returns true if raw or cleaned title represents an hour-long compilation,
  /// in-video playlist, full album upload, or Top-10 / Top-50 countdown video.
  static bool isCompilationOrCountdownTitle(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return false;
    return _compilationOrCountdownRegex.hasMatch(trimmed);
  }

  static final RegExp _remixOrDerivativeRegex = RegExp(
    r'\b(?:remix|remixed|rework|remake|bootleg|vip\s*mix|vip\s*edit|club\s*mix|'
    r'dance\s*mix|radio\s*mix|extended\s*mix|dj\s*mix|dj\s*set|megamix|mashup|medley|'
    r'slowed|reverb|sped[\s-]*up|speed[\s-]*up|nightcore|daycore|8d\s*audio|16d\s*audio|'
    r'bass\s*boosted|phonk\s*edit|lofi\s*flip|lo-fi\s*flip|trap\s*flip|hardstyle|'
    r'tiktok\s*version|tik\s*tok\s*version|instrumental\s*cover|piano\s*cover|'
    r'guitar\s*cover|acoustic\s*cover|karaoke|originally\s+performed\s+by|tribute\s+to|'
    r'fan\s*made|fan-made|cover\s+by|acapella\s*version)\b',
    caseSensitive: false,
  );

  static final RegExp _aiOrFakeSongRegex = RegExp(
    r'\b(?:ai\s+cover|ai\s+version|ai\s+song|ai\s+music|ai\s+voice|ai\s+generated|'
    r'made\s+with\s+ai|ai\s+remix|ai\s+track|voiced\s+by\s+ai|suno(?:\s*ai|\.ai)?|'
    r'udio(?:\s*ai|\.ai)?|boomy|mubert|aiva|elevenlabs|rvc\s+ai|so-vits|'
    r'gtavi|gta\s*vi|gta\s*6|grand\s+theft\s+auto\s+vi|leaked\s+ai)\b',
    caseSensitive: false,
  );

  static final RegExp _standaloneAiTagRegex = RegExp(r'(?:^|[\s(\[|\-])A\.?I\.?(?:$|[\s)\]|,\-])');

  /// Returns true if raw or cleaned title/artist indicates a remix, slowed/sped-up/nightcore edit,
  /// karaoke/cover, or AI-generated / fake-leak track.
  static bool isRemixOrAiTitleOrArtist(String title, [String artist = '']) {
    final trimmedTitle = title.trim();
    final trimmedArtist = artist.trim();
    final combined = '$trimmedTitle $trimmedArtist';
    if (_remixOrDerivativeRegex.hasMatch(combined)) return true;
    if (_aiOrFakeSongRegex.hasMatch(combined)) return true;
    if (_standaloneAiTagRegex.hasMatch(trimmedTitle) ||
        _standaloneAiTagRegex.hasMatch(trimmedArtist)) {
      return true;
    }
    return false;
  }

  /// Extracts a clean Song from either a `videoRenderer` or `playlistVideoRenderer` map.
  static Song? _songFromInnerTubeVideoMap(
    Map v, {
    String source = 'youtube',
    bool excludeCompilations = false,
    bool excludeRemixesAndAi = false,
  }) {
    final vId = v['videoId']?.toString().trim();
    if (vId == null || vId.isEmpty) return null;
    if (_isLiveRenderer(v)) return null;
    if (v['isPlayable'] == false) return null;

    final rawTitle = _extractFullText(v['title']) ?? _extractText(v['title']) ?? '';
    if (rawTitle.isEmpty ||
        rawTitle == '[Deleted video]' ||
        rawTitle == '[Private video]') {
      return null;
    }

    if (excludeCompilations && isCompilationOrCountdownTitle(rawTitle)) {
      return null;
    }

    final rawAuthor = _extractText(v['ownerText']) ??
        _extractText(v['shortBylineText']) ??
        _extractText(v['longBylineText']) ??
        'YouTube';

    final durText = _extractText(v['lengthText']) ??
        (v['lengthSeconds'] != null ? '0:${v['lengthSeconds']}' : null);
    Duration parsedDur = parseDurationText(durText);
    if (durText == null && v['lengthSeconds'] != null) {
      final secs = int.tryParse(v['lengthSeconds'].toString());
      if (secs != null && secs > 0) {
        parsedDur = Duration(seconds: secs);
      }
    }

    if (excludeCompilations) {
      final secs = parsedDur.inSeconds;
      if (durText != null && secs > 0 && (secs < 25 || secs > 600)) {
        return null;
      }
    }

    if (excludeRemixesAndAi && isRemixOrAiTitleOrArtist(rawTitle, rawAuthor)) {
      return null;
    }

    final meta = parseYouTubeMetadata(rawTitle, rawAuthor);
    if (excludeCompilations && isCompilationOrCountdownTitle(meta.cleanTitle)) {
      return null;
    }
    if (excludeRemixesAndAi && isRemixOrAiTitleOrArtist(meta.cleanTitle, meta.cleanArtist)) {
      return null;
    }
    final thumbs = v['thumbnail']?['thumbnails'] as List?;
    var art = (thumbs != null && thumbs.isNotEmpty && thumbs.last is Map)
        ? (thumbs.last['url']?.toString() ?? 'https://i.ytimg.com/vi/$vId/hqdefault.jpg')
        : 'https://i.ytimg.com/vi/$vId/hqdefault.jpg';
    if (art.startsWith('//')) art = 'https:$art';
    // Prefer standard 480x360 hqdefault if YouTube gave a tiny 120px thumbnail
    if (art.contains('ytimg.com/vi/') && (art.contains('default.jpg') && !art.contains('hqdefault') && !art.contains('mqdefault') && !art.contains('maxresdefault'))) {
      art = 'https://i.ytimg.com/vi/$vId/hqdefault.jpg';
    }

    return Song(
      id: 'yt_$vId',
      title: meta.cleanTitle,
      artist: meta.cleanArtist.isNotEmpty ? meta.cleanArtist : rawAuthor,
      duration: parsedDur,
      artworkUrl: art,
      streamUrl: 'https://www.youtube.com/watch?v=$vId',
      source: source,
    );
  }

  /// Extracts a clean Song from YouTube's modern `lockupViewModel` playlist/video card renderer.
  static Song? _songFromLockupViewModel(
    Map lv, {
    String source = 'youtube',
    bool excludeCompilations = false,
    bool excludeRemixesAndAi = false,
  }) {
    final contentType = lv['contentType']?.toString() ?? '';
    if (contentType.isNotEmpty && contentType != 'LOCKUP_CONTENT_TYPE_VIDEO') {
      return null;
    }
    final vId = lv['contentId']?.toString().trim() ?? '';
    if (!_videoIdRegex.hasMatch(vId)) return null;

    final metaVm = lv['metadata']?['lockupMetadataViewModel'];
    final rawTitle = metaVm?['title']?['content']?.toString().trim() ?? '';
    if (rawTitle.isEmpty || rawTitle == '[Deleted video]' || rawTitle == '[Private video]') {
      return null;
    }
    if (excludeCompilations && isCompilationOrCountdownTitle(rawTitle)) {
      return null;
    }

    String rawAuthor = 'YouTube';
    final rows = metaVm?['metadata']?['contentMetadataViewModel']?['metadataRows'];
    if (rows is List && rows.isNotEmpty && rows.first is Map) {
      final parts = rows.first['metadataParts'];
      if (parts is List && parts.isNotEmpty && parts.first is Map) {
        final cand = parts.first['text']?['content']?.toString().trim();
        if (cand != null && cand.isNotEmpty) rawAuthor = cand;
      }
    }

    String? durText;
    final overlays = lv['contentImage']?['thumbnailViewModel']?['overlays'];
    if (overlays is List) {
      for (final o in overlays) {
        if (o is Map) {
          final badges = o['thumbnailBottomOverlayViewModel']?['badges'];
          if (badges is List) {
            for (final b in badges) {
              final badgeVm = b is Map ? b['thumbnailBadgeViewModel'] : null;
              final text = badgeVm is Map ? badgeVm['text']?.toString().trim() : null;
              if (text != null && text.toUpperCase() == 'LIVE') return null;
              if (text != null && _durationTokenRegex.hasMatch(text)) {
                durText = text;
                break;
              }
            }
          }
        }
        if (durText != null) break;
      }
    }

    final parsedDur = parseDurationText(durText);
    if (excludeCompilations && durText != null) {
      final secs = parsedDur.inSeconds;
      if (secs > 0 && (secs < 25 || secs > 600)) return null;
    }

    if (excludeRemixesAndAi && isRemixOrAiTitleOrArtist(rawTitle, rawAuthor)) {
      return null;
    }

    final meta = parseYouTubeMetadata(rawTitle, rawAuthor);
    if (excludeCompilations && isCompilationOrCountdownTitle(meta.cleanTitle)) {
      return null;
    }
    if (excludeRemixesAndAi && isRemixOrAiTitleOrArtist(meta.cleanTitle, meta.cleanArtist)) {
      return null;
    }

    final thumbSources = lv['contentImage']?['thumbnailViewModel']?['image']?['sources'];
    var art = (thumbSources is List && thumbSources.isNotEmpty && thumbSources.last is Map)
        ? (thumbSources.last['url']?.toString() ?? 'https://i.ytimg.com/vi/$vId/hqdefault.jpg')
        : 'https://i.ytimg.com/vi/$vId/hqdefault.jpg';
    if (art.startsWith('//')) art = 'https:$art';

    return Song(
      id: 'yt_$vId',
      title: meta.cleanTitle,
      artist: meta.cleanArtist.isNotEmpty ? meta.cleanArtist : rawAuthor,
      duration: parsedDur,
      artworkUrl: art,
      streamUrl: 'https://www.youtube.com/watch?v=$vId',
      source: source,
    );
  }

  /// Extracts a clean Song from a YouTube Music `musicResponsiveListItemRenderer`.
  static Song? _songFromMusicResponsiveItem(
    Map m, {
    String source = 'youtube',
    bool excludeCompilations = false,
    bool excludeRemixesAndAi = false,
  }) {
    final vId = (m['playlistItemData']?['videoId'] ??
            m['overlay']?['musicItemThumbnailOverlayRenderer']?['content']
                ?['musicPlayButtonRenderer']?['playNavigationEndpoint']
                ?['watchEndpoint']?['videoId'])
        ?.toString()
        .trim();
    if (vId == null || !_videoIdRegex.hasMatch(vId)) return null;

    final flexCols = m['flexColumns'];
    if (flexCols is! List || flexCols.isEmpty) return null;

    final colTexts = <String>[];
    for (final fc in flexCols) {
      if (fc is Map) {
        final t = _extractFullText(fc['musicResponsiveListItemFlexColumnRenderer']?['text'])?.trim() ?? '';
        colTexts.add(t);
      }
    }

    final rawTitle = colTexts.isNotEmpty ? colTexts.first : '';
    if (rawTitle.isEmpty || rawTitle == '[Deleted video]' || rawTitle == '[Private video]') {
      return null;
    }
    if (excludeCompilations && isCompilationOrCountdownTitle(rawTitle)) {
      return null;
    }

    String rawAuthor = '';
    String? durText;
    if (colTexts.length > 1 && colTexts[1].isNotEmpty) {
      final parts = colTexts[1].split(' • ').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      for (final p in parts) {
        final lower = p.toLowerCase();
        if (lower == 'song' || lower == 'video' || lower == 'ep' || lower == 'single') continue;
        if (_durationTokenRegex.hasMatch(p)) {
          durText ??= p;
          continue;
        }
        if (lower.endsWith('plays') || lower.endsWith('views')) continue;
        if (rawAuthor.isEmpty) rawAuthor = p;
      }
    }
    if (rawAuthor.isEmpty) rawAuthor = 'YouTube Music';

    final fixedCols = m['fixedColumns'];
    if (durText == null && fixedCols is List && fixedCols.isNotEmpty && fixedCols.first is Map) {
      final t = _extractFullText(fixedCols.first['musicResponsiveListItemFixedColumnRenderer']?['text'])?.trim();
      if (t != null && _durationTokenRegex.hasMatch(t)) {
        durText = t;
      }
    }

    final parsedDur = parseDurationText(durText);
    if (excludeCompilations && durText != null) {
      final secs = parsedDur.inSeconds;
      if (secs > 0 && (secs < 25 || secs > 600)) return null;
    }

    if (excludeRemixesAndAi && isRemixOrAiTitleOrArtist(rawTitle, rawAuthor)) {
      return null;
    }

    final meta = parseYouTubeMetadata(rawTitle, rawAuthor);
    if (excludeCompilations && isCompilationOrCountdownTitle(meta.cleanTitle)) {
      return null;
    }
    if (excludeRemixesAndAi && isRemixOrAiTitleOrArtist(meta.cleanTitle, meta.cleanArtist)) {
      return null;
    }

    final thumbs = m['thumbnail']?['musicThumbnailRenderer']?['thumbnail']?['thumbnails'] as List?;
    var art = (thumbs != null && thumbs.isNotEmpty && thumbs.last is Map)
        ? (thumbs.last['url']?.toString() ?? 'https://i.ytimg.com/vi/$vId/hqdefault.jpg')
        : 'https://i.ytimg.com/vi/$vId/hqdefault.jpg';
    if (art.startsWith('//')) art = 'https:$art';

    return Song(
      id: 'yt_$vId',
      title: meta.cleanTitle,
      artist: meta.cleanArtist.isNotEmpty ? meta.cleanArtist : rawAuthor,
      duration: parsedDur,
      artworkUrl: art,
      streamUrl: 'https://www.youtube.com/watch?v=$vId',
      source: source,
    );
  }

  /// Recursively walks an InnerTube response subtree collecting all playable video items
  /// (`videoRenderer`, `playlistVideoRenderer`, `compactVideoRenderer`, `lockupViewModel`,
  /// `musicResponsiveListItemRenderer`) and finding the latest `continuationToken`.
  static String? _walkInnerTubeItems(
    dynamic node,
    List<Song> outSongs,
    Set<String> seenIds, {
    String source = 'youtube',
    int? maxItems,
    bool excludeCompilations = false,
    bool excludeRemixesAndAi = false,
  }) {
    String? foundToken;
    if (node is List) {
      for (final element in node) {
        final t = _walkInnerTubeItems(
          element,
          outSongs,
          seenIds,
          source: source,
          maxItems: maxItems,
          excludeCompilations: excludeCompilations,
          excludeRemixesAndAi: excludeRemixesAndAi,
        );
        if (t != null && t.isNotEmpty) foundToken = t;
      }
      return foundToken;
    }

    if (node is! Map) return null;

    // 1. Continuation Token Extraction (NewPipe Page token)
    if (node.containsKey('continuationItemRenderer')) {
      final cir = node['continuationItemRenderer'];
      if (cir is Map) {
        final direct = cir['continuationEndpoint']?['continuationCommand']?['token']?.toString();
        if (direct != null && direct.isNotEmpty) return direct;
        final cmds = cir['continuationEndpoint']?['commandExecutorCommand']?['commands'];
        if (cmds is List) {
          for (final cmd in cmds) {
            if (cmd is Map) {
              final tok = cmd['continuationCommand']?['token']?.toString();
              if (tok != null && tok.isNotEmpty) return tok;
            }
          }
        }
      }
    }
    if (node.containsKey('nextContinuationData')) {
      final tok = node['nextContinuationData']?['continuation']?.toString();
      if (tok != null && tok.isNotEmpty) foundToken = tok;
    }

    // 2. Modern lockupViewModel (YouTube WEB playlists)
    final lockup = node['lockupViewModel'];
    if (lockup is Map) {
      if (maxItems == null || outSongs.length < maxItems) {
        final vId = lockup['contentId']?.toString().trim();
        final cType = lockup['contentType']?.toString() ?? '';
        if (vId != null &&
            vId.isNotEmpty &&
            (cType.isEmpty || cType == 'LOCKUP_CONTENT_TYPE_VIDEO') &&
            seenIds.add(vId)) {
          final song = _songFromLockupViewModel(
            lockup,
            source: source,
            excludeCompilations: excludeCompilations,
            excludeRemixesAndAi: excludeRemixesAndAi,
          );
          if (song != null) outSongs.add(song);
        }
      }
      return foundToken;
    }

    // 3. YouTube Music track row (WEB_REMIX playlists, charts & search)
    final musicItem = node['musicResponsiveListItemRenderer'];
    if (musicItem is Map) {
      if (maxItems == null || outSongs.length < maxItems) {
        final vId = (musicItem['playlistItemData']?['videoId'] ??
                musicItem['overlay']?['musicItemThumbnailOverlayRenderer']?['content']
                    ?['musicPlayButtonRenderer']?['playNavigationEndpoint']
                    ?['watchEndpoint']?['videoId'])
            ?.toString()
            .trim();
        if (vId != null && vId.isNotEmpty && seenIds.add(vId)) {
          final song = _songFromMusicResponsiveItem(
            musicItem,
            source: source,
            excludeCompilations: excludeCompilations,
            excludeRemixesAndAi: excludeRemixesAndAi,
          );
          if (song != null) outSongs.add(song);
        }
      }
      return foundToken;
    }

    // 4. Classic Video / Playlist Item Extraction
    final renderer = node['videoRenderer'] ??
        node['playlistVideoRenderer'] ??
        node['compactVideoRenderer'];
    if (renderer is Map) {
      if (maxItems == null || outSongs.length < maxItems) {
        final vId = renderer['videoId']?.toString().trim();
        if (vId != null && vId.isNotEmpty && seenIds.add(vId)) {
          final song = _songFromInnerTubeVideoMap(
            renderer,
            source: source,
            excludeCompilations: excludeCompilations,
            excludeRemixesAndAi: excludeRemixesAndAi,
          );
          if (song != null) {
            outSongs.add(song);
          }
        }
      }
      return foundToken;
    }

    // 5. Recurse into container nodes (skipping unrelated sidebars/watchNext lockups)
    for (final entry in node.entries) {
      final key = entry.key.toString();
      if (key == 'secondaryResults' ||
          key == 'playerOverlays' ||
          key == 'microformat' ||
          key == 'responseContext' ||
          key == 'topbar') {
        continue;
      }
      final t = _walkInnerTubeItems(
        entry.value,
        outSongs,
        seenIds,
        source: source,
        maxItems: maxItems,
        excludeCompilations: excludeCompilations,
        excludeRemixesAndAi: excludeRemixesAndAi,
      );
      if (t != null && t.isNotEmpty) foundToken = t;
    }

    return foundToken;
  }

  /// Extracts a seed 11-char videoId from a YouTube Mix playlist ID when embedded (RD<vid>, RDAMVM<vid>, RDMM<vid>).
  static String? extractSeedVideoIdFromMixId(String playlistId) {
    if (playlistId.startsWith('RDAMVM') && playlistId.length == 17) {
      final cand = playlistId.substring(6, 17);
      if (RegExp(r'^[0-9A-Za-z_-]{11}$').hasMatch(cand)) return cand;
    }
    if (playlistId.startsWith('RDMM') && playlistId.length == 15) {
      final cand = playlistId.substring(4, 15);
      if (RegExp(r'^[0-9A-Za-z_-]{11}$').hasMatch(cand)) return cand;
    }
    if (playlistId.startsWith('RD') && playlistId.length == 13) {
      final cand = playlistId.substring(2, 13);
      if (RegExp(r'^[0-9A-Za-z_-]{11}$').hasMatch(cand)) return cand;
    }
    return null;
  }

  /// Result of fetching a YouTube Mix continuation batch (NewPipe `YoutubeMixPlaylistExtractor` architecture).
  /// Supports BOTH InnerTube continuation tokens AND sliding-window `videoId + playlistId` advancement
  /// so YouTube Mixes never stall or become finite!
  static Future<MixContinuationResult?> fetchNextMixBatch({
    required String playlistId,
    String? continuationToken,
    String? currentVideoId,
    String? currentParams,
    Set<String>? seenIds,
  }) async {
    Future<MixContinuationResult?> runMixQuery({
      String? token,
      String? videoId,
      String? params,
      required Set<String> seen,
    }) async {
      final Map<String, dynamic> requestBody = {
        "context": _webClientContext,
      };

      if (token != null && token.isNotEmpty) {
        requestBody["continuation"] = token;
      } else {
        final effectiveVid = (videoId != null && videoId.isNotEmpty)
            ? videoId
            : extractSeedVideoIdFromMixId(playlistId);
        if (effectiveVid != null && effectiveVid.isNotEmpty) {
          requestBody["videoId"] = effectiveVid;
        }
        requestBody["playlistId"] = playlistId;
        if (params != null && params.isNotEmpty) {
          requestBody["params"] = params;
        }
      }

      final resp = await http.post(
        Uri.parse('https://www.youtube.com/youtubei/v1/next?prettyPrint=false'),
        headers: _innerTubeJsonHeaders,
        body: jsonEncode(requestBody),
      ).timeout(const Duration(seconds: 8));

      if (resp.statusCode != 200) return null;

      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      final plData = json['continuationContents']?['playlistPanelContinuation'] ??
          json['contents']?['twoColumnWatchNextResults']?['playlist']?['playlist'] ??
          json['contents']?['singleColumnMusicWatchNextResultsRenderer']?['tabbedRenderer']
              ?['watchNextTabbedResultsRenderer']?['tabs']?[0]?['tabRenderer']?['content']
              ?['musicQueueRenderer']?['content']?['playlistPanelRenderer'];
      if (plData is! Map) return null;

      final contents = plData['contents'] as List? ?? [];
      final songs = <Song>[];
      String? nextContinuation;
      String? lastPanelVideoId;
      String? lastPanelParams;

      for (final item in contents) {
        if (item is! Map) continue;
        final contRenderer = item['continuationItemRenderer'];
        if (contRenderer is Map) {
          nextContinuation =
              contRenderer['continuationEndpoint']?['continuationCommand']?['token']?.toString();
          continue;
        }

        final renderer = item['playlistPanelVideoRenderer'];
        if (renderer is Map) {
          final vId = renderer['videoId']?.toString().trim();
          if (vId == null || vId.isEmpty) continue;

          // Always advance sliding-window cursor to the tail of the returned mix panel!
          lastPanelVideoId = vId;
          final endpoint = renderer['navigationEndpoint']?['watchEndpoint'];
          if (endpoint is Map) {
            final epVid = endpoint['videoId']?.toString();
            if (epVid != null && epVid.isNotEmpty) lastPanelVideoId = epVid;
            lastPanelParams = endpoint['params']?.toString() ?? lastPanelParams;
          }

          if (seen.add(vId)) {
            final trackTitle = _extractFullText(renderer['title']) ?? _extractText(renderer['title']) ?? 'YouTube Track';
            final trackAuthor = _extractText(renderer['shortBylineText']) ??
                _extractText(renderer['longBylineText']) ??
                'YouTube Artist';
            final meta = parseYouTubeMetadata(trackTitle, trackAuthor);
            final durText = _extractText(renderer['lengthText']);
            final thumbs = renderer['thumbnail']?['thumbnails'] as List?;
            var art = (thumbs != null && thumbs.isNotEmpty && thumbs.last is Map)
                ? (thumbs.last['url']?.toString() ?? 'https://i.ytimg.com/vi/$vId/hqdefault.jpg')
                : 'https://i.ytimg.com/vi/$vId/hqdefault.jpg';
            if (art.startsWith('//')) {
              art = 'https:$art';
            }

            songs.add(
              Song(
                id: 'yt_$vId',
                title: meta.cleanTitle,
                artist: meta.cleanArtist.isNotEmpty ? meta.cleanArtist : trackAuthor,
                duration: parseDurationText(durText),
                artworkUrl: art,
                streamUrl: 'https://www.youtube.com/watch?v=$vId',
                source: 'youtube_mix',
              ),
            );
          }
        }
      }

      if (nextContinuation == null) {
        final contList = plData['continuations'] as List?;
        if (contList != null && contList.isNotEmpty && contList.first is Map) {
          nextContinuation = contList.first['nextContinuationData']?['continuation']?.toString();
        }
      }

      return MixContinuationResult(
        songs: songs,
        continuationToken: nextContinuation,
        nextVideoId: lastPanelVideoId ?? videoId,
        nextParams: lastPanelParams ?? params,
      );
    }

    try {
      final seen = seenIds ?? <String>{};
      final primary = await runMixQuery(
        token: continuationToken,
        videoId: currentVideoId,
        params: currentParams,
        seen: seen,
      );

      // NewPipe sliding-window resilience: if a continuationToken was exhausted or returned 0 unseen
      // tracks, immediately pivot to videoId + playlistId sliding window!
      if ((primary == null || primary.songs.isEmpty) &&
          continuationToken != null &&
          continuationToken.isNotEmpty &&
          (currentVideoId != null || extractSeedVideoIdFromMixId(playlistId) != null)) {
        return await runMixQuery(
          token: null,
          videoId: primary?.nextVideoId ?? currentVideoId,
          params: primary?.nextParams ?? currentParams,
          seen: seen,
        );
      }

      // If sliding window with currentVideoId yielded 0 new songs (e.g. currentVideoId was near start of panel),
      // jump to the tail videoId of that panel to slide into brand-new unseen territory!
      if (primary != null &&
          primary.songs.isEmpty &&
          primary.nextVideoId != null &&
          primary.nextVideoId != currentVideoId) {
        return await runMixQuery(
          token: primary.continuationToken,
          videoId: primary.nextVideoId,
          params: primary.nextParams,
          seen: seen,
        );
      }

      return primary;
    } catch (e) {
      debugPrint('[YouTubeImporterService] Error fetching next mix batch: $e');
      return null;
    }
  }

  /// NewPipe-style extraction for YouTube Mixes (list=RD..., list=RDMM, RDCLAK..., radio mixes).
  /// Fetches rich initial batches and retains sliding-window + continuation state for infinite expansion.
  static Future<Playlist?> _importYouTubeMix(String? videoId, String playlistId) async {
    try {
      final songs = <Song>[];
      final seenIds = <String>{};
      String title = 'YouTube Mix';
      String author = 'YouTube Mix';
      String? currentVideoId = videoId ?? extractSeedVideoIdFromMixId(playlistId);
      String? currentParams;
      String? continuationToken;

      // For curated radio playlists like RDCLAK5uy_... or RDEM... that don't embed an 11-char videoId,
      // seed via InnerTube browse("VL<playlistId>") first just like NewPipe!
      if (currentVideoId == null) {
        final browseSeed = await fetchPlaylistPage(playlistId, seenIds: seenIds);
        if (browseSeed != null && browseSeed.songs.isNotEmpty) {
          if (browseSeed.title != null && browseSeed.title!.isNotEmpty) {
            title = browseSeed.title!;
          }
          songs.addAll(browseSeed.songs);
          currentVideoId = browseSeed.songs.last.id.replaceFirst('yt_', '');
          continuationToken = browseSeed.continuationToken;
          if (continuationToken != null && continuationToken.isNotEmpty) {
            // Curated browse playlist (like RDCLAK5uy_...) supports browse continuation directly too!
            prefetchPlaylistStreams(songs);
            return Playlist(
              id: 'yt_mix_$playlistId',
              title: title,
              description: 'YouTube Mix • Infinite Queue',
              songs: songs,
              createdAt: DateTime.now(),
              coverUrl: songs.first.artworkUrl,
              continuationToken: continuationToken,
              nextVideoId: currentVideoId,
              isMix: true,
            );
          }
        }
      }

      // Fetch initial batches via sliding-window InnerTube `next`
      for (int page = 0; page < 3; page++) {
        final result = await fetchNextMixBatch(
          playlistId: playlistId,
          continuationToken: continuationToken,
          currentVideoId: currentVideoId,
          currentParams: currentParams,
          seenIds: seenIds,
        );

        if (result == null) break;

        // CRITICAL: Always overwrite continuationToken (even when null) so consumed tokens
        // cleanly hand off to NewPipe's sliding-window videoId cursor!
        continuationToken = result.continuationToken;
        if (result.nextVideoId != null) currentVideoId = result.nextVideoId;
        if (result.nextParams != null) currentParams = result.nextParams;

        if (result.songs.isEmpty) {
          if (continuationToken == null && currentVideoId == null) break;
          break;
        }

        if (songs.isEmpty) {
          final first = result.songs.first;
          title = 'Mix - ${first.title}';
          author = first.artist;
        }

        songs.addAll(result.songs);

        if (continuationToken == null && currentVideoId == null) break;
      }

      if (songs.isNotEmpty) {
        prefetchPlaylistStreams(songs);
        return Playlist(
          id: 'yt_mix_$playlistId',
          title: title,
          description: 'YouTube Mix • $author • Infinite Queue',
          songs: songs,
          createdAt: DateTime.now(),
          coverUrl: songs.first.artworkUrl,
          continuationToken: continuationToken,
          nextVideoId: currentVideoId ?? songs.last.id.replaceFirst('yt_', ''),
          nextParams: currentParams,
          isMix: true,
        );
      }
    } catch (e) {
      debugPrint('Error importing YouTube Mix via next endpoint: $e');
    }
    return null;
  }

  static Future<YouTubePageResult?> _postInnerTubeBrowse(
    String cleanPid, {
    required bool useMusicRemix,
    String? continuationToken,
    Set<String>? seenIds,
    bool excludeCompilations = false,
    bool excludeRemixesAndAi = false,
  }) async {
    final uri = Uri.parse(
      useMusicRemix
          ? 'https://music.youtube.com/youtubei/v1/browse?prettyPrint=false'
          : 'https://www.youtube.com/youtubei/v1/browse?prettyPrint=false',
    );
    final headers = useMusicRemix ? _webRemixJsonHeaders : _innerTubeJsonHeaders;
    final body = <String, dynamic>{
      'context': useMusicRemix ? _webRemixClientContext : _webClientContext,
    };

    if (continuationToken != null && continuationToken.isNotEmpty) {
      body['continuation'] = continuationToken;
    } else {
      body['browseId'] = cleanPid.startsWith('VL') ? cleanPid : 'VL$cleanPid';
    }

    final resp = await HttpClientPool.client
        .post(uri, headers: headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 8));
    if (resp.statusCode != 200) return null;

    final json = jsonDecode(resp.body) as Map<String, dynamic>;
    final seen = seenIds ?? <String>{};
    final songs = <Song>[];

    String? plTitle;
    String? plDesc;
    if (continuationToken == null) {
      plTitle = json['metadata']?['playlistMetadataRenderer']?['title']?.toString() ??
          _extractFullText(json['header']?['playlistHeaderRenderer']?['title']) ??
          _extractFullText(json['header']?['musicResponsiveHeaderRenderer']?['title']) ??
          _extractFullText(json['header']?['pageHeaderRenderer']?['pageTitle']) ??
          json['microformat']?['microformatDataRenderer']?['title']?.toString();
      plDesc = json['metadata']?['playlistMetadataRenderer']?['description']?.toString() ??
          _extractFullText(json['header']?['playlistHeaderRenderer']?['description']) ??
          json['microformat']?['microformatDataRenderer']?['description']?.toString();
    }

    final nextToken = _walkInnerTubeItems(
      json,
      songs,
      seen,
      source: 'youtube',
      excludeCompilations: excludeCompilations,
      excludeRemixesAndAi: excludeRemixesAndAi,
    );

    if (songs.isEmpty && continuationToken == null) return null;

    return YouTubePageResult(
      songs: songs,
      continuationToken: nextToken,
      title: plTitle,
      description: plDesc,
      coverUrl: songs.isNotEmpty ? songs.first.artworkUrl : null,
    );
  }

  /// Fetches a YouTube Music editorial/chart playlist page via `WEB_REMIX` (`gl: US`, `hl: en`).
  static Future<YouTubePageResult?> fetchMusicPlaylistPage(
    String playlistId, {
    String? continuationToken,
    Set<String>? seenIds,
    bool excludeCompilations = true,
    bool excludeRemixesAndAi = true,
  }) async {
    try {
      final cleanPid = playlistId.replaceFirst('yt_pl_', '').replaceFirst('yt_mix_', '').trim();
      return await _postInnerTubeBrowse(
        cleanPid,
        useMusicRemix: true,
        continuationToken: continuationToken,
        seenIds: seenIds,
        excludeCompilations: excludeCompilations,
        excludeRemixesAndAi: excludeRemixesAndAi,
      );
    } catch (e) {
      debugPrint('[YouTubeImporterService] fetchMusicPlaylistPage error for $playlistId: $e');
      return null;
    }
  }

  /// NewPipe `YoutubePlaylistExtractor` implementation via InnerTube `browse` (`VL<playlistId>` + continuation).
  /// Supports standard playlists of ANY length (100, 500, 5,000+ songs) page by page!
  static Future<YouTubePageResult?> fetchPlaylistPage(
    String playlistId, {
    String? continuationToken,
    Set<String>? seenIds,
  }) async {
    try {
      final cleanPid = playlistId.replaceFirst('yt_pl_', '').replaceFirst('yt_mix_', '').trim();
      final preferMusicFirst = cleanPid.startsWith('RDCLAK') ||
          cleanPid.startsWith('VLRDCLAK') ||
          cleanPid.startsWith('OLAK') ||
          cleanPid.startsWith('VLOLAK');

      final primary = await _postInnerTubeBrowse(
        cleanPid,
        useMusicRemix: preferMusicFirst,
        continuationToken: continuationToken,
        seenIds: seenIds,
      );
      if (primary != null && primary.songs.isNotEmpty) {
        return primary;
      }

      final secondary = await _postInnerTubeBrowse(
        cleanPid,
        useMusicRemix: !preferMusicFirst,
        continuationToken: continuationToken,
        seenIds: seenIds,
      );
      return secondary;
    } catch (e) {
      debugPrint('[YouTubeImporterService] fetchPlaylistPage error for $playlistId: $e');
      return null;
    }
  }

  /// Import either a video, standard playlist, or Mix from any YouTube / YouTube Music URL
  static Future<YouTubeImportResult> importFromUrl(String url) async {
    final clean = url.trim();
    final type = detectUrlType(clean);

    if (type == YouTubeImportType.playlist) {
      final playlistId = extractPlaylistId(clean);
      final videoId = extractVideoId(clean);

      if (playlistId == null) {
        return const YouTubeImportResult(type: YouTubeImportType.unknown, error: 'Invalid YouTube Playlist URL');
      }

      // 1. Only true endless YouTube Mixes (`RD...` excluding `RDCLAK`, and `UL...`) use Infinite Mix Engine.
      if (isMixPlaylistId(playlistId)) {
        final mixPlaylist = await _importYouTubeMix(videoId, playlistId);
        if (mixPlaylist != null && mixPlaylist.songs.isNotEmpty) {
          return YouTubeImportResult(type: YouTubeImportType.playlist, playlist: mixPlaylist);
        }
      }

      // 2. Finite Standard / Curated / Album Playlists (`PL...`, `OLAK5uy_...`, `RDCLAK5uy_...`, `UU...`)
      try {
        final seenIds = <String>{};
        final firstPage = await fetchPlaylistPage(playlistId, seenIds: seenIds);
        if (firstPage != null && firstPage.songs.isNotEmpty) {
          final allSongs = List<Song>.from(firstPage.songs);
          String? nextToken = firstPage.continuationToken;

          // Fetch one extra page eagerly so up to ~200 tracks are immediately ready,
          // while preserving `nextToken` on the Playlist for finite scroll-to-end pagination!
          if (nextToken != null && nextToken.isNotEmpty) {
            final secondPage = await fetchPlaylistPage(
              playlistId,
              continuationToken: nextToken,
              seenIds: seenIds,
            );
            if (secondPage != null && secondPage.songs.isNotEmpty) {
              allSongs.addAll(secondPage.songs);
              nextToken = secondPage.continuationToken;
            }
          }

          prefetchPlaylistStreams(allSongs);
          final playlist = Playlist(
            id: 'yt_pl_$playlistId',
            title: (firstPage.title != null && firstPage.title!.trim().isNotEmpty)
                ? firstPage.title!.trim()
                : 'YouTube Playlist',
            description: firstPage.description ?? 'Imported YouTube Playlist',
            songs: allSongs,
            createdAt: DateTime.now(),
            coverUrl: allSongs.first.artworkUrl,
            continuationToken: nextToken,
            isMix: false,
          );
          return YouTubeImportResult(type: YouTubeImportType.playlist, playlist: playlist);
        }
      } catch (e) {
        debugPrint('[YouTubeImporterService] InnerTube browse playlist fallback: $e');
      }

      // 3. Fallback: youtube_explode_dart stream (finite playlist only — never convert to a Mix!)
      try {
        String title = 'YouTube Playlist';
        String description = 'Imported YouTube Playlist';

        try {
          final ytPlaylist = await _yt.playlists.get(playlistId);
          if (ytPlaylist.title.isNotEmpty) title = ytPlaylist.title;
          description = ytPlaylist.description;
        } catch (_) {}

        final songs = <Song>[];
        try {
          await for (final video in _yt.playlists.getVideos(playlistId)) {
            final trackId = 'yt_${video.id.value}';
            final artwork = video.thumbnails.highResUrl.isNotEmpty
                ? video.thumbnails.highResUrl
                : video.thumbnails.standardResUrl;

            final meta = parseYouTubeMetadata(video.title, video.author);
            songs.add(
              Song(
                id: trackId,
                title: meta.cleanTitle,
                artist: meta.cleanArtist.isNotEmpty ? meta.cleanArtist : video.author,
                duration: video.duration ?? const Duration(minutes: 3, seconds: 30),
                artworkUrl: artwork,
                streamUrl: 'https://www.youtube.com/watch?v=${video.id.value}',
                source: 'youtube',
              ),
            );
          }
        } catch (e) {
          debugPrint('getVideos fallback triggered: $e');
        }

        if (songs.isEmpty) {
          if (isMixPlaylistId(playlistId)) {
            final fallbackMix = await _importYouTubeMix(videoId, playlistId);
            if (fallbackMix != null && fallbackMix.songs.isNotEmpty) {
              return YouTubeImportResult(type: YouTubeImportType.playlist, playlist: fallbackMix);
            }
          }
          return const YouTubeImportResult(type: YouTubeImportType.playlist, error: 'No playable tracks found in playlist');
        }

        prefetchPlaylistStreams(songs);
        final playlist = Playlist(
          id: 'yt_pl_$playlistId',
          title: title,
          description: description,
          songs: songs,
          createdAt: DateTime.now(),
          coverUrl: songs.first.artworkUrl,
          isMix: false,
        );

        return YouTubeImportResult(type: YouTubeImportType.playlist, playlist: playlist);
      } catch (e) {
        return YouTubeImportResult(type: YouTubeImportType.playlist, error: e.toString());
      }
    } else if (type == YouTubeImportType.video) {
      final videoId = extractVideoId(clean);
      if (videoId == null) {
        return const YouTubeImportResult(type: YouTubeImportType.unknown, error: 'Invalid YouTube Video URL');
      }

      try {
        final video = await _yt.videos.get(videoId);
        final streamUrl = 'https://www.youtube.com/watch?v=$videoId';
        final artwork = video.thumbnails.highResUrl.isNotEmpty
            ? video.thumbnails.highResUrl
            : video.thumbnails.standardResUrl;

        final meta = parseYouTubeMetadata(video.title, video.author);
        final song = Song(
          id: 'yt_${video.id.value}',
          title: meta.cleanTitle,
          artist: meta.cleanArtist.isNotEmpty ? meta.cleanArtist : video.author,
          duration: video.duration ?? const Duration(minutes: 3, seconds: 30),
          artworkUrl: artwork,
          streamUrl: streamUrl,
          source: 'youtube',
        );

        return YouTubeImportResult(type: YouTubeImportType.video, song: song);
      } catch (e) {
        return YouTubeImportResult(type: YouTubeImportType.video, error: e.toString());
      }
    }

    return const YouTubeImportResult(type: YouTubeImportType.unknown, error: 'Unrecognized YouTube URL');
  }

  /// NewPipe-style Paged InnerTube Search (`YoutubeSearchExtractor` architecture).
  /// Supports `continuationToken` for infinite scroll across Search & Categories!
  static Future<YouTubePageResult> searchYouTubePaged(
    String query, {
    String? continuationToken,
    Set<String>? seenIds,
    int? maxItems,
    bool videosOnly = true,
    bool excludeCompilations = false,
    bool excludeRemixesAndAi = false,
  }) async {
    final seen = seenIds ?? <String>{};
    try {
      final Map<String, dynamic> reqMap = {
        "context": _webClientContext,
      };

      if (continuationToken != null && continuationToken.isNotEmpty) {
        reqMap["continuation"] = continuationToken;
      } else {
        reqMap["query"] = query;
        if (videosOnly) {
          // NewPipe protobuf filter for Videos only (prevents channels/shelves from eating result slots)
          reqMap["params"] = "EgIQAQ==";
        }
      }

      final resp = await HttpClientPool.client.post(
        Uri.parse('https://www.youtube.com/youtubei/v1/search?prettyPrint=false'),
        headers: _innerTubeJsonHeaders,
        body: jsonEncode(reqMap),
      ).timeout(const Duration(seconds: 8));

      if (resp.statusCode == 200) {
        final json = jsonDecode(resp.body) as Map<String, dynamic>;
        final songs = <Song>[];
        final nextToken = _walkInnerTubeItems(
          json,
          songs,
          seen,
          source: 'youtube',
          maxItems: maxItems,
          excludeCompilations: excludeCompilations,
          excludeRemixesAndAi: excludeRemixesAndAi,
        );

        if (songs.isNotEmpty || continuationToken != null) {
          return YouTubePageResult(
            songs: songs,
            continuationToken: nextToken,
          );
        }
      }
    } catch (e) {
      debugPrint('InnerTube paged search error: $e');
    }

    // Fallbacks only apply when fetching initial Page 1 (no continuation token)
    if (continuationToken != null && continuationToken.isNotEmpty) {
      return const YouTubePageResult(songs: []);
    }

    final effectiveLimit = maxItems ?? 50;

    // Fallback 1: YoutubeExplode search
    try {
      final searchList = await _yt.search.search(query).timeout(const Duration(seconds: 5));
      final fallbackSongs = <Song>[];
      for (final video in searchList.take(effectiveLimit)) {
        if (!seen.add(video.id.value)) continue;
        if (excludeCompilations && isCompilationOrCountdownTitle(video.title)) continue;
        if (excludeRemixesAndAi && isRemixOrAiTitleOrArtist(video.title, video.author)) continue;
        final dur = video.duration;
        if (excludeCompilations && dur != null && (dur.inSeconds < 25 || dur.inSeconds > 600)) continue;
        final meta = parseYouTubeMetadata(video.title, video.author);
        if (excludeCompilations && isCompilationOrCountdownTitle(meta.cleanTitle)) continue;
        if (excludeRemixesAndAi && isRemixOrAiTitleOrArtist(meta.cleanTitle, meta.cleanArtist)) continue;
        fallbackSongs.add(
          Song(
            id: 'yt_${video.id.value}',
            title: meta.cleanTitle,
            artist: meta.cleanArtist.isNotEmpty ? meta.cleanArtist : video.author,
            duration: video.duration ?? const Duration(minutes: 3, seconds: 30),
            artworkUrl: video.thumbnails.highResUrl.isNotEmpty
                ? video.thumbnails.highResUrl
                : 'https://i.ytimg.com/vi/${video.id.value}/hqdefault.jpg',
            streamUrl: 'https://www.youtube.com/watch?v=${video.id.value}',
            source: 'youtube',
          ),
        );
      }
      if (fallbackSongs.isNotEmpty) {
        return YouTubePageResult(songs: fallbackSongs);
      }
    } catch (e) {
      debugPrint('[YouTube Search] YoutubeExplode fallback error: $e');
    }

    // Fallback 2: Piped API search
    try {
      final pipedItems = await PipedService.search(query);
      if (pipedItems.isNotEmpty) {
        final pipedSongs = <Song>[];
        for (final item in pipedItems.take(effectiveLimit)) {
          final rawUrl = item['url'] as String? ?? '';
          final vid = extractVideoId(rawUrl) ?? rawUrl.replaceFirst('/watch?v=', '').split('&').first.trim();
          if (vid.isEmpty || !seen.add(vid)) continue;
          final durSecs = (item['duration'] as num?)?.toInt() ?? 210;
          final rawTitle = item['title'] as String? ?? 'YouTube Track';
          final rawAuthor = item['uploaderName'] as String? ?? 'Artist';
          if (excludeCompilations &&
              (isCompilationOrCountdownTitle(rawTitle) ||
                  (durSecs > 0 && (durSecs < 25 || durSecs > 600)))) {
            continue;
          }
          if (excludeRemixesAndAi && isRemixOrAiTitleOrArtist(rawTitle, rawAuthor)) continue;
          final meta = parseYouTubeMetadata(rawTitle, rawAuthor);
          if (excludeCompilations && isCompilationOrCountdownTitle(meta.cleanTitle)) continue;
          if (excludeRemixesAndAi && isRemixOrAiTitleOrArtist(meta.cleanTitle, meta.cleanArtist)) continue;
          pipedSongs.add(
            Song(
              id: 'yt_$vid',
              title: meta.cleanTitle,
              artist: meta.cleanArtist.isNotEmpty ? meta.cleanArtist : rawAuthor,
              duration: Duration(seconds: durSecs),
              artworkUrl: item['thumbnail'] as String? ?? 'https://i.ytimg.com/vi/$vid/hqdefault.jpg',
              streamUrl: 'https://www.youtube.com/watch?v=$vid',
              source: 'youtube',
            ),
          );
        }
        if (pipedSongs.isNotEmpty) {
          return YouTubePageResult(songs: pipedSongs);
        }
      }
    } catch (e) {
      debugPrint('[YouTube Search] Piped search fallback error: $e');
    }

    return const YouTubePageResult(songs: []);
  }

  /// Alias for searchYouTube
  static Future<List<Song>> searchInnerTube(String query, {int limit = 50}) =>
      searchYouTube(query, limit: limit);

  /// NewPipe-style InnerTube music search returning full-length tracks with high-resolution thumbnails
  static Future<List<Song>> searchYouTube(String query, {int limit = 50}) async {
    final page = await searchYouTubePaged(query, maxItems: limit);
    return page.songs;
  }
}

class _FastInnerTubeProfile {
  final String key;
  final String clientId;
  final String clientVersion;
  final String endpointUrl;
  final String playerUserAgent;
  final String? originHeader;
  final String? refererHeader;
  final String apiFormatVersion;
  final bool includeCpnInUrlAndBody;
  final Map<String, dynamic> clientContext;

  const _FastInnerTubeProfile({
    required this.key,
    required this.clientId,
    required this.clientVersion,
    required this.endpointUrl,
    required this.playerUserAgent,
    required this.clientContext,
    this.originHeader,
    this.refererHeader,
    this.apiFormatVersion = '1',
    this.includeCpnInUrlAndBody = false,
  });

  Map<String, String> get playbackHeaders => const <String, String>{};

  Map<String, String> playerHeaders({String? visitorData}) => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'User-Agent': playerUserAgent,
        'X-Goog-Api-Format-Version': apiFormatVersion,
        if (originHeader != null) ...{
          'X-Youtube-Client-Name': clientId,
          'X-Youtube-Client-Version': clientVersion,
          'Origin': originHeader!,
          if (refererHeader != null) 'Referer': refererHeader!,
        },
        if (visitorData != null && visitorData.isNotEmpty) 'X-Goog-Visitor-Id': visitorData,
      };
}
