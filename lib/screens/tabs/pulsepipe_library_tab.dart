import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../../models/song.dart';
import '../../models/playlist.dart';
import '../../providers/player_provider.dart';
import '../../services/local_music_service.dart';
import '../../services/lossless_stream_service.dart';
import '../../services/storage_service.dart';
import '../../theme/ember_theme.dart';
import '../playlist_detail_sheet.dart';
import '../track_options_sheet.dart';
import '../settings_screen.dart';
import '../../widgets/sine_qr_code_sheet.dart';
import '../../widgets/sine_toast.dart';
import '../../widgets/aesthetic_playlist_cover.dart';
import '../../widgets/song_artwork.dart';
import '../../widgets/text_controller_builder.dart';

typedef SineLibraryTab = PulsePipeLibraryTab;

class PulsePipeLibraryTab extends StatefulWidget {
  const PulsePipeLibraryTab({super.key});

  @override
  State<PulsePipeLibraryTab> createState() => _PulsePipeLibraryTabState();
}

class _PulsePipeLibraryTabState extends State<PulsePipeLibraryTab> {
  String _selectedFilter = 'All'; // 'All', 'Playlists', 'Liked Songs', 'Downloads', 'Device', 'History'
  String _downloadSubTab = 'Songs'; // 'Songs' or 'Videos'

  final List<String> _filters = const [
    'All',
    'Playlists',
    'Liked Songs',
    'Downloads',
    'Device',
    'History',
  ];

  void _showCreatePlaylistDialog(BuildContext context, PlayerProvider player) {
    final accent = Theme.of(context).colorScheme.primary;
    final onAccent = EmberColors.onAccent(accent);
    final isOled = EmberTheme.isOled(context);
    showDialog(
      context: context,
      builder: (ctx) => TextControllerBuilder(
        builder: (dialogCtx, controller) => AlertDialog(
          backgroundColor: EmberColors.dialogSurface(isOled),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: EmberColors.outlineVariant),
          ),
          title: const Text(
            'Create playlist',
            style: TextStyle(color: EmberColors.textPrimary, fontWeight: FontWeight.bold),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            style: const TextStyle(color: EmberColors.textPrimary),
            decoration: InputDecoration(
              hintText: 'Playlist name',
              hintStyle: const TextStyle(color: EmberColors.textMuted),
              filled: true,
              fillColor: EmberColors.elevatedSurface(isOled),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: accent, width: 1.5),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel', style: TextStyle(color: EmberColors.textMuted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: onAccent,
                shape: const StadiumBorder(),
              ),
              onPressed: () {
                final name = controller.text.trim();
                if (name.isNotEmpty) {
                  player.createPlaylist(name);
                  Navigator.pop(dialogCtx);
                }
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  void _showDirectStreamUrlDialog(BuildContext context, PlayerProvider player) {
    final accent = Theme.of(context).colorScheme.primary;
    final onAccent = EmberColors.onAccent(accent);
    final isOled = EmberTheme.isOled(context);
    final toastHost = SineToast.capture(context);
    showDialog(
      context: context,
      builder: (ctx) => TextControllerBuilder(
        builder: (dialogCtx, controller) => AlertDialog(
          backgroundColor: EmberColors.dialogSurface(isOled),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: EmberColors.outlineVariant),
          ),
          title: Row(
            children: [
              FaIcon(FontAwesomeIcons.waveSquare, size: 16, color: accent),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Play Direct Stream URL',
                  style: TextStyle(color: EmberColors.textPrimary, fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste a direct .flac, .alac, .wav, .aiff, or lossless HTTP(S) stream URL:',
                style: TextStyle(color: EmberColors.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                style: const TextStyle(color: EmberColors.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'https://example.com/track.flac',
                  hintStyle: const TextStyle(color: EmberColors.textMuted, fontSize: 12),
                  filled: true,
                  fillColor: EmberColors.elevatedSurface(isOled),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: accent, width: 1.5),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel', style: TextStyle(color: EmberColors.textMuted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: onAccent,
                shape: const StadiumBorder(),
              ),
              onPressed: () async {
                final url = controller.text.trim();
                if (url.isEmpty) return;
                Navigator.pop(dialogCtx);
                final res = await player.importMediaUrl(url);
                toastHost.show(
                  message: res ?? 'Unsupported stream URL',
                  isError: res == null,
                );
              },
              child: const Text('Stream'),
            ),
          ],
        ),
      ),
    );
  }

  void _showImportUrlDialog(BuildContext context, PlayerProvider player) {
    final accent = Theme.of(context).colorScheme.primary;
    final onAccent = EmberColors.onAccent(accent);
    final isOled = EmberTheme.isOled(context);
    final toastHost = SineToast.capture(context);
    showDialog(
      context: context,
      builder: (ctx) => TextControllerBuilder(
        builder: (dialogCtx, controller) => AlertDialog(
          backgroundColor: EmberColors.dialogSurface(isOled),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: EmberColors.outlineVariant),
          ),
          title: Row(
            children: [
              FaIcon(FontAwesomeIcons.link, size: 18, color: accent),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Import Link',
                  style: TextStyle(color: EmberColors.textPrimary, fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste any YouTube, Spotify, or Apple Music link:',
                style: TextStyle(color: EmberColors.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                style: const TextStyle(color: EmberColors.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Spotify / Apple Music / YouTube URL',
                  hintStyle: const TextStyle(color: EmberColors.textMuted, fontSize: 12),
                  filled: true,
                  fillColor: EmberColors.elevatedSurface(isOled),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: accent, width: 1.5),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel', style: TextStyle(color: EmberColors.textMuted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: onAccent,
                shape: const StadiumBorder(),
              ),
              onPressed: () async {
                final url = controller.text.trim();
                if (url.isNotEmpty) {
                  Navigator.pop(dialogCtx);
                  final isExternal = url.contains('spotify.com') || url.contains('music.apple.com');
                  toastHost.show(
                    message: isExternal ? 'Importing playlist & matching tracks...' : 'Importing stream metadata...',
                    backgroundColor: EmberColors.elevatedSurface(isOled),
                    duration: const Duration(seconds: 2),
                  );
                  if (isExternal) {
                    final res = await player.importExternalPlaylist(url);
                    if (context.mounted) {
                      toastHost.show(
                        message: res.error != null
                            ? 'Import error: ${res.error}'
                            : 'Imported "${res.title}" (${res.resolvedSongs.length} tracks resolved)',
                        isError: res.error != null,
                        backgroundColor: res.error != null ? EmberColors.error : EmberColors.elevatedSurface(isOled),
                      );
                    }
                  } else {
                    final res = await player.importMediaUrl(url);
                    if (context.mounted) {
                      toastHost.show(
                        message: res ?? 'Import complete',
                        backgroundColor: EmberColors.elevatedSurface(isOled),
                      );
                    }
                  }
                }
              },
              child: const Text('Import'),
            ),
          ],
        ),
      ),
    );
  }

  void _showImportPlaylistJsonDialog(BuildContext context, PlayerProvider player) {
    bool isImporting = false;
    bool isScanning = true;
    bool scanStarted = false;
    List<File> localJsonFiles = [];
    final toastHost = SineToast.capture(context);

    showDialog(
      context: context,
      builder: (dCtx) => TextControllerBuilder(
        builder: (controllerCtx, controller) => StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
          if (isScanning && !scanStarted) {
            scanStarted = true;
            player.getAvailableBackupFiles().then((files) {
              if (dCtx.mounted) {
                setDialogState(() {
                  localJsonFiles = files;
                  isScanning = false;
                });
              }
            }).catchError((_) {
              if (dCtx.mounted) {
                setDialogState(() {
                  localJsonFiles = [];
                  isScanning = false;
                });
              }
            });
          }

          final accent = Theme.of(context).colorScheme.primary;
          final onAccent = EmberColors.onAccent(accent);
          final isOled = EmberTheme.isOled(context);
          final dialogBg = EmberColors.dialogSurface(isOled);

          return AlertDialog(
            backgroundColor: dialogBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: EmberColors.outlineVariant),
            ),
            title: Row(
              children: [
                FaIcon(FontAwesomeIcons.fileImport, size: 18, color: accent),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Import Playlist / Backup',
                    style: TextStyle(color: EmberColors.textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Import any Sine Playlist (.json), Library Backup, or NewPipe playlist export from your device or clipboard:',
                      style: TextStyle(color: EmberColors.textSecondary, fontSize: 12.5, height: 1.4),
                    ),
                    if (Platform.isAndroid) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: onAccent,
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.folder_open_rounded, size: 18),
                          label: const Text(
                            'Pick .json File from Device',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                          onPressed: isImporting
                              ? null
                              : () async {
                                  setDialogState(() => isImporting = true);
                                  final nav = Navigator.of(dCtx);
                                  final pickedRes = await player.pickAndImportJsonFile(merge: true);
                                  if (dCtx.mounted) {
                                    setDialogState(() => isImporting = false);
                                  }
                                  if (pickedRes.cancelled) return;
                                  if (dCtx.mounted) nav.pop();
                                  toastHost.show(
                                    message: pickedRes.message,
                                    isError: !pickedRes.ok,
                                    backgroundColor: pickedRes.ok ? EmberColors.elevatedSurface(isOled) : EmberColors.error,
                                  );
                                },
                        ),
                      ),
                    ],
                    if (!isScanning && localJsonFiles.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        'RECENT EXPORTED FILES',
                        style: TextStyle(
                          color: EmberColors.electricBlueHi,
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 140),
                        child: Material(
                          color: EmberColors.surfaceDark,
                          borderRadius: BorderRadius.circular(10),
                          clipBehavior: Clip.antiAlias,
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: localJsonFiles.length,
                            separatorBuilder: (_, _) => Divider(color: EmberColors.outlineVariant.withValues(alpha: 0.2), height: 1),
                            itemBuilder: (_, idx) {
                              final f = localJsonFiles[idx];
                              final name = f.path.split(Platform.pathSeparator).last;
                              final fType = StorageService.classifyBackupFile(f);
                              return ListTile(
                                dense: true,
                                visualDensity: VisualDensity.compact,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                                leading: FaIcon(FontAwesomeIcons.fileCode, size: 14, color: EmberColors.electricBlue),
                                title: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: EmberColors.textPrimary, fontSize: 12),
                                ),
                                subtitle: Text(fType, style: const TextStyle(color: EmberColors.textMuted, fontSize: 10)),
                                trailing: TextButton(
                                  onPressed: isImporting
                                      ? null
                                      : () async {
                                          setDialogState(() => isImporting = true);
                                          final nav = Navigator.of(dCtx);
                                          try {
                                            final rawContent = await f.readAsString();
                                            final pl = await player.importPlaylistFromJson(rawContent);
                                            if (pl != null) {
                                              if (dCtx.mounted) nav.pop();
                                              toastHost.show(
                                                message: 'Imported "${pl.title}" (${pl.songs.length} tracks)!',
                                                backgroundColor: EmberColors.elevatedSurface(isOled),
                                              );
                                              return;
                                            }
                                            final res = await player.importLibraryBackupFromFile(f, merge: true);
                                            if (dCtx.mounted) nav.pop();
                                            toastHost.show(
                                              message: res != null
                                                  ? 'Restored ${res.playlistsCount} playlist(s) & ${res.favoritesCount} favorite(s)!'
                                                  : 'Could not parse JSON file.',
                                              isError: res == null,
                                              backgroundColor: res != null ? EmberColors.elevatedSurface(isOled) : EmberColors.error,
                                            );
                                          } catch (_) {
                                            if (dCtx.mounted) setDialogState(() => isImporting = false);
                                          }
                                        },
                                  child: const Text('Import', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'OR PASTE JSON TEXT',
                          style: TextStyle(color: EmberColors.textSecondary, fontSize: 10.5, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.paste_rounded, size: 14),
                          label: const Text('Paste Clipboard', style: TextStyle(fontSize: 11)),
                          onPressed: () async {
                            final data = await Clipboard.getData(Clipboard.kTextPlain);
                            if (data?.text != null && dCtx.mounted) {
                              setDialogState(() {
                                controller.text = data!.text!;
                              });
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: controller,
                      maxLines: 4,
                      style: const TextStyle(color: EmberColors.textPrimary, fontSize: 11.5, fontFamily: 'monospace'),
                      decoration: InputDecoration(
                        hintText: 'Paste {"format": "SINE_PLAYLIST", ...} or SINE_BACKUP',
                        hintStyle: const TextStyle(color: EmberColors.textMuted, fontSize: 11),
                        filled: true,
                        fillColor: EmberColors.surfaceDark,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dCtx).pop(),
                child: const Text('Cancel', style: TextStyle(color: EmberColors.textMuted)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: onAccent,
                  shape: const StadiumBorder(),
                ),
                onPressed: isImporting
                    ? null
                    : () async {
                        final raw = controller.text.trim();
                        if (raw.isEmpty) return;
                        setDialogState(() => isImporting = true);

                        // Try single playlist / NewPipe / backup import
                        final pl = await player.importPlaylistFromJson(raw);
                        if (pl != null) {
                          if (dCtx.mounted) {
                            Navigator.of(dCtx).pop();
                          }
                          toastHost.show(
                            message: 'Imported playlist "${pl.title}" (${pl.songs.length} tracks)!',
                            backgroundColor: EmberColors.elevatedSurface(isOled),
                          );
                          return;
                        }

                        final backupRes = await player.importLibraryBackup(raw, merge: true);
                        if (dCtx.mounted) {
                          Navigator.of(dCtx).pop();
                        }
                        if (backupRes != null) {
                          toastHost.show(
                            message: 'Restored ${backupRes.playlistsCount} playlists, ${backupRes.favoritesCount} favorites!',
                            backgroundColor: EmberColors.elevatedSurface(isOled),
                          );
                        } else {
                          final settingsRes = await player.importSettingsFromJson(raw);
                          if (settingsRes) {
                            toastHost.show(
                              message: 'Restored settings successfully!',
                              backgroundColor: EmberColors.elevatedSurface(isOled),
                            );
                          } else {
                            toastHost.show(
                              message: 'Invalid JSON. Please verify the playlist/backup format.',
                              isError: true,
                            );
                          }
                        }
                      },
                child: Text(isImporting ? 'Importing...' : 'Import Text'),
              ),
            ],
          );
          },
        ),
      ),
    );
  }

  void _showAddMenu(BuildContext context, PlayerProvider player) {
    final accent = Theme.of(context).colorScheme.primary;
    final isOled = EmberTheme.isOled(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: EmberColors.dialogSurface(isOled),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: EmberColors.outline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: FaIcon(FontAwesomeIcons.circlePlus, color: accent),
              title: const Text('Create Playlist', style: TextStyle(color: EmberColors.textPrimary)),
              onTap: () {
                Navigator.pop(ctx);
                _showCreatePlaylistDialog(context, player);
              },
            ),
            ListTile(
              leading: FaIcon(FontAwesomeIcons.link, color: accent),
              title: const Text('Import YouTube Link', style: TextStyle(color: EmberColors.textPrimary)),
              onTap: () {
                Navigator.pop(ctx);
                _showImportUrlDialog(context, player);
              },
            ),
            ListTile(
              leading: FaIcon(FontAwesomeIcons.waveSquare, color: accent),
              title: const Text('Play Direct Stream URL (FLAC / ALAC)', style: TextStyle(color: EmberColors.textPrimary)),
              onTap: () {
                Navigator.pop(ctx);
                _showDirectStreamUrlDialog(context, player);
              },
            ),
            ListTile(
              leading: FaIcon(FontAwesomeIcons.fileImport, color: accent),
              title: const Text('Import Playlist / Backup from JSON', style: TextStyle(color: EmberColors.textPrimary)),
              onTap: () {
                Navigator.pop(ctx);
                _showImportPlaylistJsonDialog(context, player);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openLikedSongs(BuildContext context, PlayerProvider player) {
    final pl = Playlist(
      id: 'liked_songs',
      title: 'Liked Songs',
      description: 'Your favorite tracks',
      songs: player.favorites,
      createdAt: DateTime.now(),
    );
    PlaylistDetailSheet.show(context, pl);
  }

  @override
  Widget build(BuildContext context) {
    context.select<PlayerProvider, int>((p) => p.favorites.length);
    context.select<PlayerProvider, int>(
      (p) => Object.hash(p.downloads.length, Object.hashAll(p.downloads.map((s) => s.id))),
    );
    context.select<PlayerProvider, int>((p) => p.downloadedVideos.length);
    context.select<PlayerProvider, int>(
      (p) => Object.hash(
        p.playlists.length,
        Object.hashAll(p.playlists.map((pl) => Object.hash(pl.id, pl.title, pl.coverUrl, pl.songs.length))),
      ),
    );
    context.select<PlayerProvider, (int, String?)>(
      (p) => (p.history.length, p.history.isNotEmpty ? p.history.first.id : null),
    );
    context.select<PlayerProvider, (int, bool)>((p) => (p.deviceSongs.length, p.isScanningDevice));
    context.select<PlayerProvider, (String?, bool)>((p) => (p.currentSong?.id, p.isPlaying));
    final isOled = context.select<PlayerProvider, bool>((p) => p.isOledBlack);
    final player = context.read<PlayerProvider>();

    return Scaffold(
      backgroundColor: isOled ? EmberColors.pitchBlack : EmberColors.obsidianBase,
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          cacheExtent: 800,
          physics: const BouncingScrollPhysics(),
          slivers: [
            // 1. Header: "Your Library" + Add Button + Settings
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                child: Row(
                  children: [
                    const Text(
                      'Your Library',
                      style: TextStyle(
                        color: EmberColors.textPrimary,
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.8,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: FaIcon(FontAwesomeIcons.plus, size: 20, color: EmberColors.textPrimary),
                      tooltip: 'Add Playlist or Import Link',
                      onPressed: () => _showAddMenu(context, player),
                    ),
                    IconButton(
                      icon: FaIcon(FontAwesomeIcons.gear, size: 19, color: EmberColors.textSecondary),
                      tooltip: 'Settings & Info',
                      onPressed: () => SettingsScreen.show(context),
                    ),
                  ],
                ),
              ),
            ),

            // 2. Filter Pills
            SliverToBoxAdapter(
              child: SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _filters.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final filter = _filters[index];
                    final isSelected = _selectedFilter == filter;
                    final accent = Theme.of(context).colorScheme.primary;
                    final isOled = EmberTheme.isOled(context);

                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          _selectedFilter = filter;
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                        decoration: BoxDecoration(
                          color: isSelected ? accent : EmberColors.cardSurface(isOled),
                          borderRadius: BorderRadius.circular(9999),
                          border: Border.all(
                            color: isSelected
                                ? accent
                                : EmberColors.outlineVariant,
                            width: 1,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            filter,
                            style: TextStyle(
                              color: isSelected ? EmberColors.onAccent(accent) : EmberColors.textPrimary,
                              fontSize: 13,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 16)),

            // 3. Pinned "Liked Songs" Row (shown when filter is All or Liked Songs)
            if (_selectedFilter == 'All' || _selectedFilter == 'Liked Songs')
              SliverToBoxAdapter(
                child: Builder(
                  builder: (context) {
                    final accent = Theme.of(context).colorScheme.primary;
                    return _LibraryRowItem(
                      iconGradient: [
                        Color.lerp(accent, Colors.black, 0.35) ?? accent,
                        accent,
                      ],
                      iconColor: EmberColors.onAccent(accent),
                      icon: FontAwesomeIcons.solidHeart,
                      title: 'Liked Songs',
                      subtitle: 'Playlist • ${player.favorites.length} songs',
                      isPinned: true,
                      onTap: () => _openLikedSongs(context, player),
                    );
                  },
                ),
              ),

            // 4. "Downloaded Songs" Row (shown when filter is All)
            if (_selectedFilter == 'All')
              SliverToBoxAdapter(
                child: Builder(
                  builder: (context) {
                    final accent = Theme.of(context).colorScheme.primary;
                    final surface = EmberColors.cardSurface(EmberTheme.isOled(context));
                    return _LibraryRowItem(
                      iconGradient: [
                        surface,
                        Color.lerp(surface, accent, 0.22) ?? surface,
                      ],
                      iconColor: accent,
                      icon: FontAwesomeIcons.circleArrowDown,
                      title: 'Downloaded Songs',
                      subtitle: 'Offline Storage • ${player.downloads.length} songs',
                      isPinned: false,
                      onTap: () {
                        setState(() {
                          _selectedFilter = 'Downloads';
                          _downloadSubTab = 'Songs';
                        });
                      },
                    );
                  },
                ),
              ),

            // 4B. "Downloaded Videos" Row (shown when filter is All)
            if (_selectedFilter == 'All')
              SliverToBoxAdapter(
                child: Builder(
                  builder: (context) {
                    final accent = Theme.of(context).colorScheme.primary;
                    final surface = EmberColors.cardSurface(EmberTheme.isOled(context));
                    return _LibraryRowItem(
                      iconGradient: [
                        surface,
                        Color.lerp(surface, accent, 0.22) ?? surface,
                      ],
                      iconColor: accent,
                      icon: FontAwesomeIcons.video,
                      title: 'Downloaded Videos',
                      subtitle: 'MP4 Gallery • ${player.downloadedVideos.length} videos',
                      isPinned: false,
                      onTap: () {
                        setState(() {
                          _selectedFilter = 'Downloads';
                          _downloadSubTab = 'Videos';
                        });
                      },
                    );
                  },
                ),
              ),

            // 4D. "Device Audio Files" Row (shown when filter is All)
            if (_selectedFilter == 'All')
              SliverToBoxAdapter(
                child: Builder(
                  builder: (context) {
                    final accent = Theme.of(context).colorScheme.primary;
                    final surface = EmberColors.cardSurface(EmberTheme.isOled(context));
                    return _LibraryRowItem(
                      iconGradient: [
                        surface,
                        Color.lerp(surface, accent, 0.22) ?? surface,
                      ],
                      iconColor: accent,
                      icon: FontAwesomeIcons.folderOpen,
                      title: 'Device Audio Files',
                      subtitle: 'Local Storage • ${player.deviceSongs.length} local files',
                      isPinned: false,
                      onTap: () {
                        setState(() {
                          _selectedFilter = 'Device';
                        });
                        if (player.deviceSongs.isEmpty) {
                          player.scanDeviceMusic();
                        }
                      },
                    );
                  },
                ),
              ),

            // 4C. Downloads Section (Audio & Video Sub-Tabs)
            if (_selectedFilter == 'Downloads') ...[
              SliverToBoxAdapter(
                child: Builder(
                  builder: (context) {
                    final accent = Theme.of(context).colorScheme.primary;
                    final onAccent = EmberColors.onAccent(accent);
                    final isOled = EmberTheme.isOled(context);
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: EmberColors.cardSurface(isOled),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: EmberColors.outlineVariant.withValues(alpha: 0.45),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _downloadSubTab = 'Songs');
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  decoration: BoxDecoration(
                                    color: _downloadSubTab == 'Songs' ? accent : Colors.transparent,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.music_note_rounded,
                                        size: 15,
                                        color: _downloadSubTab == 'Songs' ? onAccent : EmberColors.textSecondary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Audio (${player.downloads.length})',
                                        style: TextStyle(
                                          color: _downloadSubTab == 'Songs' ? onAccent : EmberColors.textSecondary,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _downloadSubTab = 'Videos');
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  decoration: BoxDecoration(
                                    color: _downloadSubTab == 'Videos' ? accent : Colors.transparent,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.play_circle_fill_rounded,
                                        size: 15,
                                        color: _downloadSubTab == 'Videos' ? onAccent : EmberColors.textSecondary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Videos (${player.downloadedVideos.length})',
                                        style: TextStyle(
                                          color: _downloadSubTab == 'Videos' ? onAccent : EmberColors.textSecondary,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),

              if (_downloadSubTab == 'Songs') ...[
                if (player.downloads.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Row(
                        children: [
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: EmberColors.primaryBlue,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            ),
                            onPressed: () {
                              final pl = Playlist(
                                id: 'downloaded_songs',
                                title: 'Downloaded Songs',
                                songs: player.downloads,
                                createdAt: DateTime.now(),
                              );
                              player.playPlaylist(pl, startIndex: 0);
                            },
                            icon: const Icon(Icons.play_arrow_rounded, size: 18),
                            label: const Text('Play All', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: EmberColors.textPrimary,
                              side: BorderSide(color: EmberColors.outlineVariant.withValues(alpha: 0.6)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            ),
                            onPressed: () {
                              final pl = Playlist(
                                id: 'downloaded_songs',
                                title: 'Downloaded Songs',
                                songs: player.downloads,
                                createdAt: DateTime.now(),
                              );
                              player.playPlaylist(pl, startIndex: 0, shuffle: true);
                            },
                            icon: const FaIcon(FontAwesomeIcons.shuffle, size: 13),
                            label: const Text('Shuffle', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final song = player.downloads[index];
                        final isCurrent = player.currentSong?.id == song.id;
                        return Dismissible(
                          key: ValueKey('dl_song_${song.id}'),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 20),
                            color: const Color(0xFFD32F2F),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.delete_forever_rounded, color: Colors.white, size: 22),
                                SizedBox(width: 6),
                                Text(
                                  'Delete',
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                          onDismissed: (_) async {
                            HapticFeedback.mediumImpact();
                            final toastHost = SineToast.capture(context);
                            final deletedSong = song;
                            await player.deleteDownload(song.id);
                            toastHost.show(
                              message: 'Removed "${deletedSong.title}" from downloads',
                              backgroundColor: EmberColors.surfaceContainerHigh,
                              actionLabel: 'UNDO',
                              onAction: () {
                                player.restoreDownloadedSong(deletedSong);
                              },
                            );
                          },
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: SongArtwork(
                                artworkUrl: song.artworkUrl,
                                width: 48,
                                height: 48,
                                memCacheWidth: 150,
                                memCacheHeight: 150,
                                fit: BoxFit.cover,
                                fallback: Container(
                                  width: 48,
                                  height: 48,
                                  color: EmberColors.surfaceContainerHigh,
                                  child: Icon(Icons.music_note_rounded, color: EmberColors.primaryBlue),
                                ),
                              ),
                            ),
                            title: Text(
                              song.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isCurrent ? EmberColors.primaryBlue : EmberColors.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Text(
                              '${song.artist} • Offline Audio',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: EmberColors.textMuted, fontSize: 12),
                            ),
                            trailing: IconButton(
                              icon: FaIcon(FontAwesomeIcons.ellipsisVertical, size: 14, color: EmberColors.textMuted),
                              onPressed: () => TrackOptionsSheet.show(context, song),
                            ),
                            onTap: () {
                              final pl = Playlist(
                                id: 'downloaded_songs',
                                title: 'Downloaded Songs',
                                songs: player.downloads,
                                createdAt: DateTime.now(),
                              );
                              player.playPlaylist(pl, startIndex: index);
                            },
                          ),
                        );
                      },
                      childCount: player.downloads.length,
                    ),
                  ),
                ] else
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FaIcon(FontAwesomeIcons.circleArrowDown, size: 42, color: EmberColors.textMuted),
                            SizedBox(height: 12),
                            Text(
                              'No downloaded songs yet',
                              style: TextStyle(color: EmberColors.textPrimary, fontSize: 17, fontWeight: FontWeight.bold),
                            ),
                            SizedBox(height: 6),
                            Text(
                              'Tap the three dots on any song and select "Download Audio" to listen offline without internet.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: EmberColors.textMuted, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ] else ...[
                // Videos Sub-Tab
                if (player.downloadedVideos.isNotEmpty) ...[
                  SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final video = player.downloadedVideos[index];
                        return Dismissible(
                          key: ValueKey('dl_vid_${video.id}'),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 20),
                            color: const Color(0xFFD32F2F),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.delete_forever_rounded, color: Colors.white, size: 22),
                                SizedBox(width: 6),
                                Text(
                                  'Delete',
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                          onDismissed: (_) async {
                            HapticFeedback.mediumImpact();
                            final toastHost = SineToast.capture(context);
                            final deletedVideo = video;
                            await player.deleteDownloadedVideo(video.id);
                            toastHost.show(
                              message: 'Deleted video "${deletedVideo.title}"',
                              backgroundColor: EmberColors.surfaceContainerHigh,
                            );
                          },
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                            leading: Stack(
                              alignment: Alignment.center,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: SongArtwork(
                                    artworkUrl: video.artworkUrl,
                                    width: 54,
                                    height: 54,
                                    memCacheWidth: 150,
                                    memCacheHeight: 150,
                                    fit: BoxFit.cover,
                                    fallback: Container(
                                      width: 54,
                                      height: 54,
                                      color: EmberColors.surfaceContainerHigh,
                                      child: Icon(Icons.videocam_rounded, color: EmberColors.primaryBlue),
                                    ),
                                  ),
                                ),
                                Container(
                                  width: 22,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 15),
                                ),
                              ],
                            ),
                            title: Text(
                              video.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: EmberColors.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Text(
                              '${video.artist} • ${video.sizeFormatted} • MP4',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: EmberColors.textMuted, fontSize: 12),
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.open_in_new_rounded, size: 18, color: EmberColors.textMuted),
                              tooltip: 'Open in Video Player',
                              onPressed: () => player.openDownloadedVideo(video.filePath),
                            ),
                            onTap: () async {
                              final ok = await player.openDownloadedVideo(video.filePath);
                              if (!ok && context.mounted) {
                                SineToast.show(
                                  context,
                                  message: 'Could not open video file in external player',
                                );
                              }
                            },
                          ),
                        );
                      },
                      childCount: player.downloadedVideos.length,
                    ),
                  ),
                ] else
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FaIcon(FontAwesomeIcons.video, size: 42, color: EmberColors.textMuted),
                            SizedBox(height: 12),
                            Text(
                              'No downloaded videos yet',
                              style: TextStyle(color: EmberColors.textPrimary, fontSize: 17, fontWeight: FontWeight.bold),
                            ),
                            SizedBox(height: 6),
                            Text(
                              'Tap the three dots on any song and select "Download Video" to save MP4 videos for offline playback in your gallery.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: EmberColors.textMuted, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ],

            // 5. Custom Playlists (shown when filter is All or Playlists)
            if (_selectedFilter == 'All' || _selectedFilter == 'Playlists') ...[
              if (player.playlists.isEmpty && _selectedFilter == 'Playlists')
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FaIcon(FontAwesomeIcons.music, size: 42, color: EmberColors.textMuted),
                        const SizedBox(height: 12),
                        const Text(
                          'No playlists yet',
                          style: TextStyle(color: EmberColors.textPrimary, fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Tap + to create your first playlist.',
                          style: TextStyle(color: EmberColors.textMuted, fontSize: 13),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: EmberColors.electricBlue,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                          ),
                          onPressed: () => _showCreatePlaylistDialog(context, player),
                          icon: const FaIcon(FontAwesomeIcons.plus, size: 14),
                          label: const Text('Create Playlist'),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                if (player.playlists.isNotEmpty && _selectedFilter == 'All')
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(16, 20, 16, 8),
                      child: Text(
                        'Playlists',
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
                      final pl = player.playlists[index];
                      return Dismissible(
                        key: ValueKey('playlist_${pl.id}'),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          color: const Color(0xFFD32F2F),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.delete_forever_rounded, color: Colors.white, size: 22),
                              SizedBox(width: 6),
                              Text(
                                'Delete',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        onDismissed: (_) {
                          HapticFeedback.mediumImpact();
                          final deletedPl = pl;
                          player.deletePlaylist(pl.id);
                          if (!context.mounted) return;
                          SineToast.show(
                            context,
                            message: 'Deleted playlist "${deletedPl.title}"',
                            backgroundColor: EmberColors.surfaceContainerHigh,
                          );
                        },
                        child: _PlaylistRowItem(
                          playlist: pl,
                          onTap: () => PlaylistDetailSheet.show(context, pl),
                          onOptions: () {
                            final outerCtx = context;
                            final accent = Theme.of(context).colorScheme.primary;
                            final isOled = EmberTheme.isOled(context);
                            // Options to share, delete or manage
                            showModalBottomSheet(
                              context: context,
                              backgroundColor: EmberColors.dialogSurface(isOled),
                              shape: const RoundedRectangleBorder(
                                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                              ),
                              builder: (ctx) => SafeArea(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      margin: const EdgeInsets.only(top: 10, bottom: 8),
                                      width: 36,
                                      height: 4,
                                      decoration: BoxDecoration(
                                        color: EmberColors.outline,
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                    ListTile(
                                      leading: FaIcon(FontAwesomeIcons.fileExport, color: accent),
                                      title: const Text('Export / Share Playlist (.json)', style: TextStyle(color: EmberColors.textPrimary)),
                                      subtitle: const Text('Save via SAF picker, share file, or copy JSON', style: TextStyle(color: EmberColors.textSecondary, fontSize: 12)),
                                      onTap: () {
                                        Navigator.pop(ctx);
                                        PlaylistDetailSheet.showExportDialog(outerCtx, player, pl);
                                      },
                                    ),
                                    ListTile(
                                      leading: FaIcon(FontAwesomeIcons.qrcode, color: accent),
                                      title: const Text('Share Playlist QR Code', style: TextStyle(color: EmberColors.textPrimary)),
                                      onTap: () {
                                        Navigator.pop(ctx);
                                        SineQrCodeSheet.showForPlaylist(outerCtx, pl);
                                      },
                                    ),
                                    ListTile(
                                      leading: const FaIcon(FontAwesomeIcons.trashCan, color: EmberColors.error),
                                      title: const Text('Delete Playlist', style: TextStyle(color: EmberColors.error)),
                                      onTap: () {
                                        Navigator.pop(ctx);
                                        showDialog(
                                          context: outerCtx,
                                          builder: (dCtx) => AlertDialog(
                                            backgroundColor: EmberColors.dialogSurface(isOled),
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(20),
                                              side: const BorderSide(color: EmberColors.outlineVariant),
                                            ),
                                            title: const Text('Delete Playlist?', style: TextStyle(color: EmberColors.textPrimary)),
                                            content: Text(
                                              'Remove "${pl.title}" from your library? This cannot be undone.',
                                              style: const TextStyle(color: EmberColors.textSecondary, fontSize: 13.5),
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () => Navigator.pop(dCtx),
                                                child: const Text('Cancel', style: TextStyle(color: EmberColors.textMuted)),
                                              ),
                                              ElevatedButton(
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: EmberColors.error,
                                                  foregroundColor: Colors.white,
                                                  shape: const StadiumBorder(),
                                                ),
                                                onPressed: () {
                                                  Navigator.pop(dCtx);
                                                  player.deletePlaylist(pl.id);
                                                },
                                                child: const Text('Delete'),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      );
                    },
                    childCount: player.playlists.length,
                  ),
                ),
              ],
            ],

            // 5B. Device Music Section (Feature 9: Local Device Music Scanner)
            if (_selectedFilter == 'Device') ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Device Files (${player.deviceSongs.length})',
                        style: const TextStyle(
                          color: EmberColors.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Theme.of(context).colorScheme.primary,
                          foregroundColor: EmberColors.onAccent(Theme.of(context).colorScheme.primary),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          shape: const StadiumBorder(),
                        ),
                        icon: player.isScanningDevice
                            ? SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: EmberColors.onAccent(Theme.of(context).colorScheme.primary),
                                ),
                              )
                            : const Icon(Icons.refresh_rounded, size: 16),
                        label: Text(player.isScanningDevice ? 'Scanning...' : 'Rescan'),
                        onPressed: player.isScanningDevice ? null : () => player.scanDeviceMusic(),
                      ),
                    ],
                  ),
                ),
              ),
              if (player.deviceSongs.isEmpty && !player.isScanningDevice)
                SliverToBoxAdapter(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const FaIcon(FontAwesomeIcons.music, size: 42, color: EmberColors.textMuted),
                        const SizedBox(height: 12),
                        const Text(
                          'No local device audio files indexed yet',
                          style: TextStyle(color: EmberColors.textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Tap below to scan device folders for MP3, FLAC, and audio tracks',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: EmberColors.textMuted, fontSize: 12),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Theme.of(context).colorScheme.primary,
                            foregroundColor: EmberColors.onAccent(Theme.of(context).colorScheme.primary),
                          ),
                          onPressed: () => player.scanDeviceMusic(),
                          child: const Text('Scan Device Storage'),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Row(
                      children: [
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Theme.of(context).colorScheme.primary,
                            foregroundColor: EmberColors.onAccent(Theme.of(context).colorScheme.primary),
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          ),
                          onPressed: () {
                            player.playCategoryTracks(
                              player.deviceSongs,
                              startIndex: 0,
                              playingFrom: 'Device Storage',
                            );
                          },
                          icon: const Icon(Icons.play_arrow_rounded, size: 18),
                          label: const Text('Play All', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: EmberColors.textPrimary,
                            side: BorderSide(color: EmberColors.outlineVariant.withValues(alpha: 0.6)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          ),
                          onPressed: () {
                            final shuffled = List<Song>.from(player.deviceSongs)..shuffle();
                            player.playCategoryTracks(
                              shuffled,
                              startIndex: 0,
                              playingFrom: 'Device Storage (Shuffle)',
                            );
                          },
                          icon: const FaIcon(FontAwesomeIcons.shuffle, size: 13),
                          label: const Text('Shuffle', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final song = player.deviceSongs[index];
                        final isCurrent = player.currentSong?.id == song.id;
                        final spec = LosslessStreamService.describeSongCodec(song);
                        final accent = Theme.of(context).colorScheme.primary;
                        final isOled = EmberTheme.isOled(context);
                        return RepaintBoundary(
                          key: ValueKey(song.id),
                          child: ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: SizedBox(
                                width: 46,
                                height: 46,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    SongArtwork(
                                      artworkUrl: song.artworkUrl,
                                      width: 46,
                                      height: 46,
                                      memCacheWidth: 150,
                                      memCacheHeight: 150,
                                      fit: BoxFit.cover,
                                      backgroundColor: EmberColors.cardSurface(isOled),
                                      fallback: Container(
                                        color: EmberColors.cardSurface(isOled),
                                        child: Center(
                                          child: Icon(
                                            Icons.audio_file_rounded,
                                            color: isCurrent ? accent : EmberColors.textMuted,
                                            size: 20,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (isCurrent && player.isPlaying)
                                      Container(
                                        color: Colors.black.withValues(alpha: 0.48),
                                        child: Center(
                                          child: Icon(Icons.equalizer_rounded, color: accent, size: 20),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                              title: Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isCurrent ? accent : EmberColors.textPrimary,
                                  fontWeight: isCurrent ? FontWeight.bold : FontWeight.w500,
                                ),
                              ),
                              subtitle: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      '${song.artist} • ${LocalMusicService.formatDuration(song.duration)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: EmberColors.textMuted, fontSize: 11),
                                    ),
                                  ),
                                  if (spec.codec.isNotEmpty) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: spec.isLossless
                                            ? accent.withValues(alpha: 0.14)
                                            : EmberColors.surfaceContainerHigh,
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(
                                          color: spec.isLossless
                                              ? accent.withValues(alpha: 0.35)
                                              : EmberColors.outlineVariant.withValues(alpha: 0.5),
                                          width: 0.7,
                                        ),
                                      ),
                                      child: Text(
                                        spec.codec,
                                        style: TextStyle(
                                          color: spec.isLossless ? accent : EmberColors.textMuted,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.4,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              trailing: IconButton(
                                icon: const FaIcon(FontAwesomeIcons.ellipsisVertical, size: 15, color: EmberColors.textMuted),
                                onPressed: () => TrackOptionsSheet.show(context, song),
                              ),
                            onTap: () {
                              player.playCategoryTracks(
                                player.deviceSongs,
                                startIndex: index,
                                targetSong: song,
                                playingFrom: 'Device Storage',
                              );
                            },
                          ),
                        );
                      },
                      childCount: player.deviceSongs.length,
                    ),
                  ),
                ),
              ],
            ],

            // 6. History Section (shown when filter is All or History)
            if (_selectedFilter == 'All' || _selectedFilter == 'History') ...[
              if (player.history.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Recently Played',
                          style: TextStyle(
                            color: EmberColors.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        // Clear option in History as requested by the user
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: EmberColors.textMuted,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          ),
                          onPressed: () {
                            showDialog(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                backgroundColor: EmberColors.charcoalCard,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                title: Text('Clear History', style: TextStyle(color: EmberColors.textPrimary)),
                                content: const Text(
                                  'Are you sure you want to clear your listening history?',
                                  style: TextStyle(color: EmberColors.textSecondary),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: Text('Cancel', style: TextStyle(color: EmberColors.textMuted)),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      player.clearHistory();
                                      Navigator.pop(ctx);
                                    },
                                    child: const Text('Clear', style: TextStyle(color: Colors.redAccent)),
                                  ),
                                ],
                              ),
                            );
                          },
                          icon: const FaIcon(FontAwesomeIcons.trashCan, size: 12),
                          label: const Text('Clear', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.zero,
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final song = player.history[index];
                        final isCurrent = player.currentSong?.id == song.id;

                        // Width of song in history is identical to queue and search
                        return InkWell(
                          onTap: () {
                            player.playCategoryTracks(List<Song>.from(player.history), startIndex: index, targetSong: song, playingFrom: 'Listening History');
                          },
                          splashColor: EmberColors.electricBlue.withValues(alpha: 0.15),
                          highlightColor: EmberColors.charcoalCard,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: SongArtwork(
                                    artworkUrl: song.artworkUrl,
                                    width: 48,
                                    height: 48,
                                    memCacheWidth: 150,
                                    memCacheHeight: 150,
                                    fit: BoxFit.cover,
                                    placeholder: Container(
                                      width: 48,
                                      height: 48,
                                      color: EmberColors.charcoalCard,
                                    ),
                                    fallback: Container(
                                      width: 48,
                                      height: 48,
                                      color: EmberColors.charcoalCard,
                                      child: const Center(
                                        child: FaIcon(FontAwesomeIcons.music, size: 16, color: EmberColors.textMuted),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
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
                                          color: isCurrent ? EmberColors.electricBlue : EmberColors.textPrimary,
                                          fontSize: 14.5,
                                          fontWeight: isCurrent ? FontWeight.bold : FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        song.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: EmberColors.textSecondary,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: FaIcon(FontAwesomeIcons.ellipsisVertical, size: 14, color: EmberColors.textMuted),
                                  onPressed: () => TrackOptionsSheet.show(context, song),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                      childCount: player.history.length,
                    ),
                  ),
                ),
              ] else if (_selectedFilter == 'History')
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FaIcon(FontAwesomeIcons.clockRotateLeft, size: 40, color: EmberColors.textMuted),
                        SizedBox(height: 12),
                        Text('No history yet', style: TextStyle(color: EmberColors.textPrimary, fontSize: 16, fontWeight: FontWeight.bold)),
                        SizedBox(height: 6),
                        Text('Songs you play will appear here.', style: TextStyle(color: EmberColors.textMuted, fontSize: 13)),
                      ],
                    ),
                  ),
                ),
            ],

            SliverToBoxAdapter(
              child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 160),
            ),
          ],
        ),
      ),
    );
  }
}

class _LibraryRowItem extends StatelessWidget {
  final List<Color> iconGradient;
  final Color iconColor;
  final FaIconData icon;
  final String title;
  final String subtitle;
  final bool isPinned;
  final VoidCallback onTap;

  const _LibraryRowItem({
    required this.iconGradient,
    this.iconColor = Colors.white,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isPinned,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final isOled = EmberTheme.isOled(context);
    return InkWell(
      onTap: onTap,
      splashColor: accent.withValues(alpha: 0.15),
      highlightColor: EmberColors.cardSurface(isOled),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: iconGradient,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: FaIcon(icon, color: iconColor, size: 22),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: EmberColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if (isPinned) ...[
                        FaIcon(FontAwesomeIcons.thumbtack, size: 10, color: accent),
                        const SizedBox(width: 5),
                      ],
                      Expanded(
                        child: Text(
                          subtitle,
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
            const FaIcon(FontAwesomeIcons.chevronRight, size: 12, color: EmberColors.textMuted),
          ],
        ),
      ),
    );
  }
}

class _PlaylistRowItem extends StatelessWidget {
  final Playlist playlist;
  final VoidCallback onTap;
  final VoidCallback onOptions;

  const _PlaylistRowItem({
    required this.playlist,
    required this.onTap,
    required this.onOptions,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      splashColor: EmberColors.electricBlue.withValues(alpha: 0.15),
      highlightColor: EmberColors.charcoalCard,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            AestheticPlaylistCover(
              coverUrl: playlist.coverUrl,
              size: 54,
              borderRadius: 8,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          playlist.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: EmberColors.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (playlist.isInfiniteMix) ...[
                        const SizedBox(width: 6),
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
                                Icons.all_inclusive_rounded,
                                size: 10,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                'MIX',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    playlist.isInfiniteMix
                        ? 'YouTube Mix • ${playlist.songs.length}+ songs • Infinite'
                        : 'Playlist • ${playlist.songs.length} songs',
                    style: TextStyle(
                      color: playlist.isInfiniteMix
                          ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.9)
                          : EmberColors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: FaIcon(FontAwesomeIcons.ellipsisVertical, size: 14, color: EmberColors.textMuted),
              onPressed: onOptions,
            ),
          ],
        ),
      ),
    );
  }
}
