import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../services/local_artwork_extractor.dart';
import '../theme/ember_theme.dart';

/// Unified 120 FPS artwork widget supporting:
/// - Remote HTTP/HTTPS URLs (`CachedNetworkImage` with disk/memory cache)
/// - Direct local image files (`file://`, POSIX `/...`, Windows `C:\...`)
/// - Local Library audio artwork descriptors (`sine-local-art://...` & `content://...`)
class SongArtwork extends StatefulWidget {
  final String artworkUrl;
  final double? width;
  final double? height;
  final int? memCacheWidth;
  final int? memCacheHeight;
  final BoxFit fit;
  final double borderRadius;
  final Widget? placeholder;
  final Widget? fallback;
  final Color? backgroundColor;
  final Color? fallbackIconColor;
  final double fallbackIconSize;

  const SongArtwork({
    super.key,
    required this.artworkUrl,
    this.width,
    this.height,
    this.memCacheWidth,
    this.memCacheHeight,
    this.fit = BoxFit.cover,
    this.borderRadius = 0,
    this.placeholder,
    this.fallback,
    this.backgroundColor,
    this.fallbackIconColor,
    this.fallbackIconSize = 18,
  });

  @override
  State<SongArtwork> createState() => _SongArtworkState();
}

class _SongArtworkState extends State<SongArtwork> {
  String? _resolvedLocalPath;
  bool _resolvingLocal = false;

  @override
  void initState() {
    super.initState();
    _syncOrResolveArtwork();
  }

  @override
  void didUpdateWidget(covariant SongArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artworkUrl != widget.artworkUrl) {
      _syncOrResolveArtwork();
    }
  }

  void _syncOrResolveArtwork() {
    final raw = widget.artworkUrl.trim();
    if (raw.isEmpty || LocalArtworkExtractor.isHttpUrl(raw)) {
      _resolvedLocalPath = null;
      _resolvingLocal = false;
      return;
    }

    final sync = LocalArtworkExtractor.lookupSync(raw);
    if (sync.hit) {
      _resolvedLocalPath = sync.path;
      _resolvingLocal = false;
      return;
    }

    _resolvedLocalPath = null;
    _resolvingLocal = true;
    final targetUrl = raw;
    LocalArtworkExtractor.resolveToLocalFilePath(targetUrl).then((path) {
      if (!mounted || widget.artworkUrl.trim() != targetUrl) return;
      setState(() {
        _resolvedLocalPath = path;
        _resolvingLocal = false;
      });
    });
  }

  Widget _buildFallback(BuildContext context) {
    if (widget.fallback != null) return widget.fallback!;
    final isOled = EmberTheme.isOled(context);
    final bg = widget.backgroundColor ?? EmberColors.cardSurface(isOled);
    final iconColor = widget.fallbackIconColor ?? EmberColors.textMuted;
    return Container(
      width: widget.width,
      height: widget.height,
      color: bg,
      child: Center(
        child: FaIcon(
          FontAwesomeIcons.music,
          size: widget.fallbackIconSize,
          color: iconColor,
        ),
      ),
    );
  }

  Widget _buildPlaceholder(BuildContext context) {
    if (widget.placeholder != null) return widget.placeholder!;
    final isOled = EmberTheme.isOled(context);
    final bg = widget.backgroundColor ?? EmberColors.cardSurface(isOled);
    return Container(
      width: widget.width,
      height: widget.height,
      color: bg,
    );
  }

  Widget _wrapClip(Widget child) {
    if (widget.borderRadius <= 0) return child;
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final raw = widget.artworkUrl.trim();
    if (raw.isEmpty) {
      return _wrapClip(_buildFallback(context));
    }

    if (LocalArtworkExtractor.isHttpUrl(raw)) {
      return _wrapClip(
        CachedNetworkImage(
          imageUrl: raw,
          httpHeaders: const {'User-Agent': 'SineMusicClient/1.5 (Android; GPL-3.0)'},
          width: widget.width,
          height: widget.height,
          memCacheWidth: widget.memCacheWidth,
          memCacheHeight: widget.memCacheHeight,
          fit: widget.fit,
          placeholder: (_, _) => _buildPlaceholder(context),
          errorWidget: (_, _, _) => _buildFallback(context),
        ),
      );
    }

    if (_resolvingLocal) {
      return _wrapClip(_buildPlaceholder(context));
    }

    final localPath = _resolvedLocalPath;
    if (localPath == null || localPath.isEmpty) {
      return _wrapClip(_buildFallback(context));
    }

    return _wrapClip(
      Image.file(
        File(localPath),
        width: widget.width,
        height: widget.height,
        cacheWidth: widget.memCacheWidth,
        cacheHeight: widget.memCacheHeight,
        fit: widget.fit,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _buildFallback(context),
      ),
    );
  }
}
