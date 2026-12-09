import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../models/song.dart';
import '../providers/player_provider.dart';
import '../theme/ember_theme.dart';
import '../widgets/spectrum_bars.dart';
import 'track_options_sheet.dart';

typedef SineQueueScreen = QueueDiscoveryScreen;

class QueueDiscoveryScreen extends StatefulWidget {
  const QueueDiscoveryScreen({super.key});

  @override
  State<QueueDiscoveryScreen> createState() => _QueueDiscoveryScreenState();
}

class _QueueDiscoveryScreenState extends State<QueueDiscoveryScreen> {
  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();
    // Surgical selectors with value-stable hashes (never allocate fresh List<Song>.from per check!)
    final currentSong = context.select<PlayerProvider, Song?>((p) => p.currentSong);
    final currentIndex = context.select<PlayerProvider, int>((p) => p.currentIndex);
    final isPlaying = context.select<PlayerProvider, bool>((p) => p.isPlaying);
    final isOled = context.select<PlayerProvider, bool>((p) => p.isOledBlack);
    context.select<PlayerProvider, int>((p) => Object.hash(p.queue.length, Object.hashAll(p.queue.map((s) => s.id))));
    context.select<PlayerProvider, int>((p) => Object.hash(p.recommendations.length, Object.hashAll(p.recommendations.map((s) => s.id))));
    context.select<PlayerProvider, String>((p) => p.playingFrom);
    context.select<PlayerProvider, bool>((p) => p.isLoadingRecommendations);
    context.select<PlayerProvider, bool>((p) => p.isAutoplayEnabled);
    context.select<PlayerProvider, bool>((p) => currentSong != null && p.isFavorite(currentSong.id));

    final queue = player.queue;
    final recommendations = player.recommendations;

    final upNext = currentIndex >= 0 && currentIndex < queue.length - 1
        ? queue.sublist(currentIndex + 1)
        : <Song>[];

    final bgColor = isOled ? EmberColors.pitchBlack : EmberColors.obsidianBase;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 0,
        leading: IconButton(
          icon: FaIcon(FontAwesomeIcons.chevronDown, size: 18, color: EmberColors.textPrimary),
          tooltip: 'Close Queue',
          onPressed: () => Navigator.of(context).pop(),
        ),
        centerTitle: true,
        title: const Text(
          'Queue',
          style: TextStyle(
            color: EmberColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          if (upNext.isNotEmpty)
            TextButton.icon(
              style: TextButton.styleFrom(
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              onPressed: () {
                HapticFeedback.lightImpact();
                player.clearQueue();
              },
              icon: FaIcon(FontAwesomeIcons.trashCan, size: 12, color: EmberColors.textMuted),
              label: const Text(
                'Clear',
                style: TextStyle(
                  color: EmberColors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // ==========================================
          // 1. NOW PLAYING SPOTLIGHT
          // ==========================================
          const SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
            sliver: SliverToBoxAdapter(
              child: Text(
                'NOW PLAYING',
                style: TextStyle(
                  color: EmberColors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
            ),
          ),
          if (currentSong != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: _NowPlayingHighlightCard(
                  currentSong: currentSong,
                  isPlaying: isPlaying,
                  isFavorite: player.isFavorite(currentSong.id),
                  onFavoriteToggle: () {
                    HapticFeedback.lightImpact();
                    player.toggleFavorite(currentSong);
                  },
                ),
              ),
            )
          else
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  'No track currently playing',
                  style: TextStyle(color: EmberColors.textMuted, fontSize: 13),
                ),
              ),
            ),

          const SliverToBoxAdapter(child: SizedBox(height: 16)),

          // ==========================================
          // 2. NEXT IN QUEUE (REORDERABLE & DISMISSIBLE)
          // ==========================================
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text(
                              'NEXT IN QUEUE',
                              style: TextStyle(
                                color: EmberColors.textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.2,
                              ),
                            ),
                            if (player.isMixActive || player.isRadioActive)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.45),
                                    width: 0.8,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      player.isMixActive
                                          ? Icons.all_inclusive_rounded
                                          : Icons.radio_rounded,
                                      size: 10,
                                      color: Theme.of(context).colorScheme.primary,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      player.isMixActive ? 'INFINITE MIX' : 'SMART RADIO',
                                      style: TextStyle(
                                        color: Theme.of(context).colorScheme.primary,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        if (player.playingFrom.isNotEmpty)
                          Text(
                            'From: ${player.playingFrom}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: EmberColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    player.isMixActive
                        ? '${upNext.length}+ upcoming • Infinite'
                        : '${upNext.length} upcoming',
                    style: const TextStyle(
                      color: EmberColors.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (upNext.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
                child: Center(
                  child: Text(
                    player.isMixActive
                        ? 'Infinite Mix Active • Fetching more tracks...'
                        : 'Queue is empty • Next tracks will play via Smart Autoplay',
                    style: const TextStyle(color: EmberColors.textMuted, fontSize: 13),
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              sliver: SliverReorderableList(
                itemCount: upNext.length,
                onReorder: (oldIdx, newIdx) {
                  HapticFeedback.lightImpact();
                  final actualOld = currentIndex + 1 + oldIdx;
                  final actualNew = currentIndex + 1 + newIdx;
                  player.reorderQueue(actualOld, actualNew);
                },
                proxyDecorator: (Widget child, int index, Animation<double> animation) {
                  return AnimatedBuilder(
                    animation: animation,
                    builder: (context, _) {
                      final animValue = Curves.easeInOutCubic.transform(animation.value);
                      final scale = 1.0 + (0.03 * animValue);
                      final activeAccent = Theme.of(context).colorScheme.primary;
                      return Transform.scale(
                        scale: scale,
                        child: Material(
                          color: Colors.transparent,
                          elevation: 8.0 * animValue,
                          shadowColor: activeAccent.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            decoration: BoxDecoration(
                              color: EmberColors.surfaceContainerHigh.withValues(alpha: 0.95),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: activeAccent.withValues(alpha: 0.6),
                                width: 1.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: activeAccent.withValues(alpha: 0.25 * animValue),
                                  blurRadius: 16,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            child: child,
                          ),
                        ),
                      );
                    },
                  );
                },
                itemBuilder: (context, index) {
                  final song = upNext[index];
                  final globalIdx = currentIndex + 1 + index;

                  return RepaintBoundary(
                    key: ValueKey('queue_item_${song.id}_$globalIdx'),
                    child: Dismissible(
                      key: ValueKey('dismiss_${song.id}_$globalIdx'),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              EmberColors.error.withValues(alpha: 0.1),
                              EmberColors.error.withValues(alpha: 0.85),
                            ],
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Remove',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 12.5,
                                letterSpacing: 0.5,
                              ),
                            ),
                            SizedBox(width: 8),
                            FaIcon(FontAwesomeIcons.trashCan, color: Colors.white, size: 14),
                          ],
                        ),
                      ),
                      onDismissed: (_) {
                        HapticFeedback.mediumImpact();
                        final removedSong = song;
                        int removalIndex;
                        if (globalIdx >= 0 &&
                            globalIdx < player.queue.length &&
                            player.queue[globalIdx].id == song.id) {
                          removalIndex = globalIdx;
                        } else {
                          final fallbackIdx = player.queue.indexWhere(
                            (s) => s.id == song.id,
                            currentIndex + 1,
                          );
                          removalIndex = fallbackIdx != -1
                              ? fallbackIdx
                              : globalIdx.clamp(0, player.queue.length - 1);
                        }
                        if (removalIndex >= 0 && removalIndex < player.queue.length) {
                          player.removeTrackAt(removalIndex);
                        }
                        ScaffoldMessenger.of(context).hideCurrentSnackBar();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: EmberColors.surfaceContainerHigh,
                            duration: const Duration(seconds: 4),
                            content: Text(
                              'Removed "${removedSong.title}" from queue',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: EmberColors.textPrimary, fontSize: 12.5),
                            ),
                            action: SnackBarAction(
                              label: 'Undo',
                              textColor: Theme.of(context).colorScheme.primary,
                              onPressed: () {
                                player.insertInQueue(removalIndex, removedSong);
                              },
                            ),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Material(
                          color: EmberColors.surfaceContainerLowest.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(10),
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              player.playSong(song);
                            },
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: CachedNetworkImage(
                                imageUrl: song.artworkUrl,
                                width: 44,
                                height: 44,
                                memCacheWidth: 150,
                                memCacheHeight: 150,
                                fit: BoxFit.cover,
                                errorWidget: (_, _, _) => Container(
                                  width: 44,
                                  height: 44,
                                  color: EmberColors.surfaceContainerHigh,
                                  child: Icon(Icons.music_note_rounded, color: EmberColors.textMuted, size: 18),
                                ),
                              ),
                            ),
                            title: Text(
                              song.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: EmberColors.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              song.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: EmberColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                                  icon: FaIcon(FontAwesomeIcons.ellipsisVertical, size: 14, color: EmberColors.textMuted),
                                  onPressed: () => TrackOptionsSheet.show(context, song),
                                ),
                                ReorderableDragStartListener(
                                  index: index,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                                    child: Icon(Icons.drag_handle_rounded, color: EmberColors.textMuted, size: 22),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

          const SliverToBoxAdapter(child: SizedBox(height: 20)),

          // ==========================================
          // 3. SMART AUTOPLAY & RECOMMENDATIONS
          // ==========================================
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SMART AUTOPLAY & RADIO',
                          style: TextStyle(
                            color: EmberColors.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                          ),
                        ),
                        Text(
                          'Keep playing similar tracks when queue finishes',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: EmberColors.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Switch(
                    value: player.isAutoplayEnabled,
                    activeTrackColor: Theme.of(context).colorScheme.primary,
                    onChanged: (val) {
                      HapticFeedback.lightImpact();
                      player.toggleAutoplay();
                    },
                  ),
                ],
              ),
            ),
          ),

          if (player.isAutoplayEnabled && recommendations.isNotEmpty) ...[
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final song = recommendations[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Material(
                        color: EmberColors.surfaceContainerLowest.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(10),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            player.playSong(song);
                          },
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: CachedNetworkImage(
                              imageUrl: song.artworkUrl,
                              width: 44,
                              height: 44,
                              memCacheWidth: 150,
                              memCacheHeight: 150,
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) => Container(
                                width: 44,
                                height: 44,
                                color: EmberColors.surfaceContainerHigh,
                                child: Icon(Icons.music_note_rounded, color: EmberColors.textMuted, size: 18),
                              ),
                            ),
                          ),
                          title: Text(
                            song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: EmberColors.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            song.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: EmberColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          trailing: IconButton(
                            icon: Icon(Icons.add_circle_outline_rounded, color: Theme.of(context).colorScheme.primary, size: 22),
                            tooltip: 'Add to queue',
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              player.addToQueue(song);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  backgroundColor: EmberColors.surfaceContainerHigh,
                                  duration: const Duration(seconds: 1),
                                  content: Text(
                                    'Added "${song.title}" to queue',
                                    style: TextStyle(color: Theme.of(context).colorScheme.secondary, fontSize: 12.5),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    );
                  },
                  childCount: recommendations.length,
                ),
              ),
            ),
          ],

          const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ],
      ),
    );
  }
}

class _NowPlayingHighlightCard extends StatefulWidget {
  final Song currentSong;
  final bool isPlaying;
  final bool isFavorite;
  final VoidCallback onFavoriteToggle;

  const _NowPlayingHighlightCard({
    required this.currentSong,
    required this.isPlaying,
    required this.isFavorite,
    required this.onFavoriteToggle,
  });

  @override
  State<_NowPlayingHighlightCard> createState() => _NowPlayingHighlightCardState();
}

class _NowPlayingHighlightCardState extends State<_NowPlayingHighlightCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _pulseAnimation = CurvedAnimation(
      parent: _pulseController,
      curve: Curves.easeInOutCubic,
    );
    if (widget.isPlaying) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant _NowPlayingHighlightCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying && !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    } else if (!widget.isPlaying && _pulseController.isAnimating) {
      _pulseController.stop();
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeAccent = Theme.of(context).colorScheme.primary;

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _pulseAnimation,
        builder: (context, child) {
          final pulseVal = widget.isPlaying ? _pulseAnimation.value : 0.0;
          final borderAlpha = 0.35 + (0.40 * pulseVal);

          return Container(
            decoration: BoxDecoration(
              color: EmberColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: activeAccent.withValues(alpha: borderAlpha),
                width: 1.4,
              ),
            ),
            child: child,
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
              children: [
                // Album Art with Playing Overlay & Equalizer Bars
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CachedNetworkImage(
                        imageUrl: widget.currentSong.artworkUrl,
                        width: 52,
                        height: 52,
                        memCacheWidth: 150,
                        memCacheHeight: 150,
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) => Container(
                          width: 52,
                          height: 52,
                          color: EmberColors.surfaceContainerHigh,
                          child: Icon(Icons.music_note_rounded, color: activeAccent),
                        ),
                      ),
                      if (widget.isPlaying)
                        Container(
                          width: 52,
                          height: 52,
                          color: Colors.black.withValues(alpha: 0.4),
                          child: const Center(
                            child: RepaintBoundary(
                              child: SpectrumBars(isPlaying: true, height: 16),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                // Track Title & Artist
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.currentSong.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: activeAccent,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: activeAccent.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'Opus HQ',
                              style: TextStyle(
                                color: activeAccent,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              widget.currentSong.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: EmberColors.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // Favorite Heart Button
                IconButton(
                  icon: FaIcon(
                    widget.isFavorite
                        ? FontAwesomeIcons.solidHeart
                        : FontAwesomeIcons.heart,
                    size: 18,
                    color: widget.isFavorite
                        ? activeAccent
                        : EmberColors.textMuted,
                  ),
                  onPressed: widget.onFavoriteToggle,
                ),
              ],
            ),
          ),
      ),
    );
  }
}
