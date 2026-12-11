import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../models/song.dart';
import '../providers/player_provider.dart';
import '../services/lyrics_service.dart';
import '../theme/ember_theme.dart';
import 'lyric_story_card.dart';

class SynchronizedLyricsView extends StatefulWidget {
  /// Optional explicit song (e.g. when opened from LyricsSheet / Audile detector).
  /// When null, tracks PlayerProvider.currentSong automatically.
  final Song? song;

  const SynchronizedLyricsView({super.key, this.song});

  @override
  State<SynchronizedLyricsView> createState() => _SynchronizedLyricsViewState();
}

class _SynchronizedLyricsViewState extends State<SynchronizedLyricsView> {
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _lineKeys = {};
  int _lastIndex = -1;
  bool _userScrolling = false;
  Timer? _userScrollTimer;

  bool _karaokeMode = true;
  bool _showTranslation = false;
  bool _showRomanization = false;
  bool _isTranslating = false;
  bool _isRomanizing = false;
  int _enhanceGeneration = 0;

  String? _currentSongId;
  List<LyricLine>? _enhancedLines;
  LyricsResult? _standaloneLyrics;
  bool _isLoadingStandalone = false;
  int _standaloneGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final player = context.read<PlayerProvider>();
      final explicit = widget.song;
      if (explicit != null && explicit.id != player.currentSong?.id) {
        _loadStandaloneLyrics(explicit);
      } else if (player.currentSong != null && player.lyrics.syncedLyrics.isEmpty && !player.isLoadingLyrics) {
        player.loadLyricsForCurrentSong();
      }
    });
  }

  @override
  void didUpdateWidget(covariant SynchronizedLyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.song?.id != widget.song?.id && widget.song != null) {
      final player = context.read<PlayerProvider>();
      if (widget.song!.id != player.currentSong?.id) {
        _loadStandaloneLyrics(widget.song!);
      }
    }
  }

  Future<void> _loadStandaloneLyrics(Song target) async {
    final gen = ++_standaloneGeneration;
    if (LyricsService.isTempoModified(target.title, target.artist)) {
      if (mounted) {
        setState(() {
          _standaloneLyrics = LyricsResult.empty;
          _isLoadingStandalone = false;
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _standaloneLyrics = null;
        _isLoadingStandalone = true;
      });
    }
    try {
      final res = await LyricsService.fetchLyrics(
        target.title,
        target.artist,
        trackDuration: target.duration,
      );
      if (mounted && gen == _standaloneGeneration && (widget.song?.id == target.id)) {
        setState(() {
          _standaloneLyrics = res;
          _isLoadingStandalone = false;
        });
      }
    } catch (_) {
      if (mounted && gen == _standaloneGeneration) {
        setState(() {
          _standaloneLyrics = LyricsResult.empty;
          _isLoadingStandalone = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _userScrollTimer?.cancel();
    _scrollController.dispose();
    _lineKeys.clear();
    super.dispose();
  }

  double? _resolveViewportCenterOffset(BuildContext keyContext) {
    final ro = keyContext.findRenderObject();
    if (ro == null || !ro.attached) return null;
    final viewport = RenderAbstractViewport.maybeOf(ro);
    if (viewport == null) return null;
    final revealed = viewport.getOffsetToReveal(ro, 0.5);
    if (!revealed.offset.isFinite) return null;
    return revealed.offset.clamp(0.0, _scrollController.position.maxScrollExtent);
  }

  void _scrollToIndex(int index, int totalLines, {bool refineOffscreen = true}) {
    if (!_scrollController.hasClients ||
        !_scrollController.position.hasContentDimensions ||
        _userScrolling ||
        index < 0 ||
        index >= totalLines) {
      return;
    }

    final lineKey = _lineKeys[index];
    final keyContext = lineKey?.currentContext;
    if (keyContext != null) {
      final exactOffset = _resolveViewportCenterOffset(keyContext);
      if (exactOffset != null) {
        _scrollController.animateTo(
          exactOffset,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
        );
        return;
      }
    }

    final maxScroll = _scrollController.position.maxScrollExtent;
    final ratio = totalLines > 1 ? (index / (totalLines - 1)) : 0.0;
    final clamped = (ratio * maxScroll).clamp(0.0, maxScroll);

    _scrollController
        .animateTo(
          clamped,
          duration: const Duration(milliseconds: 360),
          curve: Curves.easeOutCubic,
        )
        .then((_) {
          if (!mounted || _userScrolling || !refineOffscreen) return;
          final settledCtx = _lineKeys[index]?.currentContext;
          if (settledCtx != null) {
            final exact = _resolveViewportCenterOffset(settledCtx);
            if (exact != null && (exact - _scrollController.offset).abs() > 16.0) {
              _scrollController.animateTo(
                exact,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
              );
            }
          }
        });
  }

  List<LyricLine> _mergeEnhancements(
    List<LyricLine> base,
    List<LyricLine> incoming, {
    required bool copyTranslation,
    required bool copyRomanization,
  }) {
    if (base.length != incoming.length) return incoming;
    return List<LyricLine>.generate(base.length, (i) {
      final b = base[i];
      final inc = incoming[i];
      return LyricLine(
        timestamp: b.timestamp,
        text: b.text,
        words: b.words,
        translation: copyTranslation ? inc.translation : b.translation,
        romanization: copyRomanization ? inc.romanization : b.romanization,
      );
    });
  }

  Future<void> _handleToggleTranslation(List<LyricLine> sourceLines) async {
    setState(() => _showTranslation = !_showTranslation);
    if (_showTranslation && (_enhancedLines == null || !_enhancedLines!.any((l) => l.translation != null))) {
      final targetSongId = _currentSongId;
      final gen = ++_enhanceGeneration;
      setState(() => _isTranslating = true);
      try {
        final target = _enhancedLines ?? sourceLines;
        final translated = await LyricsService.translateLyrics(target);
        if (mounted && _currentSongId == targetSongId) {
          setState(() {
            final latest = _enhancedLines ?? sourceLines;
            _enhancedLines = _mergeEnhancements(
              latest,
              translated,
              copyTranslation: true,
              copyRomanization: false,
            );
            if (gen == _enhanceGeneration || _isTranslating) {
              _isTranslating = false;
            }
          });
        }
      } catch (_) {
        if (mounted && _currentSongId == targetSongId) {
          setState(() => _isTranslating = false);
        }
      }
    }
  }

  Future<void> _handleToggleRomanization(List<LyricLine> sourceLines) async {
    setState(() => _showRomanization = !_showRomanization);
    if (_showRomanization && (_enhancedLines == null || !_enhancedLines!.any((l) => l.romanization != null))) {
      final targetSongId = _currentSongId;
      final gen = ++_enhanceGeneration;
      setState(() => _isRomanizing = true);
      try {
        final target = _enhancedLines ?? sourceLines;
        final romanized = await LyricsService.romanizeLyrics(target);
        if (mounted && _currentSongId == targetSongId) {
          setState(() {
            final latest = _enhancedLines ?? sourceLines;
            _enhancedLines = _mergeEnhancements(
              latest,
              romanized,
              copyTranslation: false,
              copyRomanization: true,
            );
            if (gen == _enhanceGeneration || _isRomanizing) {
              _isRomanizing = false;
            }
          });
        }
      } catch (_) {
        if (mounted && _currentSongId == targetSongId) {
          setState(() => _isRomanizing = false);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();
    final playerCur = context.select<PlayerProvider, Song?>((p) => p.currentSong);
    final isUsingPlayerCurrent = widget.song == null || widget.song?.id == playerCur?.id;
    final cur = isUsingPlayerCurrent ? playerCur : widget.song;
    final accent = Theme.of(context).colorScheme.primary;
    final accentHi = Color.lerp(accent, Colors.white, 0.28) ?? accent;
    final isOled = EmberTheme.isOled(context);
    context.select<PlayerProvider, (bool, int, int)>(
      (p) => (p.isLoadingLyrics, p.lyrics.syncedLyrics.length, p.lyrics.plainLyrics.length),
    );

    if (cur != null && cur.id != _currentSongId) {
      _currentSongId = cur.id;
      _lineKeys.clear();
      _lastIndex = -1;
      _userScrolling = false;
      _userScrollTimer?.cancel();
      _enhancedLines = null;
      _isTranslating = false;
      _isRomanizing = false;
      _enhanceGeneration++;
    }

    if (cur == null) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FaIcon(FontAwesomeIcons.music, size: 32, color: EmberColors.textMuted),
            SizedBox(height: 12),
            Text('No song playing', style: TextStyle(color: EmberColors.textMuted)),
          ],
        ),
      );
    }

    if (LyricsService.isTempoModified(cur.title, cur.artist)) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: EmberColors.elevatedSurface(isOled).withValues(alpha: 0.7),
                  shape: BoxShape.circle,
                ),
                child: const FaIcon(FontAwesomeIcons.gaugeHigh, size: 32, color: EmberColors.textMuted),
              ),
              const SizedBox(height: 16),
              const Text(
                'Lyrics Unavailable for Modified-Tempo Audio',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: EmberColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Synchronized lyrics are disabled on slowed, reverb, or sped-up tracks to prevent audio timing mismatch.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: EmberColors.textMuted,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final isLoadingCurrentLyrics = isUsingPlayerCurrent ? player.isLoadingLyrics : _isLoadingStandalone;
    if (isLoadingCurrentLyrics) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: accent,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Finding lyrics for ${cur.title}...',
              style: const TextStyle(color: EmberColors.textSecondary, fontSize: 13),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      );
    }

    final standalone = _standaloneLyrics;
    final rawSynced = isUsingPlayerCurrent
        ? player.syncedLyrics
        : (standalone?.syncedLyrics ?? const <LyricLine>[]);
    final hasSynced = rawSynced.isNotEmpty;
    final plain = isUsingPlayerCurrent
        ? player.plainLyrics
        : (standalone?.plainLyrics ?? '');
    final synced = _enhancedLines ?? rawSynced;

    if (hasSynced && synced.isNotEmpty) {
      return ValueListenableBuilder<int>(
        valueListenable: player.activeLyricIndexNotifier,
        builder: (context, playerActiveIdx, _) {
          final activeIdx = isUsingPlayerCurrent ? playerActiveIdx : -1;
          if (isUsingPlayerCurrent && activeIdx != _lastIndex && activeIdx >= 0) {
            _lastIndex = activeIdx;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                _scrollToIndex(activeIdx, synced.length);
              }
            });
          }

          return LayoutBuilder(
            builder: (context, constraints) {
              final topPadding = (constraints.maxHeight * 0.42).clamp(40.0, 360.0);
              final bottomPadding = (constraints.maxHeight * 0.65).clamp(120.0, 750.0);

              return Stack(
                alignment: Alignment.topCenter,
                children: [
                  NotificationListener<ScrollNotification>(
                    onNotification: (notif) {
                      if (notif.depth != 0) return false;
                      if ((notif is ScrollStartNotification && notif.dragDetails != null) ||
                          (notif is UserScrollNotification && notif.direction != ScrollDirection.idle)) {
                        _userScrolling = true;
                        _userScrollTimer?.cancel();
                      } else if (notif is ScrollEndNotification) {
                        _userScrollTimer?.cancel();
                        _userScrollTimer = Timer(const Duration(seconds: 3), () {
                          if (mounted) _userScrolling = false;
                        });
                      }
                      return false;
                    },
                    child: ListView.builder(
                      controller: _scrollController,
                      padding: EdgeInsets.only(
                        left: 20,
                        right: 20,
                        top: topPadding,
                        bottom: bottomPadding,
                      ),
                      itemCount: synced.length,
                      itemBuilder: (context, index) {
                        final line = synced[index];
                        final isActive = index == activeIdx;

                        if (line.text.trim().isEmpty) {
                          return const SizedBox(height: 16);
                        }

                        return Center(
                          child: GestureDetector(
                            onTap: isUsingPlayerCurrent
                                ? () {
                                    _userScrollTimer?.cancel();
                                    _userScrolling = false;
                                    _lastIndex = index;
                                    player.seek(line.timestamp);
                                    _scrollToIndex(index, synced.length);
                                  }
                                : null,
                            onLongPress: () {
                              HapticFeedback.heavyImpact();
                              LyricStoryCardSheet.show(
                                context,
                                cur,
                                [line],
                                allLyrics: synced,
                              );
                            },
                            child: RepaintBoundary(
                              child: AnimatedContainer(
                                key: _lineKeys.putIfAbsent(index, () => GlobalKey()),
                                duration: const Duration(milliseconds: 250),
                                margin: const EdgeInsets.symmetric(vertical: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                decoration: BoxDecoration(
                                  color: isActive
                                      ? accent.withValues(alpha: 0.16)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(14),
                                  border: isActive
                                      ? Border.all(color: accent.withValues(alpha: 0.40), width: 1.2)
                                      : null,
                                ),
                                child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // Romanization badge
                                  if (_showRomanization && line.romanization != null && line.romanization!.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 4),
                                      child: Text(
                                        line.romanization!,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: isActive
                                              ? accent.withValues(alpha: 0.85)
                                              : EmberColors.textMuted.withValues(alpha: 0.6),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                          letterSpacing: 0.4,
                                        ),
                                      ),
                                    ),

                                  // Main lyric line (karaoke word sweep or standard text)
                                  if (_karaokeMode && line.isWordSynced && isActive)
                                    _KaraokeLineWidget(
                                      line: line,
                                      positionNotifier: player.positionNotifier,
                                    )
                                  else
                                    Text(
                                      line.text,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: isActive
                                            ? accentHi
                                            : EmberColors.textPrimary.withValues(alpha: 0.4),
                                        fontSize: isActive ? 18 : 15,
                                        fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                                        height: 1.5,
                                        letterSpacing: isActive ? 0.3 : 0.0,
                                      ),
                                    ),

                                  // Translation subtitle
                                  if (_showTranslation && line.translation != null && line.translation!.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        line.translation!,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: isActive
                                              ? EmberColors.textSecondary
                                              : EmberColors.textMuted.withValues(alpha: 0.5),
                                          fontSize: 13,
                                          fontStyle: FontStyle.italic,
                                          height: 1.35,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                      },
                    ),
                  ),

                  // Floating Lyric Enhancement Pill Toolbar (Horizontally constrained & scrollable to prevent overflow)
                  Positioned(
                    top: 8,
                    left: 10,
                    right: 10,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: EmberColors.cardSurface(isOled).withValues(alpha: 0.90),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: EmberColors.outlineVariant.withValues(alpha: 0.7)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _LyricsPill(
                                icon: Icons.mic_external_on_rounded,
                                label: 'Karaoke',
                                isActive: _karaokeMode,
                                onTap: () => setState(() => _karaokeMode = !_karaokeMode),
                              ),
                              const SizedBox(width: 4),
                              _LyricsPill(
                                icon: Icons.translate_rounded,
                                label: _isTranslating ? '...' : 'Translate',
                                isActive: _showTranslation,
                                onTap: () => _handleToggleTranslation(rawSynced),
                              ),
                              const SizedBox(width: 4),
                              _LyricsPill(
                                icon: Icons.spellcheck_rounded,
                                label: _isRomanizing ? '...' : 'Romaji',
                                isActive: _showRomanization,
                                onTap: () => _handleToggleRomanization(rawSynced),
                              ),
                              const SizedBox(width: 4),
                              _LyricsPill(
                                icon: Icons.style_rounded,
                                label: 'Story Card',
                                isActive: false,
                                onTap: () {
                                  final activeLine = activeIdx >= 0 && activeIdx < synced.length ? synced[activeIdx] : (synced.isNotEmpty ? synced.first : null);
                                  if (activeLine != null) {
                                    HapticFeedback.mediumImpact();
                                    LyricStoryCardSheet.show(
                                      context,
                                      cur,
                                      [activeLine],
                                      allLyrics: synced,
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      );
    }

    if (plain.trim().isNotEmpty) {
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
        child: SelectableText(
          plain,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: EmberColors.textPrimary,
            fontSize: 16,
            height: 2.0,
            letterSpacing: 0.3,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    }

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const FaIcon(FontAwesomeIcons.alignLeft, size: 36, color: EmberColors.textMuted),
          const SizedBox(height: 12),
          const Text(
            'Instrumental / No lyrics available',
            style: TextStyle(color: EmberColors.textMuted, fontSize: 14),
          ),
          const SizedBox(height: 16),
          TextButton.icon(
            onPressed: () => isUsingPlayerCurrent
                ? player.retryFetchLyrics()
                : _loadStandaloneLyrics(cur),
            icon: FaIcon(FontAwesomeIcons.arrowsRotate, size: 14, color: accent),
            label: Text('Search Again', style: TextStyle(color: accent)),
          ),
        ],
      ),
    );
  }
}

class _LyricsPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _LyricsPill({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: isActive ? accent.withValues(alpha: 0.20) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isActive ? accent : Colors.transparent,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 12,
              color: isActive ? accent : EmberColors.textMuted,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: isActive ? accent : EmberColors.textMuted,
                fontSize: 10.5,
                fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KaraokeLineWidget extends StatelessWidget {
  final LyricLine line;
  final ValueListenable<Duration> positionNotifier;

  const _KaraokeLineWidget({
    required this.line,
    required this.positionNotifier,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final accentHi = Color.lerp(accent, Colors.white, 0.28) ?? accent;
    final activeStyle = TextStyle(
      color: accentHi,
      fontSize: 18,
      fontWeight: FontWeight.w700,
      height: 1.5,
      letterSpacing: 0.3,
    );
    const inactiveStyle = TextStyle(
      color: Color(0x66FFFFFF),
      fontSize: 18,
      fontWeight: FontWeight.w700,
      height: 1.5,
      letterSpacing: 0.3,
    );

    // Single line-level ValueListenableBuilder instead of 10-15 per-word listeners!
    return RepaintBoundary(
      child: ValueListenableBuilder<Duration>(
        valueListenable: positionNotifier,
        builder: (context, currentPos, _) {
          final curMs = currentPos.inMilliseconds;
          return Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: line.words.map((word) {
              final startMs = word.timestamp.inMilliseconds;
              final durMs = word.duration.inMilliseconds;
              final leadMs = (durMs * 0.10).round();
              final effectiveStart = startMs - leadMs;
              final totalSpan = (durMs * 1.5).round();

              double progress = 0.0;
              if (curMs >= effectiveStart + totalSpan) {
                progress = 1.0;
              } else if (curMs > effectiveStart && totalSpan > 0) {
                progress = ((curMs - effectiveStart) / totalSpan).clamp(0.0, 1.0);
              }

              if (progress <= 0.0) {
                return Text(word.text, style: inactiveStyle);
              }
              if (progress >= 1.0) {
                return Text(word.text, style: activeStyle);
              }

              return ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (bounds) {
                  return LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    stops: [
                      progress,
                      (progress + 0.08).clamp(0.0, 1.0),
                    ],
                    colors: [
                      accentHi,
                      const Color(0x66FFFFFF),
                    ],
                  ).createShader(bounds);
                },
                child: Text(word.text, style: activeStyle),
              );
            }).toList(),
          );
        },
      ),
    );
  }
}
