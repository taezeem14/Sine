import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../models/song.dart';
import '../providers/player_provider.dart';
import '../theme/ember_theme.dart';
import '../services/cover_color_service.dart';
import '../services/lossless_stream_service.dart';
import '../widgets/ambient_glow.dart';
import '../widgets/song_artwork.dart';
import '../widgets/vinyl_disc.dart';
import '../widgets/synchronized_lyrics_view.dart';
import '../widgets/sine_qr_code_sheet.dart';
import '../widgets/sine_toast.dart';
import '../widgets/fluid_mesh_gradient.dart';
import 'car_mode_screen.dart';
import 'equalizer_screen.dart';
import 'playback_speed_sheet.dart';
import 'track_options_sheet.dart';
import 'queue_discovery_screen.dart';

class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> with SingleTickerProviderStateMixin {
  bool _showLyrics = false;
  CoverPalette? _coverPalette;
  String? _lastPaletteKey;

  // Interactive swipe-down-to-minimize gesture state (zero setState during 120 FPS drag!)
  final ValueNotifier<double> _dismissDragY = ValueNotifier<double>(0.0);
  late final AnimationController _snapBackController;
  double _snapBackStart = 0.0;

  @override
  void initState() {
    super.initState();
    CoverColorService.instance.paletteRevision.addListener(_onPaletteRevision);
    _snapBackController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    )..addListener(() {
        final t = Curves.easeOutCubic.transform(_snapBackController.value);
        _dismissDragY.value = _snapBackStart * (1.0 - t);
      });
  }

  @override
  void dispose() {
    CoverColorService.instance.paletteRevision.removeListener(_onPaletteRevision);
    _snapBackController.dispose();
    _dismissDragY.dispose();
    super.dispose();
  }

  void _handleDismissDragUpdate(DragUpdateDetails details) {
    if (_snapBackController.isAnimating) _snapBackController.stop();
    final next = (_dismissDragY.value + details.delta.dy).clamp(0.0, 420.0);
    _dismissDragY.value = next;
  }

  void _handleDismissDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0.0;
    final current = _dismissDragY.value;
    if (current > 110.0 || velocity > 480.0) {
      HapticFeedback.lightImpact();
      Navigator.of(context).pop();
      return;
    }
    if (current > 0.0) {
      _snapBackStart = current;
      _snapBackController.forward(from: 0.0);
    }
  }

  void _handleDismissDragCancel() {
    if (_dismissDragY.value > 0.0) {
      _snapBackStart = _dismissDragY.value;
      _snapBackController.forward(from: 0.0);
    }
  }

  void _onPaletteRevision() {
    if (!mounted) return;
    final song = context.read<PlayerProvider>().currentSong;
    if (song == null) return;
    final latest = CoverColorService.instance.getPaletteSync(song);
    if (latest != _coverPalette) {
      setState(() {
        _coverPalette = latest;
      });
    }
  }

  void _updatePalette(Song song) {
    final key = '${song.id}_${song.artworkUrl}';
    if (_lastPaletteKey == key && _coverPalette != null) return;
    _lastPaletteKey = key;
    _coverPalette = CoverColorService.instance.getPaletteSync(song);
    if (!_coverPalette!.isExtracted && song.artworkUrl.trim().isNotEmpty) {
      CoverColorService.instance.getPalette(song).then((palette) {
        if (mounted && _lastPaletteKey == key && palette != _coverPalette) {
          setState(() {
            _coverPalette = palette;
          });
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final song = context.select<PlayerProvider, Song?>((p) => p.currentSong);

    if (song != null) {
      _updatePalette(song);
    }
    final palette = _coverPalette ?? CoverColorService.instance.getPaletteSync(song);

    final isOled = EmberTheme.isOled(context);
    final accent = Theme.of(context).colorScheme.primary;
    final scaffoldBg = isOled ? EmberColors.pitchBlack : EmberColors.obsidianBase;

    if (song == null) {
      return Scaffold(
        backgroundColor: scaffoldBg,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          leading: IconButton(
            icon: const FaIcon(FontAwesomeIcons.chevronDown, size: 20, color: EmberColors.textPrimary),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const FaIcon(FontAwesomeIcons.music, size: 48, color: EmberColors.textMuted),
              const SizedBox(height: 6),
              const Text('No song playing', style: TextStyle(color: EmberColors.textPrimary, fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text('Playback has been stopped', style: TextStyle(color: EmberColors.textMuted, fontSize: 13)),
              const SizedBox(height: 20),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: EmberColors.onAccent(accent),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Back to Home', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      );
    }

    final playingFrom = context.select<PlayerProvider, String>((p) => p.playingFrom);
    final isolationMode = context.select<PlayerProvider, IsolationMode>((p) => p.isolationMode);
    final stemBadge = context.select<PlayerProvider, String?>((p) => p.stemStatusBadgeText);
    final isStemLoading = context.select<PlayerProvider, bool>((p) => p.isLoadingStem);
    final isPlaying = context.select<PlayerProvider, bool>((p) => p.isPlaying);
    final activeStreamUrl = context.select<PlayerProvider, String?>((p) => p.activeStreamUrl);
    final codecSpec = LosslessStreamService.describeSongCodec(
      song,
      activeStreamUrl: activeStreamUrl,
    );

    return ValueListenableBuilder<double>(
      valueListenable: _dismissDragY,
      builder: (context, dragY, child) {
        final cornerRadius = (dragY / 6.0).clamp(0.0, 26.0);
        return Transform.translate(
          offset: Offset(0, dragY),
          child: ClipRRect(
            borderRadius: BorderRadius.vertical(top: Radius.circular(cornerRadius)),
            child: child,
          ),
        );
      },
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        // Interactive swipe-down-to-minimize when in cover view (lyrics scrolls vertically when active)
        onVerticalDragUpdate: _showLyrics ? null : _handleDismissDragUpdate,
        onVerticalDragEnd: _showLyrics ? null : _handleDismissDragEnd,
        onVerticalDragCancel: _showLyrics ? null : _handleDismissDragCancel,
        child: Scaffold(
          backgroundColor: scaffoldBg,
          body: FluidMeshGradientBackground(
            song: song,
            palette: palette,
            isPlaying: isPlaying,
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final content = Column(
                    children: [
                        // 1. Top Navigation Bar (also acts as a dedicated swipe-down handle even in lyrics mode)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onVerticalDragUpdate: _handleDismissDragUpdate,
                          onVerticalDragEnd: _handleDismissDragEnd,
                          onVerticalDragCancel: _handleDismissDragCancel,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                IconButton(
                                  icon: FaIcon(FontAwesomeIcons.chevronDown, size: 18, color: EmberColors.textPrimary),
                                  tooltip: 'Collapse',
                                  onPressed: () => Navigator.of(context).pop(),
                                ),
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'PLAYING FROM',
                                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                              color: EmberColors.textMuted,
                                              letterSpacing: 1.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        playingFrom.toUpperCase(),
                                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                              color: EmberColors.primaryBlue,
                                              fontWeight: FontWeight.bold,
                                            ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                // Car / Driving Mode Quick Toggle (Feature 8)
                                IconButton(
                                  icon: const FaIcon(FontAwesomeIcons.car, size: 17, color: EmberColors.textSecondary),
                                  tooltip: 'Driving Mode',
                                  onPressed: () => CarModeScreen.show(context),
                                ),
                                // Quick Sine QR Code Share
                                IconButton(
                                  icon: FaIcon(FontAwesomeIcons.qrcode, size: 18, color: EmberColors.textSecondary),
                                  tooltip: 'Show Sine QR Code',
                                  onPressed: () => SineQrCodeSheet.show(context, song),
                                ),
                                // Three Dots Menu -> Opens Track Options Bottom Sheet
                                IconButton(
                                  icon: FaIcon(FontAwesomeIcons.ellipsis, size: 18, color: EmberColors.textSecondary),
                                  tooltip: 'More Options',
                                  onPressed: () => TrackOptionsSheet.show(context, song),
                                ),
                              ],
                            ),
                          ),
                        ),

                      // 2. Active Studio Stem Status Banner
                      if (isolationMode != IsolationMode.none)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: EmberColors.primaryBlue.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: EmberColors.primaryBlue.withValues(alpha: 0.4),
                                      width: 1,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (isStemLoading) ...[
                                        SizedBox(
                                          width: 10,
                                          height: 10,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 1.5,
                                            color: EmberColors.primaryBlue,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                      ] else ...[
                                        Icon(
                                          isolationMode == IsolationMode.instrumentsOnly
                                              ? Icons.music_note_rounded
                                              : Icons.mic_rounded,
                                          size: 13,
                                          color: EmberColors.primaryBlue,
                                        ),
                                        const SizedBox(width: 5),
                                      ],
                                      Flexible(
                                        child: Text(
                                          stemBadge ??
                                              (isolationMode == IsolationMode.instrumentsOnly
                                                  ? 'Instrumental'
                                                  : 'Vocals Only'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: EmberColors.primaryBlue,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () => context.read<PlayerProvider>().revertToOriginalTrack(),
                                        child: const Padding(
                                          padding: EdgeInsets.all(4),
                                          child: Icon(
                                            Icons.close_rounded,
                                            size: 15,
                                            color: EmberColors.textMuted,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                      // 3. Center Viewport: Smooth cross-fade between Album Art / Vinyl and Synchronized Lyrics
                      // Keeps AmbientGlow & VinylDisc alive so toggling lyrics never cold-restarts animation controllers.
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              IgnorePointer(
                                ignoring: _showLyrics,
                                child: AnimatedOpacity(
                                  opacity: _showLyrics ? 0.0 : 1.0,
                                  duration: const Duration(milliseconds: 240),
                                  curve: Curves.easeOutCubic,
                                  child: Center(
                                    child: GestureDetector(
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        setState(() => _showLyrics = true);
                                      },
                                      onHorizontalDragEnd: (details) {
                                        final v = details.primaryVelocity ?? 0;
                                        if (v < -260) {
                                          HapticFeedback.lightImpact();
                                          context.read<PlayerProvider>().skipNext();
                                        } else if (v > 260) {
                                          HapticFeedback.lightImpact();
                                          context.read<PlayerProvider>().skipPrevious();
                                        }
                                      },
                                      child: AmbientGlow(
                                        isPlaying: isPlaying && !_showLyrics,
                                        glowColor: palette.dominant,
                                        secondaryGlowColor: palette.secondary,
                                        child: FittedBox(
                                          fit: BoxFit.contain,
                                          child: AnimatedScale(
                                            scale: isPlaying ? 1.0 : 0.94,
                                            duration: const Duration(milliseconds: 300),
                                            curve: Curves.easeOutCubic,
                                            child: SizedBox(
                                              width: 320,
                                              height: 280,
                                              child: Stack(
                                                alignment: Alignment.centerLeft,
                                                children: [
                                                  // Vinyl disc peek from right
                                                  Positioned(
                                                    right: 0,
                                                    child: RepaintBoundary(
                                                      child: VinylDisc(
                                                        size: 240,
                                                        isPlaying: isPlaying && !_showLyrics,
                                                        labelColor: palette.dominant,
                                                        accentColor: palette.accent,
                                                      ),
                                                    ),
                                                  ),
                                                  // Square album cover (no Hero/FittedBox rect mismatch stutter)
                                                  ClipRRect(
                                                    borderRadius: BorderRadius.circular(24),
                                                    child: Container(
                                                      width: 260,
                                                      height: 260,
                                                      decoration: BoxDecoration(
                                                        color: EmberColors.surfaceContainerHigh,
                                                        boxShadow: [
                                                          BoxShadow(
                                                            color: Colors.black.withValues(alpha: 0.48),
                                                            blurRadius: 18,
                                                            offset: const Offset(4, 4),
                                                          ),
                                                        ],
                                                      ),
                                                      child: SongArtwork(
                                                        artworkUrl: song.artworkUrl,
                                                        width: 260,
                                                        height: 260,
                                                        memCacheWidth: 600,
                                                        fit: BoxFit.cover,
                                                        fallback: Center(
                                                          child: FaIcon(FontAwesomeIcons.music, size: 48, color: EmberColors.primaryBlue),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              IgnorePointer(
                                ignoring: !_showLyrics,
                                child: AnimatedOpacity(
                                  opacity: _showLyrics ? 1.0 : 0.0,
                                  duration: const Duration(milliseconds: 240),
                                  curve: Curves.easeOutCubic,
                                  child: _showLyrics
                                      ? Container(
                                          key: const ValueKey('lyrics_mode'),
                                          margin: const EdgeInsets.symmetric(vertical: 4),
                                          decoration: BoxDecoration(
                                            color: EmberColors.surfaceContainerLow.withValues(alpha: 0.62),
                                            borderRadius: BorderRadius.circular(24),
                                            border: Border.all(color: EmberColors.outlineVariant.withValues(alpha: 0.4)),
                                          ),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(24),
                                            child: const RepaintBoundary(
                                              child: SynchronizedLyricsView(),
                                            ),
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // 4. Title, Artist & Spotify-style Bouncy Heart (Animated Track Transition)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 280),
                                switchInCurve: Curves.easeOutCubic,
                                switchOutCurve: Curves.easeInCubic,
                                layoutBuilder: (currentChild, previousChildren) => Stack(
                                  alignment: Alignment.centerLeft,
                                  children: [
                                    ...previousChildren,
                                    if (currentChild != null) currentChild,
                                  ],
                                ),
                                transitionBuilder: (child, anim) => FadeTransition(
                                  opacity: anim,
                                  child: SlideTransition(
                                    position: Tween<Offset>(
                                      begin: const Offset(0, 0.16),
                                      end: Offset.zero,
                                    ).animate(anim),
                                    child: child,
                                  ),
                                ),
                                child: Column(
                                  key: ValueKey('np_title_${song.id}'),
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      song.title,
                                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                            color: EmberColors.textPrimary,
                                            fontWeight: FontWeight.bold,
                                            letterSpacing: -0.4,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      song.artist,
                                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                            color: EmberColors.textSecondary,
                                            fontWeight: FontWeight.w500,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      codecSpec.label.toUpperCase(),
                                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                            color: codecSpec.isLossless ? accent : EmberColors.textMuted,
                                            fontSize: 10.5,
                                            fontWeight: codecSpec.isLossless ? FontWeight.w700 : FontWeight.w600,
                                            letterSpacing: 0.9,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            _SpotifyHeartButton(song: song),
                          ],
                        ),
                      ),

                      const SizedBox(height: 8),

                      // 5. Scrubber Bar & Timecodes (Isolated 120 FPS Rebuild Boundary)
                      const _ScrubberSection(),

                      const SizedBox(height: 6),

                      // 6. Transport Controls (Shuffle, Previous, Play/Pause, Next, Repeat)
                      const _TransportControlsSection(),

                      const SizedBox(height: 12),

                      // 7. Utility Action Pills (Lyrics Toggle, EQ, Sleep, Speed, Queue)
                      _UtilityPillsRow(
                        showLyrics: _showLyrics,
                        onToggleLyrics: () => setState(() => _showLyrics = !_showLyrics),
                      ),

                      const SizedBox(height: 16),
                    ],
                  );
                  if (constraints.maxHeight < 540) {
                    return SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      child: SizedBox(height: 540.0, child: content),
                    );
                  }
                  return SizedBox(height: constraints.maxHeight, child: content);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// =========================================================================
// ISOLATED 120 FPS SCRUBBER SECTION (Eliminates whole-screen rebuild jitter)
// =========================================================================

class _ScrubberSection extends StatefulWidget {
  const _ScrubberSection();

  @override
  State<_ScrubberSection> createState() => _ScrubberSectionState();
}

class _ScrubberSectionState extends State<_ScrubberSection> {
  bool _isDragging = false;
  double _dragValue = 0.0;
  PlayerProvider? _player;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _player = Provider.of<PlayerProvider>(context, listen: false);
  }

  @override
  void dispose() {
    if (_isDragging) {
      _player?.setScrubbing(false);
    }
    super.dispose();
  }

  static String _format(Duration d) {
    final minutes = d.inMinutes;
    final seconds = d.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();
    final duration = context.select<PlayerProvider, Duration>((p) => p.duration);
    final totalMs = duration.inMilliseconds > 0 ? duration.inMilliseconds.toDouble() : 1.0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: ValueListenableBuilder<Duration>(
        valueListenable: player.positionNotifier,
        builder: (context, position, _) {
          final currentMs = _isDragging ? _dragValue : position.inMilliseconds.clamp(0, duration.inMilliseconds).toDouble();

          return Column(
            children: [
              RepaintBoundary(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 4,
                    activeTrackColor: EmberColors.primaryBlue,
                    inactiveTrackColor: EmberColors.outlineVariant.withValues(alpha: 0.6),
                    thumbColor: Colors.white,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                    overlayColor: EmberColors.primaryBlue.withValues(alpha: 0.2),
                  ),
                  child: Slider(
                    value: currentMs.clamp(0.0, totalMs),
                    max: totalMs,
                    onChangeStart: (val) {
                      setState(() {
                        _isDragging = true;
                        _dragValue = val;
                      });
                      (_player ?? context.read<PlayerProvider>()).setScrubbing(true);
                    },
                    onChanged: (val) {
                      setState(() {
                        _dragValue = val;
                      });
                    },
                    onChangeEnd: (val) {
                      if (mounted) {
                        setState(() {
                          _isDragging = false;
                        });
                      } else {
                        _isDragging = false;
                      }
                      final p = _player;
                      if (p != null) {
                        p.setScrubbing(false);
                        p.seek(Duration(milliseconds: val.toInt()));
                      }
                    },
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _format(Duration(milliseconds: currentMs.toInt())),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: EmberColors.textMuted,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    Text(
                      '-${_format(duration > Duration(milliseconds: currentMs.toInt()) ? duration - Duration(milliseconds: currentMs.toInt()) : Duration.zero)}',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: EmberColors.textMuted,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// =========================================================================
// SPOTIFY TRANSPORT CONTROLS
// =========================================================================

class _TransportControlsSection extends StatelessWidget {
  const _TransportControlsSection();

  @override
  Widget build(BuildContext context) {
    final isShuffle = context.select<PlayerProvider, bool>((p) => p.isShuffle);
    final repeatMode = context.select<PlayerProvider, String>((p) => p.repeatMode);
    final isPlaying = context.select<PlayerProvider, bool>((p) => p.isPlaying);
    final isLoadingStream = context.select<PlayerProvider, bool>((p) => p.isLoadingStream);
    final player = context.read<PlayerProvider>();
    final accent = Theme.of(context).colorScheme.primary;
    final onAccent = EmberColors.onAccent(accent);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          IconButton(
            icon: FaIcon(
              FontAwesomeIcons.shuffle,
              color: isShuffle ? accent : EmberColors.textMuted,
              size: 18,
            ),
            tooltip: isShuffle ? 'Shuffle: On' : 'Shuffle: Off',
            onPressed: () {
              HapticFeedback.lightImpact();
              player.toggleShuffle();
            },
          ),
          IconButton(
            icon: const FaIcon(FontAwesomeIcons.backwardStep, color: EmberColors.textPrimary, size: 24),
            tooltip: 'Previous',
            onPressed: () {
              HapticFeedback.lightImpact();
              player.skipPrevious();
            },
          ),
          // 68px circular play/pause button isolated in RepaintBoundary
          RepaintBoundary(
            child: AnimatedScale(
              scale: isLoadingStream ? 0.93 : 1.0,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              child: Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      Color.lerp(accent, Colors.black, 0.16) ?? accent,
                      accent,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.22),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: IconButton(
                icon: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  transitionBuilder: (child, anim) => ScaleTransition(
                    scale: anim,
                    child: FadeTransition(opacity: anim, child: child),
                  ),
                  child: isLoadingStream
                      ? SizedBox(
                          key: const ValueKey('loading'),
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            valueColor: AlwaysStoppedAnimation<Color>(onAccent),
                          ),
                        )
                      : FaIcon(
                          isPlaying ? FontAwesomeIcons.pause : FontAwesomeIcons.play,
                          key: ValueKey(isPlaying ? 'pause' : 'play'),
                          color: onAccent,
                          size: 24,
                        ),
                ),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    player.togglePlay();
                  },
                ),
              ),
            ),
          ),
          IconButton(
            icon: FaIcon(FontAwesomeIcons.forwardStep, color: EmberColors.textPrimary, size: 24),
            tooltip: 'Next',
            onPressed: () {
              HapticFeedback.lightImpact();
              player.skipNext();
            },
          ),
          IconButton(
            icon: Icon(
              repeatMode == 'one'
                  ? Icons.repeat_one_rounded
                  : Icons.repeat_rounded,
              color: repeatMode != 'off' ? EmberColors.primaryBlue : EmberColors.textMuted,
              size: 24,
            ),
            tooltip: repeatMode == 'one'
                ? 'Repeat: One'
                : (repeatMode == 'all' ? 'Repeat: All' : 'Repeat: Off'),
            onPressed: () {
              HapticFeedback.lightImpact();
              player.cycleRepeatMode();
            },
          ),
        ],
      ),
    );
  }
}

// =========================================================================
// SPOTIFY BOUNCY ANIMATED HEART BUTTON
// =========================================================================

class _SpotifyHeartButton extends StatefulWidget {
  final Song song;
  const _SpotifyHeartButton({required this.song});

  @override
  State<_SpotifyHeartButton> createState() => _SpotifyHeartButtonState();
}

class _SpotifyHeartButtonState extends State<_SpotifyHeartButton> with SingleTickerProviderStateMixin {
  late AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      lowerBound: 0.0,
      upperBound: 1.0,
    );
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _onTap() {
    HapticFeedback.mediumImpact();
    _anim.forward(from: 0.0);
    final player = context.read<PlayerProvider>();
    final isFav = player.isFavorite(widget.song.id);
    player.toggleFavorite(widget.song);

    final accent = Theme.of(context).colorScheme.primary;
    final isOled = EmberTheme.isOled(context);
    SineToast.show(
      context,
      message: !isFav ? 'Added to Liked Songs' : 'Removed from Liked Songs',
      backgroundColor: EmberColors.elevatedSurface(isOled),
      duration: const Duration(seconds: 2),
      leading: FaIcon(
        !isFav ? FontAwesomeIcons.solidHeart : FontAwesomeIcons.heart,
        color: !isFav ? accent : EmberColors.textMuted,
        size: 15,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isFavorite = context.select<PlayerProvider, bool>((p) => p.isFavorite(widget.song.id));

    return GestureDetector(
      onTap: _onTap,
      child: AnimatedBuilder(
        animation: _anim,
        builder: (context, child) {
          final scale = 1.0 + (0.35 * (1.0 - (2 * (_anim.value - 0.5)).abs()));
          return Transform.scale(
            scale: scale,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: FaIcon(
                isFavorite ? FontAwesomeIcons.solidHeart : FontAwesomeIcons.heart,
                size: 24,
                color: isFavorite ? EmberColors.primaryBlue : EmberColors.textMuted,
              ),
            ),
          );
        },
      ),
    );
  }
}

// =========================================================================
// UTILITY PILLS ROW
// =========================================================================

class _UtilityPillsRow extends StatelessWidget {
  final bool showLyrics;
  final VoidCallback onToggleLyrics;

  static bool _isQueueNavigating = false;

  const _UtilityPillsRow({
    required this.showLyrics,
    required this.onToggleLyrics,
  });

  void _showSleepTimerDialog(BuildContext context, PlayerProvider player) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.70,
          minChildSize: 0.45,
          maxChildSize: 0.88,
          expand: false,
          builder: (ctx, scrollController) {
            final isOled = EmberTheme.isOled(ctx);
            final accent = Theme.of(ctx).colorScheme.primary;
            return Container(
              decoration: BoxDecoration(
                color: isOled ? EmberColors.pitchBlack : EmberColors.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border.all(color: EmberColors.outlineVariant.withValues(alpha: 0.45)),
              ),
              child: SafeArea(
                child: ValueListenableBuilder<int>(
                  valueListenable: player.sleepSecondsNotifier,
                  builder: (context, remainingSecs, _) {
                    final isTimerActive = player.sleepAtTrackEnd || remainingSecs > 0;
                    final remainingText = player.sleepAtTrackEnd
                        ? 'At end of this song'
                        : (remainingSecs > 0
                            ? '${(remainingSecs / 60).ceil()} mins remaining'
                            : 'Off');

                    return ListView(
                      controller: scrollController,
                      physics: const ClampingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: EmberColors.textMuted.withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        Center(
                          child: Text(
                            'Sleep Timer',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: EmberColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Center(
                          child: Text(
                            isTimerActive ? 'Active: $remainingText' : 'Set music to stop automatically',
                            style: TextStyle(
                              color: isTimerActive ? accent : EmberColors.textMuted,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Clear & Explicit Cancel / Turn Off Option (Always Available)
                        ListTile(
                          leading: Icon(
                            Icons.timer_off_rounded,
                            color: isTimerActive ? EmberColors.error : EmberColors.textMuted,
                          ),
                          title: Text(
                            'Turn Off Timer',
                            style: TextStyle(
                              color: isTimerActive ? EmberColors.error : EmberColors.textSecondary,
                              fontWeight: isTimerActive ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                          subtitle: Text(
                            isTimerActive ? 'Cancel the active sleep timer immediately' : 'No sleep timer is currently active',
                            style: TextStyle(color: EmberColors.textMuted, fontSize: 11),
                          ),
                          trailing: !isTimerActive ? Icon(Icons.check, color: EmberColors.textMuted, size: 18) : null,
                          onTap: () {
                            player.cancelSleepTimer();
                            Navigator.pop(context);
                          },
                        ),
                        const Divider(color: EmberColors.outlineVariant, height: 16),

                        ListTile(
                          leading: Icon(Icons.music_note_rounded, color: EmberColors.primaryBlue),
                          title: Text('End of this song', style: TextStyle(color: EmberColors.textPrimary, fontWeight: FontWeight.w600)),
                          trailing: player.sleepAtTrackEnd ? Icon(Icons.check, color: EmberColors.primaryBlue) : null,
                          onTap: () {
                            player.setSleepAtTrackEnd(true);
                            Navigator.pop(context);
                          },
                        ),
                        for (final mins in [5, 10, 15, 30, 45, 60, 90, 120])
                          ListTile(
                            leading: FaIcon(FontAwesomeIcons.clock, size: 16, color: EmberColors.textMuted),
                            title: Text('$mins minutes', style: TextStyle(color: EmberColors.textPrimary)),
                            trailing: (!player.sleepAtTrackEnd &&
                                    remainingSecs > 0 &&
                                    (player.sleepSelectedMinutes == mins ||
                                        (player.sleepSelectedMinutes == null &&
                                            ((remainingSecs + 59) ~/ 60) == mins)))
                                ? Icon(Icons.check, color: EmberColors.primaryBlue)
                                : null,
                            onTap: () {
                              player.startSleepTimer(mins);
                              Navigator.pop(context);
                            },
                          ),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final eqPreset = context.select<PlayerProvider, String>((p) => p.eqPreset);
    final eqEnabled = context.select<PlayerProvider, bool>((p) => p.eqEnabled);
    final sleepAtTrackEnd = context.select<PlayerProvider, bool>((p) => p.sleepAtTrackEnd);
    final speed = context.select<PlayerProvider, double>((p) => p.speed);
    final queueLength = context.select<PlayerProvider, int>((p) => p.queue.length);
    final currentIndex = context.select<PlayerProvider, int>((p) => p.currentIndex);
    final player = context.read<PlayerProvider>();

    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 16, bottom: 2, top: 2),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            _PillAction(
              icon: FontAwesomeIcons.alignLeft,
              label: showLyrics ? 'Cover' : 'Lyrics',
              active: showLyrics,
              onTap: onToggleLyrics,
            ),
            const SizedBox(width: 8),
            _PillAction(
              icon: FontAwesomeIcons.sliders,
              label: eqPreset.split(' ').first,
              active: eqEnabled,
              onTap: () => EqualizerScreen.open(context),
            ),
            const SizedBox(width: 8),
            ValueListenableBuilder<int>(
              valueListenable: player.sleepSecondsNotifier,
              builder: (context, remainingSecs, _) {
                final isTimerActive = sleepAtTrackEnd || remainingSecs > 0;
                final label = sleepAtTrackEnd
                    ? 'Track End'
                    : (remainingSecs > 0
                        ? '${(remainingSecs / 60).ceil()}m'
                        : 'Sleep');
                return _PillAction(
                  icon: FontAwesomeIcons.moon,
                  label: label,
                  active: isTimerActive,
                  onTap: () => _showSleepTimerDialog(context, player),
                );
              },
            ),
            const SizedBox(width: 8),
            _PillAction(
              icon: FontAwesomeIcons.gaugeHigh,
              label: '${(speed * 10).round() == speed * 10 ? speed.toStringAsFixed(1) : speed.toStringAsFixed(2)}x',
              active: (speed - 1.0).abs() > 0.01,
              onTap: () => PlaybackSpeedSheet.show(context),
            ),
            const SizedBox(width: 8),
            _PillAction(
              icon: FontAwesomeIcons.listUl,
              label: queueLength > 0
                  ? 'Queue (${currentIndex + 1}/$queueLength)'
                  : 'Queue',
              active: queueLength > 1,
              onTap: () {
                if (_isQueueNavigating) return;
                _isQueueNavigating = true;
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const QueueDiscoveryScreen()),
                ).then((_) => _isQueueNavigating = false);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _PillAction extends StatelessWidget {
  final FaIconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _PillAction({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final isOled = EmberTheme.isOled(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: active ? accent.withValues(alpha: 0.18) : EmberColors.cardSurface(isOled),
          borderRadius: BorderRadius.circular(9999),
          border: Border.all(
            color: active ? accent : EmberColors.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FaIcon(icon, size: 12, color: active ? accent : EmberColors.textSecondary),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: active ? accent : EmberColors.textSecondary,
                fontWeight: FontWeight.w600,
                fontSize: 11.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

