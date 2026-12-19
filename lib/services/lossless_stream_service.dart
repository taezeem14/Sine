import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/song.dart';
import 'http_client_pool.dart';

@immutable
class AudioCodecSpec {
  final String codec;
  final String label;
  final bool isLossless;
  final bool isLocal;

  const AudioCodecSpec({
    required this.codec,
    required this.label,
    required this.isLossless,
    this.isLocal = false,
  });
}

/// Provides native Lossless FLAC & ALAC streaming across three sanctioned paths:
/// 1. Public DRM-free 16-bit/24-bit FLAC & ALAC catalog streaming via Internet Archive's official API
/// 2. Curated zero-auth 16-bit & 24-bit/96kHz Lossless FLAC audiophile radio streams
/// 3. Self-hosted OpenSubsonic / Navidrome / Gonic server bit-perfect `format=raw` FLAC & ALAC streaming
/// 4. Direct `.flac` / `.alac` / `.wav` / `.aiff` HTTP(S) stream URL playback
class LosslessStreamService {
  LosslessStreamService._();

  static const String _archiveUserAgent = 'SineMusicClient/1.5 (Android; GPL-3.0)';

  /// Verified public zero-login lossless FLAC radio stations.
  /// Radio Paradise artwork & now-playing metadata are hydrated live via
  /// [fetchCuratedFlacRadioStreams] (`api.radioparadise.com/api/now_playing`).
  static const List<Song> curatedFlacRadioStreams = <Song>[
    Song(
      id: 'flac_radio_rp_main',
      title: 'Radio Paradise — Main Mix',
      artist: 'Eclectic Rock, Indie & World • 16-bit FLAC',
      duration: Duration.zero,
      artworkUrl: '',
      streamUrl: 'https://stream.radioparadise.com/flacm',
      source: 'lossless_flac',
    ),
    Song(
      id: 'flac_radio_rp_mellow',
      title: 'Radio Paradise — Mellow Mix',
      artist: 'Acoustic, Folk & Ambient • 16-bit FLAC',
      duration: Duration.zero,
      artworkUrl: '',
      streamUrl: 'https://stream.radioparadise.com/mellow-flacm',
      source: 'lossless_flac',
    ),
    Song(
      id: 'flac_radio_rp_rock',
      title: 'Radio Paradise — Rock Mix',
      artist: 'Classic & Modern Guitar Rock • 16-bit FLAC',
      duration: Duration.zero,
      artworkUrl: '',
      streamUrl: 'https://stream.radioparadise.com/rock-flacm',
      source: 'lossless_flac',
    ),
    Song(
      id: 'flac_radio_rp_global',
      title: 'Radio Paradise — Global Mix',
      artist: 'Global Beats & Leftfield • 16-bit FLAC',
      duration: Duration.zero,
      artworkUrl: '',
      streamUrl: 'https://stream.radioparadise.com/global-flacm',
      source: 'lossless_flac',
    ),
    Song(
      id: 'flac_radio_jbradio2',
      title: 'JB Radio-2 — Audiophile',
      artist: 'Commercial-Free Eclectic • 16-bit FLAC',
      duration: Duration.zero,
      artworkUrl: '',
      streamUrl: 'https://maggie.torontocast.com:8076/flac',
      source: 'lossless_flac',
    ),
  ];

  static const Map<String, int> _radioParadiseChannelById = <String, int>{
    'flac_radio_rp_main': 0,
    'flac_radio_rp_mellow': 1,
    'flac_radio_rp_rock': 2,
    'flac_radio_rp_global': 3,
  };

  static List<Song>? _cachedLiveRadioStreams;
  static DateTime? _cachedLiveRadioAt;
  static final Map<String, String> _archiveArtworkFallbackCache = <String, String>{};

  @visibleForTesting
  static void clearRadioCacheForTest() {
    _cachedLiveRadioStreams = null;
    _cachedLiveRadioAt = null;
    _archiveArtworkFallbackCache.clear();
  }

  /// Hydrates [curatedFlacRadioStreams] with live current-track cover art and metadata
  /// from Radio Paradise's official `now_playing` API (`chan=0..3`), cached for 45 seconds.
  static Future<List<Song>> fetchCuratedFlacRadioStreams({
    bool forceRefresh = false,
    http.Client? client,
  }) async {
    final now = DateTime.now();
    if (!forceRefresh &&
        client == null &&
        _cachedLiveRadioStreams != null &&
        _cachedLiveRadioAt != null &&
        now.difference(_cachedLiveRadioAt!) < const Duration(seconds: 45)) {
      return _cachedLiveRadioStreams!;
    }

    final httpClient = client ?? HttpClientPool.client;
    final hydrated = await Future.wait(
      curatedFlacRadioStreams.map((station) async {
        final chan = _radioParadiseChannelById[station.id];
        if (chan == null) return station;
        try {
          final uri = Uri.https('api.radioparadise.com', '/api/now_playing', {'chan': '$chan'});
          final resp = await httpClient
              .get(uri, headers: const {'User-Agent': _archiveUserAgent})
              .timeout(const Duration(seconds: 4));
          if (resp.statusCode != 200) return station;
          final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
          if (decoded is! Map) return station;
          final rawCover = (decoded['cover_med'] ?? decoded['cover'] ?? '')
              .toString()
              .replaceAll(r'\/', '/')
              .trim();
          final cover = rawCover.startsWith('http://') || rawCover.startsWith('https://')
              ? rawCover
              : station.artworkUrl;
          final artist = decoded['artist']?.toString().trim() ?? '';
          final title = decoded['title']?.toString().trim() ?? '';
          final nowPlayingLine = (artist.isNotEmpty && title.isNotEmpty)
              ? '$artist — $title • 16-bit FLAC'
              : station.artist;
          return station.copyWith(
            artworkUrl: cover,
            artist: nowPlayingLine,
          );
        } catch (_) {
          return station;
        }
      }),
    );

    if (client == null) {
      _cachedLiveRadioStreams = hydrated;
      _cachedLiveRadioAt = now;
    }
    return hydrated;
  }

  static Future<String> _lookupItunesArtworkFallback(
    String artist,
    String albumOrTitle,
    http.Client client,
  ) async {
    final term = '$artist $albumOrTitle'.trim();
    if (term.isEmpty) return '';
    final key = term.toLowerCase();
    final cached = _archiveArtworkFallbackCache[key];
    if (cached != null) return cached;
    try {
      final uri = Uri.https('itunes.apple.com', '/search', <String, String>{
        'term': term,
        'media': 'music',
        'entity': 'album',
        'limit': '1',
      });
      final resp = await client.get(uri).timeout(const Duration(milliseconds: 2500));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
        final results = decoded is Map ? decoded['results'] : null;
        if (results is List && results.isNotEmpty && results.first is Map) {
          final rawArt = (results.first as Map)['artworkUrl100']?.toString().trim() ?? '';
          if (rawArt.isNotEmpty) {
            final hd = rawArt.replaceAll('100x100bb', '600x600bb');
            _archiveArtworkFallbackCache[key] = hd;
            return hd;
          }
        }
      }
    } catch (_) {}
    _archiveArtworkFallbackCache[key] = '';
    return '';
  }

  /// Returns true when [url] (or [source]) represents a direct HTTP(S) audio stream
  /// (including `.flac`, `.alac`, `.wav`, `.aiff`, `/flacm`, and Subsonic `stream.view`)
  /// rather than a YouTube webpage needing InnerTube extraction.
  static bool isDirectAudioStreamUrl(String url, {String source = ''}) {
    final trimmed = url.trim();
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      return false;
    }
    final uri = Uri.tryParse(trimmed);
    final host = uri?.host.toLowerCase() ?? '';
    if (host.contains('youtube.com') || host.contains('youtu.be')) {
      return false;
    }
    if (host.contains('googlevideo.com')) {
      return true;
    }

    final lowerSrc = source.toLowerCase().trim();
    if (lowerSrc.startsWith('lossless') ||
        lowerSrc.startsWith('subsonic') ||
        lowerSrc == 'direct_stream') {
      return true;
    }

    final pathLower = (uri?.path ?? trimmed).toLowerCase();
    final queryLower = (uri?.query ?? '').toLowerCase();
    const audioExts = <String>[
      '.flac',
      '.alac',
      '.wav',
      '.aiff',
      '.aif',
      '.m4a',
      '.mp3',
      '.aac',
      '.opus',
      '.ogg',
      '.webm',
    ];
    if (audioExts.any((ext) => pathLower.endsWith(ext) || pathLower.contains('$ext?'))) {
      return true;
    }
    if (pathLower.endsWith('/flac') ||
        pathLower.endsWith('/flacm') ||
        pathLower.contains('/stream.view') ||
        pathLower.contains('/rest/stream') ||
        queryLower.contains('format=flac') ||
        queryLower.contains('format=alac') ||
        queryLower.contains('format=raw')) {
      return true;
    }
    return false;
  }

  /// Accurately inspects the active [Song] and resolved [activeStreamUrl] to report
  /// the genuine codec and lossless/lossy format without fake badges.
  static AudioCodecSpec describeSongCodec(Song? song, {String? activeStreamUrl}) {
    if (song == null) {
      return const AudioCodecSpec(codec: 'AUDIO', label: 'PCM AUDIO', isLossless: false);
    }

    final src = song.source.toLowerCase().trim();
    final rawStream = (activeStreamUrl != null && activeStreamUrl.trim().isNotEmpty)
        ? activeStreamUrl.trim()
        : song.streamUrl.trim();
    final lower = rawStream.toLowerCase();
    final isLocal = src == 'device' ||
        src == 'download' ||
        lower.startsWith('content://') ||
        lower.startsWith('file://') ||
        lower.startsWith('/') ||
        RegExp(r'^[a-z]:[\\/]').hasMatch(lower);

    if (src == 'lossless_flac_24') {
      return const AudioCodecSpec(
        codec: 'FLAC',
        label: '24-BIT FLAC • LOSSLESS',
        isLossless: true,
      );
    }
    if (src == 'lossless_flac' || src == 'subsonic_flac') {
      return const AudioCodecSpec(
        codec: 'FLAC',
        label: 'FLAC • LOSSLESS',
        isLossless: true,
      );
    }
    if (src == 'lossless_alac' || src == 'subsonic_alac') {
      return const AudioCodecSpec(
        codec: 'ALAC',
        label: 'ALAC • LOSSLESS',
        isLossless: true,
      );
    }
    if (src == 'lossless_wav' || src == 'subsonic_wav') {
      return const AudioCodecSpec(
        codec: 'WAV',
        label: 'WAV • UNCOMPRESSED PCM',
        isLossless: true,
      );
    }

    if (lower.contains('.flac') ||
        lower.endsWith('/flac') ||
        lower.endsWith('/flacm') ||
        lower.contains('format=flac')) {
      return AudioCodecSpec(
        codec: 'FLAC',
        label: isLocal ? 'LOCAL • FLAC LOSSLESS' : 'FLAC • LOSSLESS',
        isLossless: true,
        isLocal: isLocal,
      );
    }
    if (lower.contains('.alac') || lower.contains('format=alac')) {
      return AudioCodecSpec(
        codec: 'ALAC',
        label: isLocal ? 'LOCAL • ALAC LOSSLESS' : 'ALAC • LOSSLESS',
        isLossless: true,
        isLocal: isLocal,
      );
    }
    if (lower.contains('.wav') || lower.contains('format=wav')) {
      return AudioCodecSpec(
        codec: 'WAV',
        label: isLocal ? 'LOCAL • WAV PCM' : 'WAV • PCM',
        isLossless: true,
        isLocal: isLocal,
      );
    }
    if (lower.contains('.aiff') || lower.contains('.aif')) {
      return AudioCodecSpec(
        codec: 'AIFF',
        label: isLocal ? 'LOCAL • AIFF PCM' : 'AIFF • PCM',
        isLossless: true,
        isLocal: isLocal,
      );
    }
    if (lower.contains('itag=251') ||
        lower.contains('itag=250') ||
        lower.contains('itag=249') ||
        lower.contains('mime=audio%2fwebm') ||
        lower.contains('mime=audio/webm') ||
        lower.endsWith('.opus') ||
        lower.endsWith('.webm')) {
      return AudioCodecSpec(
        codec: 'OPUS',
        label: isLocal ? 'LOCAL • OPUS' : 'OPUS • 48 kHz',
        isLossless: false,
        isLocal: isLocal,
      );
    }
    if (lower.contains('itag=140') ||
        lower.contains('itag=141') ||
        lower.contains('mime=audio%2fmp4') ||
        lower.contains('mime=audio/mp4') ||
        lower.endsWith('.aac') ||
        lower.endsWith('.m4a')) {
      return AudioCodecSpec(
        codec: isLocal && lower.endsWith('.m4a') ? 'M4A' : 'AAC',
        label: isLocal ? 'LOCAL • M4A / AAC' : 'AAC • 44.1 kHz',
        isLossless: false,
        isLocal: isLocal,
      );
    }
    if (lower.endsWith('.mp3')) {
      return AudioCodecSpec(
        codec: 'MP3',
        label: isLocal ? 'LOCAL • MP3' : 'MP3 STREAM',
        isLossless: false,
        isLocal: isLocal,
      );
    }
    if (lower.endsWith('.ogg')) {
      return AudioCodecSpec(
        codec: 'OGG',
        label: isLocal ? 'LOCAL • OGG VORBIS' : 'OGG VORBIS',
        isLossless: false,
        isLocal: isLocal,
      );
    }
    if (isLocal) {
      return const AudioCodecSpec(
        codec: 'LOCAL',
        label: 'LOCAL • DEVICE AUDIO',
        isLossless: false,
        isLocal: true,
      );
    }
    return const AudioCodecSpec(
      codec: 'OPUS',
      label: 'OPUS / AAC STREAM',
      isLossless: false,
    );
  }

  /// Creates a playable [Song] from any direct HTTP(S) `.flac`, `.alac`, `.m4a`, `.wav`, or radio stream URL.
  static Song? songFromDirectStreamUrl(
    String rawUrl, {
    String? customTitle,
    String? customArtist,
  }) {
    final trimmed = rawUrl.trim();
    if (!isDirectAudioStreamUrl(trimmed)) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;

    final lower = trimmed.toLowerCase();
    String source = 'direct_stream';
    if (lower.contains('24bit') || lower.contains('96khz')) {
      source = 'lossless_flac_24';
    } else if (lower.contains('.flac') ||
        lower.endsWith('/flac') ||
        lower.endsWith('/flacm') ||
        lower.contains('format=flac')) {
      source = 'lossless_flac';
    } else if (lower.contains('.alac') || lower.contains('format=alac')) {
      source = 'lossless_alac';
    } else if (lower.contains('.wav') || lower.contains('format=wav')) {
      source = 'lossless_wav';
    }

    String derivedTitle = (customTitle ?? '').trim();
    if (derivedTitle.isEmpty) {
      final lastSeg = uri.pathSegments.isNotEmpty
          ? Uri.decodeComponent(uri.pathSegments.last)
          : uri.host;
      final dot = lastSeg.lastIndexOf('.');
      final cleanSeg = (dot > 0 ? lastSeg.substring(0, dot) : lastSeg)
          .replaceAll(RegExp(r'[_\-]+'), ' ')
          .trim();
      derivedTitle = cleanSeg.isNotEmpty ? cleanSeg : 'Lossless Stream';
    }

    final derivedArtist = (customArtist != null && customArtist.trim().isNotEmpty)
        ? customArtist.trim()
        : uri.host;

    return Song(
      id: 'stream_${trimmed.hashCode.abs()}',
      title: derivedTitle,
      artist: derivedArtist,
      duration: Duration.zero,
      artworkUrl: '',
      streamUrl: trimmed,
      source: source,
    );
  }

  static Duration _parseDuration(dynamic raw) {
    if (raw == null) return Duration.zero;
    if (raw is num) {
      return Duration(milliseconds: (raw.toDouble() * 1000).round().clamp(0, 86400000));
    }
    final str = raw.toString().trim();
    if (str.isEmpty) return Duration.zero;
    if (str.contains(':')) {
      final parts = str.split(':').map((e) => double.tryParse(e.trim()) ?? 0).toList();
      if (parts.length == 2) {
        return Duration(seconds: (parts[0] * 60 + parts[1]).round());
      } else if (parts.length == 3) {
        return Duration(seconds: (parts[0] * 3600 + parts[1] * 60 + parts[2]).round());
      }
    }
    final secs = double.tryParse(str);
    if (secs != null && secs > 0) {
      return Duration(milliseconds: (secs * 1000).round());
    }
    return Duration.zero;
  }

  /// Searches Internet Archive's open lossless audio catalog for DRM-free 16-bit/24-bit FLAC & ALAC tracks.
  static Future<List<Song>> searchArchiveLossless(
    String query, {
    int maxItems = 6,
    int maxTracks = 24,
    http.Client? client,
  }) async {
    final httpClient = client ?? HttpClientPool.client;
    final cleaned = query
        .trim()
        .replaceAll(RegExp(r'["\\()]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    final String luceneQuery;
    if (cleaned.isEmpty || cleaned.toLowerCase() == 'featured') {
      luceneQuery =
          'mediatype:(audio) AND format:(Flac OR "24bit Flac" OR "Apple Lossless") AND NOT collection:(librivoxaudio)';
    } else {
      luceneQuery =
          'mediatype:(audio) AND format:(Flac OR "24bit Flac" OR "Apple Lossless") AND ($cleaned)';
    }

    final searchUri = Uri.https('archive.org', '/advancedsearch.php', <String, dynamic>{
      'q': luceneQuery,
      'fl[]': <String>['identifier', 'title', 'creator'],
      'sort[]': 'downloads desc',
      'rows': maxItems.clamp(1, 12).toString(),
      'page': '1',
      'output': 'json',
    });

    try {
      final resp = await httpClient
          .get(searchUri, headers: const {'User-Agent': _archiveUserAgent})
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return const <Song>[];

      final root = jsonDecode(utf8.decode(resp.bodyBytes));
      final dynamic respObj = root is Map ? root['response'] : null;
      final dynamic docs = respObj is Map ? respObj['docs'] : null;
      if (docs is! List || docs.isEmpty) return const <Song>[];

      final futures = <Future<List<Song>>>[];
      for (final doc in docs.take(maxItems)) {
        if (doc is! Map) continue;
        final identifier = doc['identifier']?.toString().trim() ?? '';
        if (identifier.isEmpty) continue;
        final fallbackTitle = doc['title']?.toString().trim() ?? identifier;
        final rawCreator = doc['creator'];
        final fallbackCreator = rawCreator is List
            ? rawCreator.firstOrNull?.toString().trim() ?? 'Archive Lossless'
            : (rawCreator?.toString().trim() ?? 'Archive Lossless');

        futures.add(
          _fetchArchiveItemLosslessTracks(
            identifier: identifier,
            fallbackAlbumTitle: fallbackTitle,
            fallbackArtist: fallbackCreator,
            client: httpClient,
          ),
        );
      }

      final batches = await Future.wait(futures);
      final results = <Song>[];
      final seenUrls = <String>{};
      for (final batch in batches) {
        for (final song in batch) {
          if (seenUrls.add(song.streamUrl)) {
            results.add(song);
            if (results.length >= maxTracks) return results;
          }
        }
      }
      return results;
    } catch (e) {
      debugPrint('[LosslessStreamService] Archive search error: $e');
      return const <Song>[];
    }
  }

  static Future<List<Song>> _fetchArchiveItemLosslessTracks({
    required String identifier,
    required String fallbackAlbumTitle,
    required String fallbackArtist,
    required http.Client client,
  }) async {
    try {
      final metaUri = Uri.https('archive.org', '/metadata/$identifier');
      final resp = await client
          .get(metaUri, headers: const {'User-Agent': _archiveUserAgent})
          .timeout(const Duration(seconds: 7));
      if (resp.statusCode != 200) return const <Song>[];

      final data = jsonDecode(utf8.decode(resp.bodyBytes));
      if (data is! Map) return const <Song>[];
      final files = data['files'];
      if (files is! List || files.isEmpty) return const <Song>[];

      final metaMap = data['metadata'] is Map ? data['metadata'] as Map : const {};
      final itemCreator = metaMap['creator'] is List
          ? (metaMap['creator'] as List).firstOrNull?.toString().trim()
          : metaMap['creator']?.toString().trim();
      final defaultArtist = (itemCreator != null && itemCreator.isNotEmpty)
          ? itemCreator
          : (fallbackArtist.isNotEmpty ? fallbackArtist : 'Archive Lossless');

      // Find best real raster cover file in item:
      // 1) Explicit cover / folder / front / itemimage
      // 2) Any non-thumbnail raster image (.jpg/.jpeg/.png/.webp)
      // 3) Archive's __ia_thumb.jpg if listed in files
      // 4) Fast iTunes album artwork fallback when Archive item has no raster cover
      String preferredCover = '';
      String secondaryCover = '';
      String iaThumbCover = '';
      for (final f in files) {
        if (f is! Map) continue;
        final name = f['name']?.toString() ?? '';
        final lower = name.toLowerCase();
        final fmt = f['format']?.toString().toLowerCase() ?? '';
        final isImage = lower.endsWith('.jpg') ||
            lower.endsWith('.jpeg') ||
            lower.endsWith('.png') ||
            lower.endsWith('.webp') ||
            fmt.contains('item image');
        if (!isImage) continue;

        final encodedPath = name.split('/').map(Uri.encodeComponent).join('/');
        final fullUrl =
            'https://archive.org/download/${Uri.encodeComponent(identifier)}/$encodedPath';
        if (lower.contains('__ia_thumb')) {
          if (iaThumbCover.isEmpty) iaThumbCover = fullUrl;
          continue;
        }
        if (lower.contains('_thumb')) continue;

        if (fmt.contains('item image') ||
            lower.contains('cover') ||
            lower.contains('folder') ||
            lower.contains('front') ||
            lower.contains('itemimage') ||
            lower.contains('album')) {
          preferredCover = fullUrl;
          break;
        }
        if (secondaryCover.isEmpty) {
          secondaryCover = fullUrl;
        }
      }

      String coverUrl = preferredCover.isNotEmpty
          ? preferredCover
          : (secondaryCover.isNotEmpty ? secondaryCover : iaThumbCover);
      if (coverUrl.isEmpty) {
        coverUrl = await _lookupItunesArtworkFallback(
          defaultArtist,
          fallbackAlbumTitle,
          client,
        );
      }

      final songs = <Song>[];
      for (final f in files) {
        if (f is! Map) continue;
        final name = f['name']?.toString().trim() ?? '';
        if (name.isEmpty) continue;
        final lowerName = name.toLowerCase();
        final format = f['format']?.toString().toLowerCase() ?? '';

        final is24BitFlac = format.contains('24bit flac') ||
            (lowerName.endsWith('.flac') && lowerName.contains('24bit'));
        final isFlac = is24BitFlac || lowerName.endsWith('.flac') || format == 'flac';
        final isAlac = format.contains('apple lossless') || lowerName.endsWith('.alac');

        if (!isFlac && !isAlac) continue;

        final rawTrackTitle = f['title']?.toString().trim() ?? '';
        String cleanTrackTitle = rawTrackTitle;
        if (cleanTrackTitle.isEmpty) {
          final base = name.split('/').last;
          final dot = base.lastIndexOf('.');
          cleanTrackTitle = (dot > 0 ? base.substring(0, dot) : base)
              .replaceAll(RegExp(r'^\d+[\s._\-]+'), '')
              .replaceAll('_', ' ')
              .trim();
        }
        if (cleanTrackTitle.isEmpty) cleanTrackTitle = fallbackAlbumTitle;

        final trackArtist = (f['creator']?.toString().trim().isNotEmpty == true)
            ? f['creator'].toString().trim()
            : defaultArtist;

        final dur = _parseDuration(f['length']);
        final encodedPath = name.split('/').map(Uri.encodeComponent).join('/');
        final streamUrl =
            'https://archive.org/download/${Uri.encodeComponent(identifier)}/$encodedPath';

        songs.add(
          Song(
            id: 'ia_${identifier}_${name.hashCode.abs()}',
            title: cleanTrackTitle,
            artist: trackArtist,
            duration: dur,
            artworkUrl: coverUrl,
            streamUrl: streamUrl,
            source: is24BitFlac
                ? 'lossless_flac_24'
                : (isAlac ? 'lossless_alac' : 'lossless_flac'),
          ),
        );
        if (songs.length >= 6) break;
      }
      return songs;
    } catch (_) {
      return const <Song>[];
    }
  }

  // =========================================================================
  // OPENSUBSONIC / NAVIDROME SELF-HOSTED LOSSLESS (FLAC / ALAC) CONNECTOR
  // =========================================================================

  static String _normalizeServerBaseUrl(String rawUrl) {
    var trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return '';
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'https://$trimmed';
    }
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (trimmed.endsWith('/rest')) {
      trimmed = trimmed.substring(0, trimmed.length - 5);
    }
    return trimmed;
  }

  static Map<String, String> _buildSubsonicAuthParams({
    required String username,
    required String password,
    String? fixedSalt,
  }) {
    final rng = math.Random.secure();
    final salt = fixedSalt ??
        List<int>.generate(10, (_) => rng.nextInt(16))
            .map((n) => n.toRadixString(16))
            .join();
    final token = md5.convert(utf8.encode('$password$salt')).toString();
    return <String, String>{
      'u': username.trim(),
      't': token,
      's': salt,
      'v': '1.16.1',
      'c': 'Sine',
      'f': 'json',
    };
  }

  /// Verifies connectivity & authentication with an OpenSubsonic / Navidrome server.
  static Future<({bool ok, String message})> pingSubsonicServer({
    required String baseUrl,
    required String username,
    required String password,
    http.Client? client,
  }) async {
    final normBase = _normalizeServerBaseUrl(baseUrl);
    if (normBase.isEmpty || username.trim().isEmpty) {
      return (ok: false, message: 'Enter server URL and username');
    }
    final httpClient = client ?? HttpClientPool.client;
    try {
      final baseUri = Uri.parse('$normBase/rest/ping.view');
      final uri = baseUri.replace(
        queryParameters: _buildSubsonicAuthParams(
          username: username,
          password: password,
        ),
      );
      final resp = await httpClient.get(uri).timeout(const Duration(seconds: 7));
      if (resp.statusCode != 200) {
        return (ok: false, message: 'Server returned HTTP ${resp.statusCode}');
      }
      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      final sub = decoded is Map ? decoded['subsonic-response'] : null;
      if (sub is Map && sub['status'] == 'ok') {
        final serverType = sub['type']?.toString() ?? 'OpenSubsonic';
        final ver = sub['serverVersion']?.toString() ?? sub['version']?.toString() ?? '';
        return (
          ok: true,
          message: ver.isNotEmpty ? 'Connected to $serverType ($ver)' : 'Connected to $serverType',
        );
      }
      final dynamic errObj = sub is Map ? sub['error'] : null;
      final errMsg = (errObj is Map ? errObj['message'] : null)?.toString();
      return (ok: false, message: errMsg ?? 'Authentication failed');
    } catch (e) {
      return (ok: false, message: 'Connection failed: $e');
    }
  }

  /// Searches an OpenSubsonic / Navidrome server and returns raw bit-perfect FLAC/ALAC stream URLs.
  static Future<List<Song>> searchSubsonicLossless(
    String query, {
    required String baseUrl,
    required String username,
    required String password,
    int limit = 25,
    http.Client? client,
  }) async {
    final normBase = _normalizeServerBaseUrl(baseUrl);
    if (normBase.isEmpty || username.trim().isEmpty) return const <Song>[];

    final httpClient = client ?? HttpClientPool.client;
    try {
      final auth = _buildSubsonicAuthParams(username: username, password: password);
      final searchUri = Uri.parse('$normBase/rest/search3.view').replace(
        queryParameters: <String, String>{
          ...auth,
          'query': query.trim(),
          'songCount': limit.clamp(1, 50).toString(),
          'albumCount': '0',
          'artistCount': '0',
        },
      );
      final resp = await httpClient.get(searchUri).timeout(const Duration(seconds: 7));
      if (resp.statusCode != 200) return const <Song>[];

      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      final sub = decoded is Map ? decoded['subsonic-response'] : null;
      if (sub is! Map || sub['status'] != 'ok') return const <Song>[];
      final sr3 = sub['searchResult3'];
      final rawSongs = sr3 is Map ? sr3['song'] : null;
      if (rawSongs is! List || rawSongs.isEmpty) return const <Song>[];

      final parsed = <({Song song, int rank})>[];
      for (final item in rawSongs) {
        if (item is! Map) continue;
        final id = item['id']?.toString().trim() ?? '';
        if (id.isEmpty) continue;

        final title = item['title']?.toString().trim() ?? 'Untitled';
        final artist = item['artist']?.toString().trim() ?? 'Unknown Artist';
        final durSecs = (item['duration'] as num?)?.toInt() ?? 0;
        final suffix = item['suffix']?.toString().toLowerCase().trim() ?? '';
        final contentType = item['contentType']?.toString().toLowerCase().trim() ?? '';
        final bitDepth = (item['bitDepth'] as num?)?.toInt() ?? 0;
        final coverArtId = item['coverArt']?.toString().trim() ?? '';

        String source = 'subsonic_stream';
        int rank = 3;
        if (suffix == 'flac' || contentType.contains('flac')) {
          source = bitDepth >= 24 ? 'lossless_flac_24' : 'subsonic_flac';
          rank = 0;
        } else if (suffix == 'alac' || contentType.contains('alac')) {
          source = 'subsonic_alac';
          rank = 0;
        } else if (suffix == 'wav' || suffix == 'aiff' || suffix == 'aif') {
          source = 'subsonic_wav';
          rank = 1;
        } else if (suffix == 'm4a' && bitDepth >= 16) {
          source = 'subsonic_alac';
          rank = 1;
        }

        final streamAuth = _buildSubsonicAuthParams(username: username, password: password);
        final streamUri = Uri.parse('$normBase/rest/stream.view').replace(
          queryParameters: <String, String>{
            ...streamAuth,
            'id': id,
            'format': 'raw',
            'maxBitRate': '0',
          },
        );

        String artworkUrl = '';
        if (coverArtId.isNotEmpty) {
          final coverUri = Uri.parse('$normBase/rest/getCoverArt.view').replace(
            queryParameters: <String, String>{
              ...streamAuth,
              'id': coverArtId,
              'size': '600',
            },
          );
          artworkUrl = coverUri.toString();
        }

        parsed.add((
          song: Song(
            id: 'sub_$id',
            title: title,
            artist: artist,
            duration: Duration(seconds: durSecs.clamp(0, 86400)),
            artworkUrl: artworkUrl,
            streamUrl: streamUri.toString(),
            source: source,
          ),
          rank: rank,
        ));
      }

      parsed.sort((a, b) => a.rank.compareTo(b.rank));
      return parsed.map((e) => e.song).toList();
    } catch (e) {
      debugPrint('[LosslessStreamService] Subsonic search error: $e');
      return const <Song>[];
    }
  }
}
