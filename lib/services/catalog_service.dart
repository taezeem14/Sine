import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../models/song.dart';
import 'http_client_pool.dart';
import 'lossless_stream_service.dart';
import 'youtube_importer_service.dart';

class MusicCategory {
  final String key;
  final FaIconData icon;
  final String title;
  final String subtitle;
  final String searchQuery;

  const MusicCategory({
    required this.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.searchQuery,
  });
}

class CatalogService {
  static const List<MusicCategory> categories = [
    MusicCategory(
      key: 'trending',
      icon: FontAwesomeIcons.bolt,
      title: "Today's Top Hits",
      subtitle: 'Charting singles, updated daily',
      searchQuery: 'billboard hot 100 trending english songs official audio',
    ),
    MusicCategory(
      key: 'top_hits',
      icon: FontAwesomeIcons.headphones,
      title: 'Popular Hits',
      subtitle: 'Most played singles worldwide',
      searchQuery: 'billboard hot pop hits english songs official audio',
    ),
    MusicCategory(
      key: 'pop',
      icon: FontAwesomeIcons.compactDisc,
      title: 'Pop Anthems',
      subtitle: 'Contemporary pop & crossover hits',
      searchQuery: 'pop certified trending english songs official audio',
    ),
    MusicCategory(
      key: 'hiphop',
      icon: FontAwesomeIcons.microphoneLines,
      title: 'Hip-Hop & Rap',
      subtitle: 'Rap, melodic trap & lyricism',
      searchQuery: 'hip hop rap trending english singles official audio',
    ),
    MusicCategory(
      key: 'lofi',
      icon: FontAwesomeIcons.headphones,
      title: 'Lo-Fi Chill',
      subtitle: 'Late-night beats & instrumentals',
      searchQuery: 'lofi loft chill beats instrumental track',
    ),
    MusicCategory(
      key: 'electronic',
      icon: FontAwesomeIcons.bolt,
      title: 'Electronic & Dance',
      subtitle: 'Club, house & synth productions',
      searchQuery: 'dance electronic hits official audio single',
    ),
    MusicCategory(
      key: 'rock',
      icon: FontAwesomeIcons.guitar,
      title: 'Rock & Alternative',
      subtitle: 'Guitar rock, alt & indie',
      searchQuery: 'rock alternative hits official audio',
    ),
    MusicCategory(
      key: 'acoustic',
      icon: FontAwesomeIcons.music,
      title: 'Acoustic & Calm',
      subtitle: 'Unplugged sessions & acoustic songwriting',
      searchQuery: 'acoustic indie folk english song official audio',
    ),
    MusicCategory(
      key: 'lossless',
      icon: FontAwesomeIcons.waveSquare,
      title: 'Lossless FLAC',
      subtitle: '16-bit & 24-bit FLAC streams & audiophile radio',
      searchQuery: 'jazz acoustic classical piano',
    ),
  ];

  /// Verified official English YouTube Music editorial & US chart playlists (finite curated sources)
  /// used before search fallback so Home & category pills surface genuine real charting tracks.
  static const Map<String, List<String>> _categoryChartBrowseIds = {
    'trending': [
      'RDCLAK5uy_kmPRjHDECIcuVwnKsx2Ng7fyNgFKWNJFs', // YouTube Music: The Hit List
      'RDCLAK5uy_lBNUteBRencHzKelu5iDHwLF6mYqjL-JU', // Pop Certified
    ],
    'top_hits': [
      'RDCLAK5uy_lBNUteBRencHzKelu5iDHwLF6mYqjL-JU', // Pop Certified
      'PL4fGSI1pDJn69On1f-8NAvX_CYlx7QyZc', // Top 100 Music Videos United States
    ],
    'pop': [
      'RDCLAK5uy_lBNUteBRencHzKelu5iDHwLF6mYqjL-JU', // Pop Certified
      'PL4fGSI1pDJn77aK7sAW2AT0oOzo5inWY8', // Top 50 Pop United States
    ],
    'hiphop': [
      'PL4fGSI1pDJn4fmCoF1vKHLtivI0f9yHiF', // Top 50 Hip Hop United States
      'RDCLAK5uy_kw2wIlEv9llILhO0qoMTLsBBhmjzuibAc', // Hip Hop Hits
    ],
    'electronic': [
      'PL4fGSI1pDJn4rBU0RHnR6-b1_uE20CzRH', // Top 50 Dance & Electronic United States
    ],
    'rock': [
      'PL4fGSI1pDJn5LOptOQixqnzXNGjNXAgYY', // Top 50 Rock United States
    ],
    'lofi': [
      'RDCLAK5uy_kb7EBi6y3GrtJri4_ZH56Ms786DFEimbM', // Lofi Loft
      'RDCLAK5uy_nZJzoZEBYRptA2XXskbxGTvKkevapT_F4', // Lofi Flow State
    ],
  };

  static const int _maxCategoryCache = 30;
  static final Map<String, YouTubePageResult> _categoryPageCache = {};

  @visibleForTesting
  static void clearCacheForTest() => _categoryPageCache.clear();

  static final Map<String, String> _genreSearchTerms = {
    'electric & dance': 'dance electronic hits official audio single',
    'today\'s top hits': 'billboard hot 100 trending english songs official audio',
    'pop global': 'pop certified trending english songs official audio',
    'hip-hop & rap': 'hip hop rap trending english singles official audio',
    'rock & alt': 'rock classics alternative songs official audio',
    'indie vibes': 'indie rock alternative english song official audio',
    'chill & lo-fi': 'lofi loft chill beats instrumental track',
    'workout & hype': 'workout gym hype english song official audio',
    'classical & piano': 'classical piano solo piece',
    'acoustic & folk': 'acoustic guitar folk english song official audio',
  };

  /// Normalizes pill labels or slugs ('All', 'Top Hits', 'Hip-Hop', 'Lo-Fi', etc.) to canonical category keys.
  static String normalizeCategoryKey(String raw) {
    final cleaned = raw.toLowerCase().trim().replaceAll('-', '').replaceAll(' ', '_');
    switch (cleaned) {
      case 'all':
      case 'trending':
        return 'trending';
      case 'top_hits':
      case 'tophits':
        return 'top_hits';
      case 'pop':
        return 'pop';
      case 'hiphop':
      case 'hip_hop':
        return 'hiphop';
      case 'electronic':
      case 'edm':
        return 'electronic';
      case 'lofi':
      case 'lo_fi':
        return 'lofi';
      case 'rock':
        return 'rock';
      case 'acoustic':
        return 'acoustic';
      case 'lossless':
      case 'lossless_flac':
      case 'flac':
      case 'alac':
        return 'lossless';
      default:
        return raw.toLowerCase().trim();
    }
  }

  static MusicCategory getCategoryMeta(String rawKey) {
    final norm = normalizeCategoryKey(rawKey);
    return categories.firstWhere(
      (c) => c.key == norm,
      orElse: () => categories.first,
    );
  }

  static void _cacheCategoryPage(String key, YouTubePageResult page) {
    if (!_categoryPageCache.containsKey(key) && _categoryPageCache.length >= _maxCategoryCache) {
      _categoryPageCache.remove(_categoryPageCache.keys.first);
    }
    _categoryPageCache[key] = page;
  }

  static List<Song>? getCachedCategory(String key) {
    final norm = normalizeCategoryKey(key);
    return _categoryPageCache[norm]?.songs ?? _categoryPageCache[key]?.songs;
  }

  static YouTubePageResult? getCachedCategoryPage(String key) {
    final norm = normalizeCategoryKey(key);
    return _categoryPageCache[norm] ?? _categoryPageCache[key];
  }

  @visibleForTesting
  static bool isValidMusicTrack(Song song) {
    final secs = song.duration.inSeconds;
    // Allow single tracks from 25s up to 600s (10 minutes); reject 1-hour compilations & jukeboxes.
    if (secs > 0 && (secs < 25 || secs > 600)) {
      return false;
    }
    if (YouTubeImporterService.isCompilationOrCountdownTitle(song.title)) {
      return false;
    }
    final lowerTitle = song.title.toLowerCase();
    const spamTerms = [
      'in-video playlist',
      'full album',
      'full playlist',
      'nonstop mix',
      'non-stop',
      'greatest hits',
      'compilation',
      'top 10',
      'top 20',
      'top 30',
      'top 40',
      'top 50',
      'top 100',
      'playlist',
      'mixtape',
      'breaking news',
      'live news',
    ];
    for (final term in spamTerms) {
      if (lowerTitle.contains(term)) return false;
    }
    return true;
  }

  static final RegExp _nonLatinScriptRegex = RegExp(
    r'[\u0400-\u04FF\u0590-\u05FF\u0600-\u06FF\u0900-\u0DFF\u0E00-\u0E7F\u1100-\u11FF\u3040-\u30FF\u3130-\u318F\u4E00-\u9FFF\uAC00-\uD7AF]',
  );

  static final RegExp _nonEnglishDiacriticsRegex = RegExp(r'[ñÑ¿¡ãÃõÕáÁíÍóÓúÚ]');

  static final RegExp _nonEnglishRegionalRegex = RegExp(
    r'\b(?:la\s+noche|por\s+mujeres|marlboro\s+rojo|bby\s+wow|por\s+ti|para\s+ti|'
    r'te\s+amo|mi\s+amor|corazon|mujeres|perfecta|contigo|siempre|bailando|perreo|'
    r'reggaeton|corrido|corridos|cumbia|bachata|salsa|en\s+vivo|una\s+noche|sin\s+ti|'
    r'solo\s+tu|fuerza\s+regida|anuel\s+aa|peso\s+pluma|natanael\s+cano|karol\s+g|'
    r'rauw\s+alejandro|myke\s+towers|dany\s+ome|grupo\s+frontera|el\s+alfa|neton\s+vega|hades66|'
    r'dil|pyaar|pyar|ishq|mohabbat|zindagi|tere|mere|tera|mera|tumhe|sanam|yaar|kabhi|mujhe|'
    r'aashiqui|bewafa|guzarish|alfaaz|dilruba|dilnasheen|khuda|rabba|sajna|mahi|dholna|'
    r'jatt|yaari|gabru|pardesi|duniya|shukriya|bollywood|kalyani|arijit\s+singh|alka\s+yagnik|'
    r'udit\s+narayan|shreya\s+ghoshal|kumar\s+sanu|rito\s+riba|satinder\s+sartaaj|'
    r'hamza\s+malik|zain\s+zohaib|punjabi|hindi|urdu|bhojpuri|haryanvi|tamil|telugu|'
    r'malayalam|kannada|marathi|gujarati|bengali|coke\s+studio|'
    r'k-pop|kpop|j-pop|jpop|anime\s+ost|opening\s+theme|ending\s+theme|korean\s+ver|japanese\s+ver)\b',
    caseSensitive: false,
  );

  /// Strict filter for the Home front page & trending categories:
  /// enforces real trending English original tracks with zero remixes, zero AI songs,
  /// and zero non-English / regional / compilation spam.
  @visibleForTesting
  static bool isRealEnglishTrendingTrack(Song song) {
    if (!isValidMusicTrack(song)) return false;

    final title = song.title.trim();
    final artist = song.artist.trim();
    final combined = '$title $artist';

    if (_nonLatinScriptRegex.hasMatch(combined)) return false;
    if (_nonEnglishDiacriticsRegex.hasMatch(combined)) return false;
    if (_nonEnglishRegionalRegex.hasMatch(combined)) return false;
    if (YouTubeImporterService.isRemixOrAiTitleOrArtist(title, artist)) {
      return false;
    }

    return true;
  }

  /// NewPipe-style paged online search supporting infinite continuation tokens.
  static Future<YouTubePageResult> searchOnlinePaged(
    String query, {
    String? continuationToken,
    Set<String>? seenIds,
    bool filterCompilations = false,
    bool englishRealOnly = false,
  }) async {
    final cleanQ = query.trim();
    if (cleanQ.isEmpty && (continuationToken == null || continuationToken.isEmpty)) {
      return const YouTubePageResult(songs: []);
    }

    final seen = seenIds ?? <String>{};
    final collected = <Song>[];
    String? nextToken = continuationToken;

    // Fetch page (and if compilation/real-English filtering pruned heavily, pull up to 3 pages).
    final applyFilter = filterCompilations || englishRealOnly;
    final maxAttempts = applyFilter ? 3 : 1;
    for (int attempt = 0; attempt < maxAttempts; attempt++) {
      if (attempt > 0 && (nextToken == null || nextToken.isEmpty)) break;

      final page = await YouTubeImporterService.searchYouTubePaged(
        cleanQ,
        continuationToken: attempt == 0 ? continuationToken : nextToken,
        seenIds: seen,
        excludeCompilations: applyFilter,
        excludeRemixesAndAi: englishRealOnly,
      );

      nextToken = page.continuationToken;
      if (page.songs.isEmpty) break;

      if (englishRealOnly) {
        collected.addAll(page.songs.where(isRealEnglishTrendingTrack));
      } else if (filterCompilations) {
        collected.addAll(page.songs.where(isValidMusicTrack));
      } else {
        collected.addAll(page.songs);
      }

      if (collected.length >= 16) break;
    }

    return YouTubePageResult(
      songs: collected,
      continuationToken: nextToken,
    );
  }

  /// Search online catalog via YouTube NewPipe extractor
  static Future<List<Song>> searchOnline(String query, {int limit = 50}) async {
    final cleanQ = query.trim();
    if (cleanQ.isEmpty) return [];

    try {
      final page = await YouTubeImporterService.searchYouTubePaged(
        cleanQ,
        maxItems: limit,
        excludeCompilations: true,
      );
      final filtered = page.songs.where(isValidMusicTrack).toList();
      return filtered.take(limit).toList();
    } catch (e) {
      debugPrint('[CatalogService] Search error: $e');
    }

    return [];
  }

  /// NewPipe-style infinite category fetcher:
  /// Page 1 returns a rich initial list + `continuationToken`; subsequent pages use `continuationToken`
  /// to stream unlimited tracks as the user scrolls!
  static Future<YouTubePageResult> fetchCategoryPage(
    String categoryKeyOrTitle, {
    String? customQuery,
    String? continuationToken,
    Set<String>? seenIds,
    bool forceRefresh = false,
  }) async {
    final normKey = normalizeCategoryKey(categoryKeyOrTitle);
    final isInitialPage = continuationToken == null || continuationToken.isEmpty;

    if (normKey == 'lossless') {
      if (!isInitialPage) {
        return const YouTubePageResult(songs: <Song>[], continuationToken: null);
      }
      if (!forceRefresh && _categoryPageCache.containsKey('lossless')) {
        final cached = _categoryPageCache['lossless']!;
        if (cached.songs.isNotEmpty) return cached;
      }
      final liveRadio = await LosslessStreamService.fetchCuratedFlacRadioStreams(
        forceRefresh: forceRefresh,
      );
      final archiveTracks = await LosslessStreamService.searchArchiveLossless(
        customQuery?.trim().isNotEmpty == true ? customQuery!.trim() : 'jazz acoustic classical',
        maxItems: 5,
        maxTracks: 18,
      );
      final combined = <Song>[
        ...liveRadio,
        ...archiveTracks.where((s) => !YouTubeImporterService.isCompilationOrCountdownTitle(s.title)),
      ];
      final res = YouTubePageResult(songs: combined, continuationToken: null);
      _cacheCategoryPage('lossless', res);
      return res;
    }

    if (isInitialPage && !forceRefresh && _categoryPageCache.containsKey(normKey)) {
      final cached = _categoryPageCache[normKey]!;
      if (cached.songs.isNotEmpty) {
        if (seenIds != null) {
          for (final s in cached.songs) {
            seenIds.add(s.id.replaceFirst('yt_', ''));
          }
        }
        return cached;
      }
    }

    final lowerTitle = categoryKeyOrTitle.toLowerCase().trim();
    String effectiveQuery;
    if (_genreSearchTerms.containsKey(lowerTitle)) {
      effectiveQuery = _genreSearchTerms[lowerTitle]!;
    } else if (categories.any((c) => c.key == normKey)) {
      effectiveQuery = categories.firstWhere((c) => c.key == normKey).searchQuery;
    } else if (customQuery != null && customQuery.trim().isNotEmpty) {
      effectiveQuery = '${customQuery.trim()} song official audio';
    } else {
      effectiveQuery = '${categoryKeyOrTitle.trim()} song official audio';
    }

    final seen = seenIds ?? <String>{};
    final chartPlaylists = _categoryChartBrowseIds[normKey];

    // Tier 1: Genuine YouTube Music English editorial / US Chart playlists (`WEB_REMIX` + `gl: US`),
    // supporting seamless multi-chart and search continuation without regional/remix/AI spam.
    if (chartPlaylists != null && chartPlaylists.isNotEmpty) {
      final isChartToken = continuationToken != null && continuationToken.startsWith('__chart__');
      if (isInitialPage || isChartToken) {
        int chartIdx = 0;
        String? innerToken;
        if (isChartToken) {
          final rest = continuationToken.substring('__chart__'.length);
          final sep = rest.indexOf('|');
          if (sep > 0) {
            chartIdx = int.tryParse(rest.substring(0, sep)) ?? 0;
            final rawTok = rest.substring(sep + 1);
            innerToken = rawTok.isEmpty ? null : rawTok;
          }
        }

        final collected = <Song>[];
        String? nextContinuation;

        for (int idx = chartIdx; idx < chartPlaylists.length; idx++) {
          final page = await YouTubeImporterService.fetchMusicPlaylistPage(
            chartPlaylists[idx],
            continuationToken: idx == chartIdx ? innerToken : null,
            seenIds: seen,
            excludeCompilations: true,
            excludeRemixesAndAi: true,
          );
          if (page != null && page.songs.isNotEmpty) {
            collected.addAll(page.songs.where(isRealEnglishTrendingTrack));
            if (page.continuationToken != null && page.continuationToken!.isNotEmpty) {
              nextContinuation = '__chart__$idx|${page.continuationToken}';
              if (collected.length >= 16) break;
            } else if (idx + 1 < chartPlaylists.length) {
              nextContinuation = '__chart__${idx + 1}|';
              if (collected.length >= 16) break;
            }
          }
          innerToken = null;
        }

        if (collected.isNotEmpty) {
          final result = YouTubePageResult(
            songs: collected,
            continuationToken: nextContinuation ?? '__search__',
          );
          if (isInitialPage) {
            _cacheCategoryPage(normKey, result);
          }
          return result;
        }
      }
    }

    final searchToken = (continuationToken == '__search__' ||
            (continuationToken != null && continuationToken.startsWith('__chart__')))
        ? null
        : continuationToken;

    // Tier 2 / Mock-test / Overflow Continuation: Strict US/English real-track paged search
    final ytPage = await searchOnlinePaged(
      effectiveQuery,
      continuationToken: searchToken,
      seenIds: seen,
      filterCompilations: true,
      englishRealOnly: true,
    );

    if (ytPage.songs.isNotEmpty) {
      if (isInitialPage) {
        _cacheCategoryPage(normKey, ytPage);
      }
      return ytPage;
    }

    // Tier 3 Fallback on initial page if YouTube browse/search was blocked: iTunes Music API (US store)
    if (isInitialPage) {
      try {
        final uri = Uri.parse(
          'https://itunes.apple.com/search?term=${Uri.encodeComponent(effectiveQuery)}&country=us&media=music&entity=song&limit=60',
        );
        final resp = await HttpClientPool.client.get(uri).timeout(const Duration(seconds: 6));
        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body) as Map<String, dynamic>;
          final results = data['results'] as List? ?? [];
          final songs = <Song>[];
          for (final item in results) {
            final trackName = item['trackName'] as String?;
            final artistName = item['artistName'] as String?;
            final trackId = item['trackId'];
            if (trackName == null || trackName.isEmpty || artistName == null || artistName.isEmpty) {
              continue;
            }
            final rawArtwork = item['artworkUrl100'] as String? ?? '';
            final hdArtwork = rawArtwork.replaceAll('100x100bb', '600x600bb');
            final durationMs = item['trackTimeMillis'] as int? ?? 0;
            final cand = Song(
              id: 'itunes_${trackId ?? songs.length}',
              title: trackName,
              artist: artistName,
              duration: Duration(milliseconds: durationMs),
              artworkUrl: hdArtwork,
              streamUrl: '',
              source: 'itunes',
            );
            if (isRealEnglishTrendingTrack(cand)) {
              songs.add(cand);
            }
          }
          if (songs.isNotEmpty) {
            final fallbackPage = YouTubePageResult(songs: songs);
            _cacheCategoryPage(normKey, fallbackPage);
            return fallbackPage;
          }
        }
      } catch (e) {
        debugPrint('[CatalogService] iTunes fallback error: $e');
      }
    }

    return _categoryPageCache[normKey] ?? const YouTubePageResult(songs: []);
  }

  /// Curated Genre Provider (backward compatible, backed by NewPipe paged engine)
  static Future<List<Song>> fetchCuratedGenre(
    String categoryTitle,
    String query, {
    bool forceRefresh = false,
  }) async {
    final page = await fetchCategoryPage(
      categoryTitle,
      customQuery: query,
      forceRefresh: forceRefresh,
    );
    return page.songs;
  }

  /// Fetch songs for a curated category via YouTube
  static Future<List<Song>> fetchCategory(String categoryKey, {bool forceRefresh = false}) async {
    final page = await fetchCategoryPage(categoryKey, forceRefresh: forceRefresh);
    return page.songs;
  }

  /// Fetch trending tracks
  static Future<List<Song>> fetchTrending({bool forceRefresh = false}) async {
    final page = await fetchCategoryPage('trending', forceRefresh: forceRefresh);
    return page.songs;
  }

  /// Backward-compatible aliases for player provider
  static Future<List<Song>> fetchTrendingTracks({bool forceRefresh = false}) =>
      fetchTrending(forceRefresh: forceRefresh);

  static Future<List<Song>> fetchCategoryTracks(String categoryKey, {bool forceRefresh = false}) =>
      fetchCategory(categoryKey, forceRefresh: forceRefresh);

  static Future<List<Song>> fetchRecommendations(Song song, {int limit = 12}) async {
    final cleanTitle = song.title.replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), '').trim();
    final effectiveTitle = cleanTitle.isNotEmpty ? cleanTitle : song.title;
    final hasArtist = song.artist.isNotEmpty && song.artist != 'Unknown Artist';
    final query = hasArtist ? '$effectiveTitle ${song.artist} songs'.trim() : '$effectiveTitle songs'.trim();
    return searchOnline(query, limit: limit);
  }

  static List<Song> getAllTracks() {
    return _categoryPageCache.values.expand((p) => p.songs).toList();
  }
}
