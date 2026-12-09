import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import '../models/song.dart';
import '../models/playlist.dart';
import '../providers/player_provider.dart';
import '../theme/ember_theme.dart';
import '../widgets/sine_qr_code_sheet.dart';
import 'sound_shaping_sheet.dart';
import '../widgets/track_metadata_sheet.dart';

class TrackOptionsSheet extends StatelessWidget {
  final Song song;
  final BuildContext? parentContext;

  const TrackOptionsSheet({super.key, required this.song, this.parentContext});

  static void show(BuildContext context, Song song) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => TrackOptionsSheet(song: song, parentContext: context),
    );
  }

  void _showAddToPlaylistDialog(BuildContext context, PlayerProvider player) {
    final titleController = TextEditingController();
    final accent = Theme.of(context).colorScheme.primary;
    final onAccent = EmberColors.onAccent(accent);
    final isOled = EmberTheme.isOled(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: isOled ? EmberColors.pitchBlack : EmberColors.obsidianBase,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.75,
            ),
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
                left: 20,
                right: 20,
                top: 16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Add to Playlist',
                      style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                            color: EmberColors.textPrimary,
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    IconButton(
                      icon: FaIcon(FontAwesomeIcons.plus, size: 16, color: accent),
                      onPressed: () {
                        showDialog(
                          context: ctx,
                          builder: (dCtx) => AlertDialog(
                            backgroundColor: EmberColors.dialogSurface(isOled),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                              side: const BorderSide(color: EmberColors.outlineVariant),
                            ),
                            title: const Text('New Playlist', style: TextStyle(color: EmberColors.textPrimary)),
                            content: TextField(
                              controller: titleController,
                              autofocus: true,
                              style: const TextStyle(color: EmberColors.textPrimary),
                              decoration: InputDecoration(
                                hintText: 'Playlist name...',
                                hintStyle: const TextStyle(color: EmberColors.textMuted),
                                filled: true,
                                fillColor: EmberColors.elevatedSurface(isOled),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dCtx),
                                child: const Text('Cancel', style: TextStyle(color: EmberColors.textMuted)),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: accent,
                                  foregroundColor: onAccent,
                                  shape: const StadiumBorder(),
                                ),
                                onPressed: () {
                                  if (titleController.text.trim().isNotEmpty) {
                                    player.createPlaylist(titleController.text.trim());
                                    Navigator.pop(dCtx);
                                  }
                                },
                                child: Text('Create', style: TextStyle(color: onAccent, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Selector<PlayerProvider, List<Playlist>>(
                  selector: (_, p) => List<Playlist>.of(p.playlists),
                  builder: (selCtx, playlists, _) {
                    if (playlists.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Column(
                            children: [
                              Text('No playlists yet', style: TextStyle(color: EmberColors.textMuted)),
                              const SizedBox(height: 10),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(backgroundColor: EmberColors.primaryBlue),
                                onPressed: () {
                                  player.createPlaylist('My Favorites');
                                  Navigator.pop(ctx);
                                },
                                icon: FaIcon(FontAwesomeIcons.plus, size: 14, color: EmberColors.obsidianBase),
                                label: Text('Create "My Favorites"', style: TextStyle(color: EmberColors.obsidianBase, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final p in playlists)
                          ListTile(
                            leading: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: EmberColors.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Center(
                                child: FaIcon(FontAwesomeIcons.music, size: 16, color: accent),
                              ),
                            ),
                            title: Text(p.title, style: const TextStyle(color: EmberColors.textPrimary, fontWeight: FontWeight.w600)),
                            subtitle: Text('${p.songs.length} tracks', style: const TextStyle(color: EmberColors.textMuted, fontSize: 12)),
                            onTap: () {
                              player.addSongToPlaylist(p.id, song);
                              Navigator.pop(ctx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  behavior: SnackBarBehavior.floating,
                                  backgroundColor: EmberColors.elevatedSurface(isOled),
                                  content: Text('Added to "${p.title}"', style: const TextStyle(color: EmberColors.textPrimary)),
                                ),
                              );
                            },
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      );
      },
    ).then((_) => titleController.dispose());
  }

  void _showSpecsDialog(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final isOled = EmberTheme.isOled(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: EmberColors.dialogSurface(isOled),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: EmberColors.outlineVariant),
        ),
        title: Row(
          children: [
            FaIcon(FontAwesomeIcons.circleInfo, size: 18, color: accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Track Tech Specs',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(color: EmberColors.textPrimary, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SpecRow(label: 'Track Title', value: song.title),
              _SpecRow(label: 'Artist', value: song.artist),
              const _SpecRow(label: 'Audio Stream Bitrate', value: '160 kbps (High Bitrate Opus / AAC)'),
              const _SpecRow(label: 'Audio Codec', value: 'Opus / MPEG-4 AAC'),
              const _SpecRow(label: 'Sample Rate', value: '44.1 kHz / 16-bit Stereo'),
              _SpecRow(label: 'Duration', value: '${song.duration.inMinutes}:${(song.duration.inSeconds % 60).toString().padLeft(2, '0')}'),
              const _SpecRow(label: 'Source', value: 'YouTube Music (NewPipe Extractor)'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Close', style: TextStyle(color: accent, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();
    final isDownloaded = context.select<PlayerProvider, bool>((p) => p.isDownloaded(song.id));
    final isCurrentSong = context.select<PlayerProvider, bool>((p) => p.currentSong?.id == song.id);
    final hostContext = parentContext ?? Navigator.of(context, rootNavigator: true).context;

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.45,
      maxChildSize: 0.90,
      expand: false,
      builder: (context, scrollController) {
        final accent = Theme.of(context).colorScheme.primary;
        final isOled = EmberTheme.isOled(context);
        return Container(
          decoration: BoxDecoration(
            color: isOled ? EmberColors.pitchBlack : EmberColors.obsidianBase,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: EmberColors.outlineVariant.withValues(alpha: 0.45)),
          ),
          child: SafeArea(
            child: ListView(
              controller: scrollController,
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: EmberColors.textMuted.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
            // Song Summary Header
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: song.artworkUrl.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: song.artworkUrl,
                          width: 48,
                          height: 48,
                          memCacheWidth: 150,
                          memCacheHeight: 150,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) => FaIcon(FontAwesomeIcons.music, size: 20, color: accent),
                        )
                      : FaIcon(FontAwesomeIcons.music, size: 20, color: accent),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: EmberColors.textPrimary, fontWeight: FontWeight.bold, fontSize: 15)),
                      const SizedBox(height: 2),
                      Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: EmberColors.textSecondary, fontSize: 13)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(color: EmberColors.outlineVariant, height: 1),
            const SizedBox(height: 8),

            // Action Options
            if (isCurrentSong)
              _OptionTile(
                icon: FontAwesomeIcons.stop,
                iconColor: EmberColors.error,
                title: 'Stop Playback / Cut Song',
                subtitle: 'Immediately stop playing and dismiss active song',
                onTap: () {
                  final messenger = ScaffoldMessenger.of(hostContext);
                  Navigator.pop(context);
                  player.stopPlayback();
                  messenger.showSnackBar(
                    SnackBar(
                      behavior: SnackBarBehavior.floating,
                      backgroundColor: EmberColors.elevatedSurface(isOled),
                      content: const Text('Playback stopped', style: TextStyle(color: EmberColors.textPrimary)),
                    ),
                  );
                },
              ),
            _OptionTile(
              icon: FontAwesomeIcons.qrcode,
              iconColor: accent,
              title: 'Show Sine QR Code',
              subtitle: 'Scannable QR code for instant offline & online sharing',
              onTap: () {
                Navigator.pop(context);
                if (hostContext.mounted) {
                  SineQrCodeSheet.show(hostContext, song);
                }
              },
            ),
            _OptionTile(
              icon: FontAwesomeIcons.folderPlus,
              title: 'Add to Playlist',
              subtitle: 'Save track into custom playlist',
              onTap: () {
                Navigator.pop(context);
                if (hostContext.mounted) {
                  _showAddToPlaylistDialog(hostContext, player);
                }
              },
            ),
            if (isDownloaded)
              _OptionTile(
                icon: FontAwesomeIcons.trashCan,
                iconColor: EmberColors.error,
                title: 'Remove Download',
                subtitle: 'Delete offline audio file from device storage',
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(hostContext);
                  Navigator.pop(context);
                  await player.deleteDownload(song.id);
                  messenger.showSnackBar(
                    SnackBar(
                      behavior: SnackBarBehavior.floating,
                      backgroundColor: EmberColors.elevatedSurface(isOled),
                      content: const Text('Removed track from downloads', style: TextStyle(color: EmberColors.error)),
                    ),
                  );
                },
              )
            else
              _OptionTile(
                icon: FontAwesomeIcons.download,
                iconColor: null,
                title: 'Download Audio (MP3/M4A)',
                subtitle: 'Save high-bitrate audio to Sine-Music folder',
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(hostContext);
                  Navigator.pop(context);
                  messenger.showSnackBar(
                    SnackBar(
                      behavior: SnackBarBehavior.floating,
                      backgroundColor: EmberColors.elevatedSurface(isOled),
                      content: Text('Downloading "${song.title}" audio...', style: const TextStyle(color: EmberColors.textPrimary)),
                    ),
                  );
                  final path = await player.downloadAudio(song);
                  if (path != null) {
                    messenger.showSnackBar(
                      SnackBar(
                        behavior: SnackBarBehavior.floating,
                        backgroundColor: EmberColors.elevatedSurface(isOled),
                        content: const Text('Saved to Sine-Music folder!', style: TextStyle(color: EmberColors.textPrimary)),
                      ),
                    );
                  } else {
                    messenger.showSnackBar(
                      SnackBar(
                        behavior: SnackBarBehavior.floating,
                        backgroundColor: EmberColors.elevatedSurface(isOled),
                        content: const Text('Audio download failed. Check network or storage.', style: TextStyle(color: EmberColors.error)),
                      ),
                    );
                  }
                },
              ),
            _OptionTile(
              icon: FontAwesomeIcons.video,
              title: 'Download Video (MP4)',
              subtitle: 'Save HD video directly to Movies/Sine-Videos folder',
              onTap: () async {
                final messenger = ScaffoldMessenger.of(hostContext);
                Navigator.pop(context);
                messenger.showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    backgroundColor: EmberColors.elevatedSurface(isOled),
                    content: Text('Downloading MP4 video for "${song.title}"...', style: const TextStyle(color: EmberColors.textPrimary)),
                  ),
                );
                final path = await player.downloadVideo(song);
                if (path != null) {
                  messenger.showSnackBar(
                    SnackBar(
                      behavior: SnackBarBehavior.floating,
                      backgroundColor: EmberColors.elevatedSurface(isOled),
                      content: const Text('Video saved to Movies/Sine-Videos folder!', style: TextStyle(color: EmberColors.textPrimary)),
                    ),
                  );
                } else {
                  messenger.showSnackBar(
                    SnackBar(
                      behavior: SnackBarBehavior.floating,
                      backgroundColor: EmberColors.elevatedSurface(isOled),
                      content: const Text('Video download failed. Check network or storage.', style: TextStyle(color: EmberColors.error)),
                    ),
                  );
                }
              },
            ),
            _OptionTile(
              icon: FontAwesomeIcons.radio,
              title: 'Start Song Radio',
              subtitle: 'Infinite algorithmic station seeded from this track',
              onTap: () {
                final messenger = ScaffoldMessenger.of(hostContext);
                Navigator.pop(context);
                player.startRadio(song, isArtistRadio: false);
                messenger.showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    backgroundColor: EmberColors.elevatedSurface(isOled),
                    content: Text('Started Song Radio based on "${song.title}"', style: const TextStyle(color: EmberColors.textPrimary)),
                  ),
                );
              },
            ),
            _OptionTile(
              icon: FontAwesomeIcons.microphoneLines,
              title: 'Start Artist Radio',
              subtitle: 'Explore music from ${song.artist} & similar artists',
              onTap: () {
                final messenger = ScaffoldMessenger.of(hostContext);
                Navigator.pop(context);
                player.startRadio(song, isArtistRadio: true);
                messenger.showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    backgroundColor: EmberColors.elevatedSurface(isOled),
                    content: Text('Started Artist Radio for "${song.artist}"', style: const TextStyle(color: EmberColors.textPrimary)),
                  ),
                );
              },
            ),
            _OptionTile(
              icon: FontAwesomeIcons.forward,
              title: 'Play Next',
              subtitle: 'Insert track right after current song',
              onTap: () {
                final messenger = ScaffoldMessenger.of(hostContext);
                Navigator.pop(context);
                player.playNext(song);
                messenger.showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    backgroundColor: EmberColors.elevatedSurface(isOled),
                    content: Text('"${song.title}" will play next', style: const TextStyle(color: EmberColors.textPrimary)),
                  ),
                );
              },
            ),
            _OptionTile(
              icon: FontAwesomeIcons.listOl,
              title: 'Add to Queue',
              subtitle: 'Append track to the bottom of the queue',
              onTap: () {
                final messenger = ScaffoldMessenger.of(hostContext);
                Navigator.pop(context);
                player.addToQueue(song);
                messenger.showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    backgroundColor: EmberColors.elevatedSurface(isOled),
                    content: Text('Added "${song.title}" to queue', style: const TextStyle(color: EmberColors.textPrimary)),
                  ),
                );
              },
            ),
            _OptionTile(
              icon: FontAwesomeIcons.sliders,
              title: 'Equalizer & Sound Shaping',
              subtitle: 'Tune frequencies, presets & bass boost',
              onTap: () {
                Navigator.pop(context);
                Future.microtask(() {
                  if (hostContext.mounted) SoundShapingSheet.show(hostContext);
                });
              },
            ),
            _OptionTile(
              icon: FontAwesomeIcons.penToSquare,
              title: 'Edit Track Metadata',
              subtitle: 'Clean up YouTube tags or edit title & artist',
              onTap: () {
                Navigator.pop(context);
                Future.microtask(() {
                  if (hostContext.mounted) TrackMetadataSheet.show(hostContext, song);
                });
              },
            ),
            _OptionTile(
              icon: FontAwesomeIcons.circleInfo,
              title: 'Technical Specs & Details',
              subtitle: 'Bitrate, codec, duration & stream info',
              onTap: () {
                Navigator.pop(context);
                Future.microtask(() {
                  if (hostContext.mounted) _showSpecsDialog(hostContext);
                });
              },
            ),
          ],
        ),
      ),
    );
      },
    );
  }
}

class _OptionTile extends StatelessWidget {
  final FaIconData icon;
  final Color? iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _OptionTile({
    required this.icon,
    this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      leading: FaIcon(icon, size: 18, color: iconColor ?? EmberColors.primaryBlue),
      title: Text(title, style: TextStyle(color: EmberColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 14)),
      subtitle: Text(subtitle, style: TextStyle(color: EmberColors.textMuted, fontSize: 11)),
      onTap: onTap,
    );
  }
}

class _SpecRow extends StatelessWidget {
  final String label;
  final String value;

  const _SpecRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: EmberColors.textMuted, fontSize: 11, fontWeight: FontWeight.bold)),
          const SizedBox(height: 1),
          Text(value, style: TextStyle(color: EmberColors.textPrimary, fontSize: 13)),
        ],
      ),
    );
  }
}
