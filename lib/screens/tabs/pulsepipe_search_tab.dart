import '../../widgets/music_detector_sheet.dart';
import '../../widgets/category_detail_sheet.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../../models/song.dart';
import '../../providers/player_provider.dart';
import '../../services/lossless_stream_service.dart';
import '../../theme/ember_theme.dart';
import '../../widgets/sine_toast.dart';
import '../../widgets/song_artwork.dart';
import '../../widgets/spectrum_bars.dart';
import '../../widgets/text_controller_builder.dart';
import '../track_options_sheet.dart';
import '../sine_qr_scanner_screen.dart';

typedef SineSearchTab = PulsePipeSearchTab;

class PulsePipeSearchTab extends StatefulWidget {
  const PulsePipeSearchTab({super.key});

  @override
  State<PulsePipeSearchTab> createState() => _PulsePipeSearchTabState();
}

class _PulsePipeSearchTabState extends State<PulsePipeSearchTab> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  List<String> _recentSearches = [];

  final List<GenreBrowseCardData> _browseCategories = const [
    GenreBrowseCardData(
      title: 'Today\'s Top Hits',
      gradient: [Color(0xFF1E293B), Color(0xFF334155)],
      icon: FontAwesomeIcons.chartLine,
      query: 'Top Hits',
    ),
    GenreBrowseCardData(
      title: 'Electric & Dance',
      gradient: [Color(0xFF172554), Color(0xFF1E40AF)],
      icon: FontAwesomeIcons.bolt,
      query: 'Dance Electronic',
    ),
    GenreBrowseCardData(
      title: 'Pop Global',
      gradient: [Color(0xFF4C1D3D), Color(0xFF702459)],
      icon: FontAwesomeIcons.compactDisc,
      query: 'Pop',
    ),
    GenreBrowseCardData(
      title: 'Hip-Hop & Rap',
      gradient: [Color(0xFF431407), Color(0xFF7C2D12)],
      icon: FontAwesomeIcons.microphoneLines,
      query: 'Hip Hop',
    ),
    GenreBrowseCardData(
      title: 'Rock & Alt',
      gradient: [Color(0xFF450A0A), Color(0xFF7F1D1D)],
      icon: FontAwesomeIcons.guitar,
      query: 'Rock',
    ),
    GenreBrowseCardData(
      title: 'Indie Vibes',
      gradient: [Color(0xFF2E1065), Color(0xFF4C1D95)],
      icon: FontAwesomeIcons.headphones,
      query: 'Indie',
    ),
    GenreBrowseCardData(
      title: 'Chill & Lo-Fi',
      gradient: [Color(0xFF113537), Color(0xFF1F5456)],
      icon: FontAwesomeIcons.mugSaucer,
      query: 'Chill Lofi',
    ),
    GenreBrowseCardData(
      title: 'Classical & Piano',
      gradient: [Color(0xFF27272A), Color(0xFF3F3F46)],
      icon: FontAwesomeIcons.recordVinyl,
      query: 'Classical',
    ),
    GenreBrowseCardData(
      title: 'Acoustic & Folk',
      gradient: [Color(0xFF3B261D), Color(0xFF5C3D2E)],
      icon: FontAwesomeIcons.featherPointed,
      query: 'Acoustic',
    ),
    GenreBrowseCardData(
      title: 'Workout & Focus',
      gradient: [Color(0xFF3F2E05), Color(0xFF71500B)],
      icon: FontAwesomeIcons.dumbbell,
      query: 'Workout',
    ),
    GenreBrowseCardData(
      title: 'Bollywood',
      gradient: [Color(0xFF4A1525), Color(0xFF7A223D)],
      icon: FontAwesomeIcons.music,
      query: 'Bollywood',
    ),
    GenreBrowseCardData(
      title: 'South Asian Studio',
      gradient: [Color(0xFF0F3524), Color(0xFF1B5E3F)],
      icon: FontAwesomeIcons.sliders,
      query: 'Pakistani Music',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
    _loadRecentSearches();
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadRecentSearches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) {
        setState(() {
          _recentSearches = prefs.getStringList('sine_recent_searches') ?? [];
        });
      }
    } catch (_) {}
  }

  Future<void> _saveRecentSearch(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return;
    _recentSearches.remove(clean);
    _recentSearches.insert(0, clean);
    if (_recentSearches.length > 8) {
      _recentSearches = _recentSearches.sublist(0, 8);
    }
    if (mounted) setState(() {});
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('sine_recent_searches', _recentSearches);
    } catch (_) {}
  }

  Future<void> _clearRecentSearches() async {
    if (mounted) setState(() => _recentSearches.clear());
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('sine_recent_searches');
    } catch (_) {}
  }

  Future<void> _removeRecentSearch(String query) async {
    if (mounted) setState(() => _recentSearches.remove(query));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('sine_recent_searches', _recentSearches);
    } catch (_) {}
  }

  Future<void> _openQrScanner() async {
    final scanned = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const SineQrScannerScreen()),
    );
    if (!mounted) return;
    if (scanned != null && scanned.trim().isNotEmpty) {
      _controller.text = scanned.trim();
      final player = context.read<PlayerProvider>();
      player.search(scanned.trim());
      _saveRecentSearch(scanned.trim());
      setState(() {});
    }
  }

  void _onCategoryTap(GenreBrowseCardData category, PlayerProvider player) {
    CategoryDetailSheet.show(context, category);
  }

  void _showDirectStreamUrlDialog(PlayerProvider player) {
    final isOled = EmberTheme.isOled(context);
    final accent = Theme.of(context).colorScheme.primary;
    final toastHost = SineToast.capture(context);
    showDialog(
      context: context,
      builder: (dCtx) => TextControllerBuilder(
        builder: (dCtx, urlController) {
          bool isLoading = false;
          return StatefulBuilder(
            builder: (dCtx, setDialogState) => AlertDialog(
              backgroundColor: EmberColors.dialogSurface(isOled),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: EmberColors.outlineVariant),
              ),
              title: const Text(
                'Play Direct Stream URL',
                style: TextStyle(color: EmberColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Paste a direct FLAC, ALAC (.m4a/.alac), WAV, radio, or YouTube URL to stream immediately.',
                    style: TextStyle(color: EmberColors.textSecondary, fontSize: 12.5, height: 1.35),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: urlController,
                    autofocus: true,
                    style: const TextStyle(color: EmberColors.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'https://example.com/master.flac',
                      hintStyle: const TextStyle(color: EmberColors.textMuted, fontSize: 12.5),
                      filled: true,
                      fillColor: EmberColors.cardSurface(isOled),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dCtx).pop(),
                  child: const Text('Cancel', style: TextStyle(color: EmberColors.textMuted)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: EmberColors.onAccent(accent),
                  ),
                  onPressed: isLoading
                      ? null
                      : () async {
                          final raw = urlController.text.trim();
                          if (raw.isEmpty) return;
                          setDialogState(() => isLoading = true);
                          final res = await player.importMediaUrl(raw);
                          if (dCtx.mounted) Navigator.of(dCtx).pop();
                          toastHost.show(
                            message: res ?? 'Unsupported stream URL',
                            isError: res == null,
                          );
                        },
                  child: Text(isLoading ? 'Loading...' : 'Stream'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }



  @override
  Widget build(BuildContext context) {
    final isSearching = _controller.text.trim().isNotEmpty;
    final player = context.read<PlayerProvider>();
    // Unconditional surgical selectors (always safe, never rebuild on unrelated playback ticks)
    context.select<PlayerProvider, bool>((p) => p.isSearching);
    final isLoadingMoreSearch = context.select<PlayerProvider, bool>((p) => p.isLoadingMoreSearch);
    final hasMoreSearch = context.select<PlayerProvider, bool>((p) => p.hasMoreSearchResults);
    context.select<PlayerProvider, List<Song>>((p) => p.searchResults);
    context.select<PlayerProvider, String?>((p) => p.currentSong?.id);
    context.select<PlayerProvider, bool>((p) => p.isPlaying);
    final isOled = context.select<PlayerProvider, bool>((p) => p.isOledBlack);
    final searchEngine = context.select<PlayerProvider, String>((p) => p.searchEngine);
    final hasSubsonic = context.select<PlayerProvider, bool>((p) => p.hasSubsonicServer);
    final isLosslessMode = searchEngine == 'Lossless';
    final liveRadioStations = context.select<PlayerProvider, List<Song>>((p) => p.liveFlacRadioStreams);

    return Scaffold(
      backgroundColor: isOled ? EmberColors.pitchBlack : EmberColors.obsidianBase,
      body: SafeArea(
        bottom: false,
        child: NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (isSearching &&
                notification.depth == 0 &&
                notification.metrics.axis == Axis.vertical &&
                notification is ScrollUpdateNotification &&
                notification.metrics.maxScrollExtent > 0 &&
                notification.metrics.extentAfter < 500) {
              player.loadMoreSearchResults();
            }
            return false;
          },
          child: CustomScrollView(
          key: const PageStorageKey<String>('sine_search_scroll'),
          cacheExtent: 800,
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            // 1. Header Title "Search"
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Search',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: EmberColors.textPrimary,
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.8,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: FaIcon(FontAwesomeIcons.microphoneLines, color: EmberColors.primaryBlue, size: 18),
                      tooltip: 'Identify Song',
                      onPressed: () => MusicDetectorSheet.show(context),
                    ),
                    IconButton(
                      icon: const FaIcon(FontAwesomeIcons.link, color: EmberColors.textSecondary, size: 16),
                      tooltip: 'Play Direct FLAC / ALAC / Stream URL',
                      onPressed: () => _showDirectStreamUrlDialog(player),
                    ),
                    IconButton(
                      icon: const FaIcon(FontAwesomeIcons.camera, color: EmberColors.textPrimary, size: 18),
                      tooltip: 'Scan QR Code',
                      onPressed: _openQrScanner,
                    ),
                  ],
                ),
              ),
            ),

            // 2. Persistent Search Input Box
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: EmberColors.cardSurface(EmberTheme.isOled(context)),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _focusNode.hasFocus
                          ? Theme.of(context).colorScheme.primary
                          : EmberColors.glassBorder.withValues(alpha: 0.3),
                      width: 1.2,
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      const FaIcon(
                        FontAwesomeIcons.magnifyingGlass,
                        size: 16,
                        color: EmberColors.textSecondary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          focusNode: _focusNode,
                          style: const TextStyle(
                            color: EmberColors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                          decoration: InputDecoration(
                            hintText: isLosslessMode
                                ? 'Search FLAC / ALAC tracks or paste stream URL...'
                                : 'Search songs, artists, albums...',
                            hintStyle: const TextStyle(
                              color: EmberColors.textMuted,
                              fontSize: 14,
                              fontWeight: FontWeight.w400,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                          onChanged: (text) {
                            player.search(text);
                            setState(() {});
                          },
                          onSubmitted: (text) {
                            if (text.trim().isNotEmpty) {
                              _saveRecentSearch(text);
                            }
                          },
                        ),
                      ),
                      if (_controller.text.isNotEmpty)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            _controller.clear();
                            player.search('');
                            setState(() {});
                          },
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: FaIcon(
                              FontAwesomeIcons.xmark,
                              size: 16,
                              color: EmberColors.textMuted,
                            ),
                          ),
                        )
                      else
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _openQrScanner,
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: FaIcon(
                              FontAwesomeIcons.camera,
                              size: 15,
                              color: EmberColors.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),

            // 2B. Source Selector Pills (All Music vs Lossless FLAC/ALAC + Direct URL)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: [
                      _SearchSourceChip(
                        label: 'All Music',
                        selected: !isLosslessMode,
                        onTap: () => player.setSearchEngine('YouTube'),
                      ),
                      const SizedBox(width: 8),
                      _SearchSourceChip(
                        label: hasSubsonic ? 'Lossless (FLAC • Server)' : 'Lossless (FLAC / ALAC)',
                        icon: FontAwesomeIcons.waveSquare,
                        selected: isLosslessMode,
                        onTap: () => player.setSearchEngine('Lossless'),
                      ),
                      const SizedBox(width: 8),
                      _SearchSourceChip(
                        label: 'Stream URL',
                        icon: FontAwesomeIcons.link,
                        selected: false,
                        onTap: () => _showDirectStreamUrlDialog(player),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // 3. Search Results or Browse Categories
            if (isSearching) ...[
              if (player.isSearching && player.searchResults.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(EmberColors.electricBlue),
                      strokeWidth: 2.5,
                    ),
                  ),
                )
              else if (player.searchResults.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FaIcon(FontAwesomeIcons.compactDisc, size: 48, color: EmberColors.textMuted),
                        const SizedBox(height: 16),
                        const Text(
                          'Couldn\'t find that song',
                          style: TextStyle(
                            color: EmberColors.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Try searching for a different title, artist, or paste a YouTube link.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: EmberColors.textMuted.withValues(alpha: 0.8),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                Builder(
                  builder: (context) {
                    final searchResultsSnapshot = List<Song>.from(player.searchResults);
                    final topSong = searchResultsSnapshot.isNotEmpty ? searchResultsSnapshot.first : null;
                    final otherSongs = searchResultsSnapshot.length > 1 ? searchResultsSnapshot.sublist(1) : <Song>[];

                    return SliverMainAxisGroup(
                      slivers: [
                        if (topSong != null) ...[
                          const SliverPadding(
                            padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
                            sliver: SliverToBoxAdapter(
                              child: Text(
                                'Top result',
                                style: TextStyle(
                                  color: EmberColors.textPrimary,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          SliverToBoxAdapter(
                            child: _SpotifyTopResultCard(
                              song: topSong,
                              isCurrent: player.currentSong?.id == topSong.id,
                              isPlaying: player.currentSong?.id == topSong.id && player.isPlaying,
                              onTap: () {
                                final q = _controller.text.trim();
                                if (q.isNotEmpty) _saveRecentSearch(q);
                                player.playCategoryTracks(
                                  searchResultsSnapshot,
                                  startIndex: 0,
                                  targetSong: topSong,
                                  playingFrom: q.isNotEmpty ? 'Search: "$q"' : 'Top Result',
                                );
                              },
                              onOptions: () => TrackOptionsSheet.show(context, topSong),
                            ),
                          ),
                        ],
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          sliver: SliverToBoxAdapter(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Songs',
                                  style: TextStyle(
                                    color: EmberColors.textPrimary,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  '${searchResultsSnapshot.length}${hasMoreSearch ? "+" : ""} tracks',
                                  style: const TextStyle(
                                    color: EmberColors.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        SliverPadding(
                          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 160),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                if (index >= otherSongs.length) {
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 18),
                                    child: Center(
                                      child: SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                          color: EmberColors.electricBlue,
                                        ),
                                      ),
                                    ),
                                  );
                                }
                                final song = otherSongs[index];
                                final isCurrent = player.currentSong?.id == song.id;

                                return _SearchResultRow(
                                  song: song,
                                  isCurrent: isCurrent,
                                  isPlaying: isCurrent && player.isPlaying,
                                  onTap: () {
                                    final q = _controller.text.trim();
                                    if (q.isNotEmpty) _saveRecentSearch(q);
                                    player.playCategoryTracks(
                                      searchResultsSnapshot,
                                      startIndex: index + 1,
                                      targetSong: song,
                                      playingFrom: q.isNotEmpty ? 'Search: "$q"' : 'Search Results',
                                    );
                                  },
                                  onOptions: () => TrackOptionsSheet.show(context, song),
                                );
                              },
                              childCount: otherSongs.length + (isLoadingMoreSearch ? 1 : 0),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ] else ...[
              // Idle Browse Mode: Recent Searches (if any) + "Browse all"
              if (_recentSearches.isNotEmpty) ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Recent searches',
                          style: TextStyle(
                            color: EmberColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        TextButton(
                          onPressed: _clearRecentSearches,
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            'Clear all',
                            style: TextStyle(color: EmberColors.textMuted, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _recentSearches.map((query) {
                        return Material(
                          color: EmberColors.surfaceContainerLow,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: BorderSide(color: EmberColors.outlineVariant.withValues(alpha: 0.5)),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () {
                              _controller.text = query;
                              player.search(query);
                              _saveRecentSearch(query);
                            },
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(12, 3, 6, 3),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.history_rounded, size: 14, color: EmberColors.textMuted),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      query,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: EmberColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w500),
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => _removeRecentSearch(query),
                                    child: const Padding(
                                      padding: EdgeInsets.all(6),
                                      child: Icon(Icons.close_rounded, size: 14, color: EmberColors.textMuted),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
              if (isLosslessMode) ...[
                const SliverPadding(
                  padding: EdgeInsets.fromLTRB(16, 10, 16, 6),
                  sliver: SliverToBoxAdapter(
                    child: Text(
                      'Lossless FLAC Radio (16-bit & 24-bit)',
                      style: TextStyle(
                        color: EmberColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final station = liveRadioStations[index];
                      final isCurrent = player.currentSong?.id == station.id;
                      return _SearchResultRow(
                        song: station,
                        isCurrent: isCurrent,
                        isPlaying: isCurrent && player.isPlaying,
                        onTap: () => player.playCategoryTracks(
                          liveRadioStations,
                          startIndex: index,
                          targetSong: station,
                          playingFrom: 'Lossless FLAC Radio',
                        ),
                        onOptions: () => TrackOptionsSheet.show(context, station),
                      );
                    },
                    childCount: liveRadioStations.length,
                  ),
                ),
              ],
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 12),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    'Browse all',
                    style: TextStyle(
                      color: EmberColors.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.paddingOf(context).bottom + 160),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.7,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final cat = _browseCategories[index];
                      return RepaintBoundary(
                        key: ValueKey(cat.title),
                        child: _GenreCard(
                          category: cat,
                          onTap: () => _onCategoryTap(cat, player),
                        ),
                      );
                    },
                    childCount: _browseCategories.length,
                    addAutomaticKeepAlives: true,
                    addRepaintBoundaries: true,
                  ),
                ),
              ),
            ],
          ],
        ),
        ),
      ),
    );
  }
}

class GenreBrowseCardData {
  final String title;
  final List<Color> gradient;
  final FaIconData icon;
  final String query;

  const GenreBrowseCardData({
    required this.title,
    required this.gradient,
    required this.icon,
    required this.query,
  });
}

class _GenreCard extends StatelessWidget {
  final GenreBrowseCardData category;
  final VoidCallback onTap;

  const _GenreCard({
    required this.category,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: category.gradient,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          padding: const EdgeInsets.all(12),
          child: Stack(
            children: [
              Text(
                category.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.3,
                ),
              ),
              Positioned(
                bottom: 2,
                right: 2,
                child: Transform.rotate(
                  angle: 0.35,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.22),
                      shape: BoxShape.circle,
                    ),
                    child: FaIcon(
                      category.icon,
                      size: 24,
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchResultRow extends StatelessWidget {
  final Song song;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onOptions;

  const _SearchResultRow({
    required this.song,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
    required this.onOptions,
  });

  @override
  Widget build(BuildContext context) {
    final spec = LosslessStreamService.describeSongCodec(song);
    return InkWell(
      onTap: onTap,
      splashColor: EmberColors.electricBlue.withValues(alpha: 0.15),
      highlightColor: EmberColors.charcoalCard,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            // Artwork
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Stack(
                children: [
                  SongArtwork(
                    artworkUrl: song.artworkUrl,
                    width: 48,
                    height: 48,
                    memCacheWidth: 150,
                    memCacheHeight: 150,
                    fallback: Container(
                      width: 48,
                      height: 48,
                      color: EmberColors.charcoalCard,
                      child: const Center(
                        child: FaIcon(FontAwesomeIcons.music, size: 18, color: EmberColors.textMuted),
                      ),
                    ),
                  ),
                  if (isCurrent)
                    Container(
                      width: 48,
                      height: 48,
                      color: Colors.black.withValues(alpha: 0.5),
                      child: Center(
                        child: FaIcon(
                          isPlaying ? FontAwesomeIcons.volumeHigh : FontAwesomeIcons.play,
                          size: 16,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 14),

            // Title & Artist
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isCurrent
                          ? Theme.of(context).colorScheme.primary
                          : EmberColors.textPrimary,
                      fontSize: 14.5,
                      fontWeight: isCurrent ? FontWeight.bold : FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      if (spec.isLossless) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Text(
                            spec.codec,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(
                          song.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: EmberColors.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Options Button
            IconButton(
              icon: const FaIcon(FontAwesomeIcons.ellipsisVertical, size: 15, color: EmberColors.textMuted),
              onPressed: onOptions,
            ),
          ],
        ),
      ),
    );
  }
}

class _SpotifyTopResultCard extends StatelessWidget {
  final Song song;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onOptions;

  const _SpotifyTopResultCard({
    required this.song,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
    required this.onOptions,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final isOled = EmberTheme.isOled(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: EmberColors.cardSurface(isOled),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isCurrent
              ? accent.withValues(alpha: 0.5)
              : EmberColors.outlineVariant.withValues(alpha: 0.5),
          width: isCurrent ? 1.5 : 1.0,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SongArtwork(
                      artworkUrl: song.artworkUrl,
                      width: 76,
                      height: 76,
                      memCacheWidth: 200,
                      memCacheHeight: 200,
                      borderRadius: 12,
                      fallback: Container(
                        width: 76,
                        height: 76,
                        color: EmberColors.surfaceContainerHigh,
                        child: Icon(Icons.music_note_rounded, color: accent),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: FaIcon(FontAwesomeIcons.ellipsisVertical, size: 16, color: EmberColors.textMuted),
                      onPressed: onOptions,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: EmberColors.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: EmberColors.elevatedSurface(EmberTheme.isOled(context)),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'Song',
                        style: TextStyle(
                          color: EmberColors.textPrimary,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        song.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: EmberColors.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (isCurrent && isPlaying)
                      const SpectrumBars(isPlaying: true, height: 18)
                    else
                      Builder(
                        builder: (context) {
                          final accent = Theme.of(context).colorScheme.primary;
                          return Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: accent,
                              boxShadow: [
                                BoxShadow(
                                  color: accent.withValues(alpha: 0.4),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Center(
                              child: Icon(
                                Icons.play_arrow_rounded,
                                color: EmberColors.onAccent(accent),
                                size: 28,
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchSourceChip extends StatelessWidget {
  final String label;
  final FaIconData? icon;
  final bool selected;
  final VoidCallback onTap;

  const _SearchSourceChip({
    required this.label,
    this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final isOled = EmberTheme.isOled(context);
    final fg = selected ? EmberColors.onAccent(accent) : EmberColors.textSecondary;
    return Material(
      color: selected ? accent : EmberColors.cardSurface(isOled),
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? accent : EmberColors.outlineVariant.withValues(alpha: 0.7),
          width: 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                FaIcon(icon!, size: 11, color: fg),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
