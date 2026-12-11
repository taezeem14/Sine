import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../models/song.dart';
import '../models/playlist.dart';
import '../theme/ember_theme.dart';
import 'sine_toast.dart';

class SineQrCodeSheet extends StatelessWidget {
  final Song? song;
  final Playlist? playlist;

  const SineQrCodeSheet({
    super.key,
    this.song,
    this.playlist,
  }) : assert(song != null || playlist != null, 'Either song or playlist must be provided');

  static void show(BuildContext context, Song song) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SineQrCodeSheet(song: song),
    );
  }

  static void showForPlaylist(BuildContext context, Playlist playlist) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SineQrCodeSheet(playlist: playlist),
    );
  }

  String get _qrPayload {
    if (playlist != null) {
      final p = playlist!;
      final encodedTitle = Uri.encodeComponent(p.title);
      final isYt = p.id.startsWith('PL') || p.id.startsWith('yt_') || p.id.startsWith('RD');
      final ytId = isYt ? p.id.replaceFirst('yt_pl_', '').replaceFirst('yt_mix_', '') : '';
      final prefix = 'sine://playlist?id=${p.id}&title=$encodedTitle&ytId=$ytId&mix=${p.isInfiniteMix ? '1' : '0'}&tracks=';

      // Stay safely under QR Version 40-L binary capacity (~2,953 bytes)
      final trackBuf = StringBuffer();
      const maxTotalLength = 2500;
      for (final s in p.songs.take(25)) {
        final safeId = s.id.replaceAll('*', '').replaceAll('~', '');
        final safeArtist = s.artist.replaceAll('*', '').replaceAll('~', '');
        final safeTitle = s.title.replaceAll('*', '').replaceAll('~', '');
        final candidate = trackBuf.isEmpty ? '$safeId*$safeArtist*$safeTitle' : '${trackBuf.toString()}~$safeId*$safeArtist*$safeTitle';
        final encodedCand = Uri.encodeComponent(candidate);
        if (prefix.length + encodedCand.length > maxTotalLength) {
          break;
        }
        if (trackBuf.isNotEmpty) trackBuf.write('~');
        trackBuf.write('$safeId*$safeArtist*$safeTitle');
      }

      return '$prefix${Uri.encodeComponent(trackBuf.toString())}';
    }

    final s = song!;
    final encodedTitle = Uri.encodeComponent(s.title);
    final encodedArtist = Uri.encodeComponent(s.artist);
    final encodedArtwork = Uri.encodeComponent(s.artworkUrl);
    return 'sine://track?id=${s.id}&title=$encodedTitle&artist=$encodedArtist&artwork=$encodedArtwork';
  }

  String get _itemTitle => playlist?.title ?? song?.title ?? 'Unknown';
  String get _itemSubtitle => playlist != null
      ? (playlist!.isInfiniteMix
          ? '${playlist!.songs.length}+ tracks • YouTube Mix (Infinite)'
          : '${playlist!.songs.length} tracks • Sine Playlist')
      : (song?.artist ?? 'Unknown Artist');
  String get _itemArtwork =>
      playlist != null
          ? (playlist!.coverUrl ?? (playlist!.songs.isNotEmpty ? playlist!.songs.first.artworkUrl : ''))
          : (song?.artworkUrl ?? '');
  String get _codeTag => playlist != null
      ? (playlist!.isInfiniteMix ? 'INFINITE MIX QR' : 'PLAYLIST QR')
      : 'SINE QR';

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final onAccent = EmberColors.onAccent(accent);
    final isOled = EmberTheme.isOled(context);
    final cardSurface = EmberColors.cardSurface(isOled);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.90,
      ),
      child: Container(
        padding: EdgeInsets.fromLTRB(24, 16, 24, 24 + MediaQuery.paddingOf(context).bottom),
        decoration: BoxDecoration(
          color: isOled ? EmberColors.pitchBlack : EmberColors.obsidianBase,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: EmberColors.outlineVariant.withValues(alpha: 0.45), width: 1.0),
        ),
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
          // Drag handle
          Container(
            width: 38,
            height: 4,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
              color: EmberColors.textMuted.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Spotify-style Card Container
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color.lerp(cardSurface, accent, 0.14) ?? cardSurface,
                  cardSurface,
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: accent.withValues(alpha: 0.35),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.15),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Album Art + Brand
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: _itemArtwork.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: _itemArtwork,
                              width: 56,
                              height: 56,
                              memCacheWidth: 150,
                              memCacheHeight: 150,
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) => Container(
                                width: 56,
                                height: 56,
                                color: EmberColors.elevatedSurface(isOled),
                                child: Icon(
                                  playlist != null ? Icons.queue_music_rounded : Icons.music_note_rounded,
                                  color: accent,
                                ),
                              ),
                            )
                          : Container(
                              width: 56,
                              height: 56,
                              color: EmberColors.elevatedSurface(isOled),
                              child: Icon(
                                playlist != null ? Icons.queue_music_rounded : Icons.music_note_rounded,
                                color: accent,
                              ),
                            ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _itemTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: EmberColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _itemSubtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: EmberColors.textSecondary,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: EmberColors.primaryBlue.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _codeTag,
                        style: TextStyle(
                          color: EmberColors.primaryBlueHi,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // QR Code Viewport
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.4),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: QrImageView(
                    data: _qrPayload,
                    version: QrVersions.auto,
                    size: 200,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: Color(0xFF0D1B2A),
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: Color(0xFF121212),
                    ),
                    errorStateBuilder: (context, error) => const SizedBox(
                      width: 200,
                      height: 200,
                      child: Center(
                        child: Text(
                          'QR too large — copy link below',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Color(0xFF121212), fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Clean Scanner Branding Info
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.qr_code_scanner_rounded, size: 15, color: accent),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        playlist != null
                            ? 'Scan with Sine Camera to import playlist'
                            : 'Scan with Sine Camera to play or save track',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: EmberColors.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Action Buttons
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    final toastHost = SineToast.capture(context);
                    Clipboard.setData(ClipboardData(text: _qrPayload));
                    Navigator.of(context).pop();
                    toastHost.show(
                      message: playlist != null
                          ? 'Sine playlist QR link copied to clipboard!'
                          : 'Sine track QR link copied to clipboard!',
                      backgroundColor: EmberColors.elevatedSurface(isOled),
                      duration: const Duration(seconds: 2),
                    );
                  },
                  icon: FaIcon(FontAwesomeIcons.copy, size: 14, color: accent),
                  label: const Text('Copy Link', style: TextStyle(color: EmberColors.textPrimary)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: EmberColors.outlineVariant),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.check_rounded, size: 18, color: onAccent),
                  label: Text('Done', style: TextStyle(color: onAccent, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: onAccent,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      ),
      ),
    );
  }
}
