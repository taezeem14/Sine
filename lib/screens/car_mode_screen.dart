import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/song.dart';
import '../providers/player_provider.dart';
import '../theme/ember_theme.dart';

class CarModeScreen extends StatefulWidget {
  const CarModeScreen({super.key});

  static void show(BuildContext context) {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 260),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (context, anim, secAnim) => const CarModeScreen(),
        transitionsBuilder: (context, anim, secAnim, child) {
          final fade = Tween<double>(begin: 0.0, end: 1.0)
              .chain(CurveTween(curve: Curves.easeOutCubic));
          return FadeTransition(opacity: anim.drive(fade), child: child);
        },
      ),
    );
  }

  @override
  State<CarModeScreen> createState() => _CarModeScreenState();
}

class _CarModeScreenState extends State<CarModeScreen> {
  PlayerProvider? _player;
  bool _isScrubbing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _player = Provider.of<PlayerProvider>(context, listen: false);
  }

  @override
  void dispose() {
    if (_isScrubbing) {
      _player?.setScrubbing(false);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();
    final currentSong = context.select<PlayerProvider, Song?>((p) => p.currentSong);
    final isPlaying = context.select<PlayerProvider, bool>((p) => p.isPlaying);
    final duration = context.select<PlayerProvider, Duration>((p) => p.duration);
    final isFav = context.select<PlayerProvider, bool>(
      (p) => p.currentSong != null && p.isFavorite(p.currentSong!.id),
    );

    return Scaffold(
      backgroundColor: EmberTheme.isOled(context)
          ? EmberColors.pitchBlack
          : EmberColors.obsidianBase,
      body: SafeArea(
        child: GestureDetector(
          onHorizontalDragEnd: (details) {
            if (details.primaryVelocity != null) {
              if (details.primaryVelocity! < -250) {
                // Swipe Left -> Skip Next
                HapticFeedback.mediumImpact();
                player.skipToNext();
              } else if (details.primaryVelocity! > 250) {
                // Swipe Right -> Skip Prev
                HapticFeedback.mediumImpact();
                player.skipToPrevious();
              }
            }
          },
          onTap: () {
            HapticFeedback.selectionClick();
            player.togglePlayPause();
          },
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Container(
                  color: Colors.transparent, // Ensure gesture detector covers whole area
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Top Action Bar: Exit & Status (absorb stray header taps/swipes)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {},
                        onHorizontalDragEnd: (_) {},
                        child: Builder(
                          builder: (context) {
                            final headerAccent = Theme.of(context).colorScheme.primary;
                            return Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      FaIcon(FontAwesomeIcons.car, size: 20, color: headerAccent),
                                      const SizedBox(width: 10),
                                      Flexible(
                                        child: Text(
                                          'CAR MODE',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: headerAccent,
                                            fontSize: 14,
                                            fontWeight: FontWeight.bold,
                                            letterSpacing: 2.0,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const FaIcon(FontAwesomeIcons.xmark, size: 24, color: EmberColors.textPrimary),
                                  tooltip: 'Exit Car Mode',
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    Navigator.pop(context);
                                  },
                                ),
                              ],
                            );
                          },
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Center Album Thumbnail / Disc
                if (currentSong != null)
                  Builder(
                    builder: (context) {
                      final accent = Theme.of(context).colorScheme.primary;
                      final isOled = EmberTheme.isOled(context);
                      return Container(
                        width: 140,
                        height: 140,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(alpha: 0.35),
                              blurRadius: 30,
                              spreadRadius: 4,
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: CachedNetworkImage(
                          imageUrl: currentSong.artworkUrl,
                          memCacheWidth: 280,
                          memCacheHeight: 280,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) => Container(
                            color: EmberColors.cardSurface(isOled),
                            child: Center(
                              child: FaIcon(FontAwesomeIcons.music, size: 48, color: accent),
                            ),
                          ),
                        ),
                      );
                    },
                  ),

                const SizedBox(height: 24),

                // Giant Readable Title and Artist
                Text(
                  currentSong?.title ?? 'No Song Playing',
                  style: const TextStyle(
                    color: EmberColors.textPrimary,
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Text(
                  currentSong?.artist ?? 'Tap anywhere to play',
                  style: const TextStyle(
                    color: EmberColors.textSecondary,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),

                const SizedBox(height: 16),

                // Live 120 FPS High-Contrast Progress Bar via positionNotifier (absorbs disabled/edge misses)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {},
                  onHorizontalDragEnd: (_) {},
                  child: ValueListenableBuilder<Duration>(
                    valueListenable: player.positionNotifier,
                    builder: (context, pos, _) {
                      final accent = Theme.of(context).colorScheme.primary;
                      final isOled = EmberTheme.isOled(context);
                      final totalMs = duration.inMilliseconds;
                      final progress = totalMs > 0
                          ? (pos.inMilliseconds / totalMs).clamp(0.0, 1.0)
                          : 0.0;
                      return SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 6,
                          activeTrackColor: accent,
                          inactiveTrackColor: EmberColors.elevatedSurface(isOled),
                          thumbColor: accent,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
                        ),
                        child: Slider(
                          value: progress,
                          allowedInteraction: SliderInteraction.slideThumb,
                          onChangeStart: totalMs > 0
                              ? (_) {
                                  _isScrubbing = true;
                                  player.setScrubbing(true);
                                }
                              : null,
                          onChanged: totalMs > 0
                              ? (val) {
                                  final targetMs = (val * totalMs).round().clamp(0, totalMs);
                                  player.seek(Duration(milliseconds: targetMs));
                                }
                              : null,
                          onChangeEnd: totalMs > 0
                              ? (val) {
                                  final targetMs = (val * totalMs).round().clamp(0, totalMs);
                                  player.seek(Duration(milliseconds: targetMs));
                                  _isScrubbing = false;
                                  player.setScrubbing(false);
                                }
                              : null,
                        ),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 16),

                // Huge Touch Target Media Controls (protected from outer tap/swipe fallthrough & responsive width)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {},
                  onHorizontalDragEnd: (_) {},
                  child: Builder(
                    builder: (context) {
                      final accent = Theme.of(context).colorScheme.primary;
                      final onAccent = EmberColors.onAccent(accent);
                      final isOled = EmberTheme.isOled(context);
                      final controlBg = EmberColors.elevatedSurface(isOled);
                      final availableW = math.max(0.0, constraints.maxWidth - 28.0);
                      return FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(
                          width: math.max(356.0, availableW),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              // Favorite Toggle
                              IconButton(
                                iconSize: 32,
                                icon: FaIcon(
                                  isFav
                                      ? FontAwesomeIcons.solidHeart
                                      : FontAwesomeIcons.heart,
                                  color: isFav
                                      ? accent
                                      : EmberColors.textSecondary,
                                ),
                                onPressed: currentSong == null
                                    ? null
                                    : () {
                                        HapticFeedback.lightImpact();
                                        player.toggleFavorite(currentSong);
                                      },
                              ),

                              // Previous Track (68dp)
                              Container(
                                width: 68,
                                height: 68,
                                decoration: BoxDecoration(
                                  color: controlBg,
                                  shape: BoxShape.circle,
                                ),
                                child: IconButton(
                                  iconSize: 30,
                                  icon: const FaIcon(FontAwesomeIcons.backwardStep, color: EmberColors.textPrimary),
                                  onPressed: () {
                                    HapticFeedback.mediumImpact();
                                    player.skipToPrevious();
                                  },
                                ),
                              ),

                              // Giant Center Play/Pause (92dp)
                              Container(
                                width: 92,
                                height: 92,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Color.lerp(accent, Colors.black, 0.18) ?? accent,
                                      accent,
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: accent.withValues(alpha: 0.45),
                                      blurRadius: 20,
                                      spreadRadius: 2,
                                    ),
                                  ],
                                ),
                                child: IconButton(
                                  iconSize: 42,
                                  icon: FaIcon(
                                    isPlaying ? FontAwesomeIcons.pause : FontAwesomeIcons.play,
                                    color: onAccent,
                                  ),
                                  onPressed: () {
                                    HapticFeedback.heavyImpact();
                                    player.togglePlayPause();
                                  },
                                ),
                              ),

                              // Next Track (68dp)
                              Container(
                                width: 68,
                                height: 68,
                                decoration: BoxDecoration(
                                  color: controlBg,
                                  shape: BoxShape.circle,
                                ),
                                child: IconButton(
                                  iconSize: 30,
                                  icon: const FaIcon(FontAwesomeIcons.forwardStep, color: EmberColors.textPrimary),
                                  onPressed: () {
                                    HapticFeedback.mediumImpact();
                                    player.skipToNext();
                                  },
                                ),
                              ),

                              // 15s Forward Jump
                              IconButton(
                                iconSize: 28,
                                icon: const FaIcon(FontAwesomeIcons.rotateRight, color: EmberColors.textSecondary),
                                onPressed: () {
                                  HapticFeedback.lightImpact();
                                  player.seek(player.position + const Duration(seconds: 15));
                                },
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 16),

                // Hint
                const Text(
                  'Swipe anywhere: ← Next  |  Prev →',
                  style: TextStyle(
                    color: EmberColors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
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
    );
  }
}
