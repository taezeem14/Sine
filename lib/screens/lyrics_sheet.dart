import 'package:flutter/material.dart';
import '../models/song.dart';
import '../theme/ember_theme.dart';
import '../widgets/synchronized_lyrics_view.dart';

class LyricsSheet extends StatelessWidget {
  final Song song;

  const LyricsSheet({super.key, required this.song});

  static void show(BuildContext context, Song song) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => LyricsSheet(song: song),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeSong = song;
    final accent = Theme.of(context).colorScheme.primary;
    final isOled = EmberTheme.isOled(context);
    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      decoration: BoxDecoration(
        color: isOled ? EmberColors.pitchBlack : EmberColors.obsidianBase,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: EmberColors.outlineVariant.withValues(alpha: 0.45), width: 1),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            // Drag handle
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: EmberColors.textMuted.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Lyrics',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                color: accent,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        Text(
                          '${activeSong.title} • ${activeSong.artist}',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: EmberColors.textMuted,
                              ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: EmberColors.textSecondary),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(color: EmberColors.outlineVariant, height: 1),
            Expanded(
              child: SynchronizedLyricsView(song: song),
            ),
          ],
        ),
      ),
    );
  }
}
