import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'native_storage_bridge.dart';

/// Extracts, caches, and resolves album artwork for Local Library audio files
/// (FLAC `METADATA_BLOCK_PICTURE`, MP3 ID3v2 `APIC`/`PIC`, M4A/ALAC `covr`,
/// Android MediaStore `loadThumbnail`/`albumart`, and sibling `cover.jpg`/`folder.jpg`).
class LocalArtworkExtractor {
  LocalArtworkExtractor._();

  static const String scheme = 'sine-local-art';
  static const int _maxMemEntries = 512;

  static final Map<String, String?> _memoryResolved = <String, String?>{};
  static final Map<String, Future<String?>> _inFlight = <String, Future<String?>>{};
  static Directory? _fallbackCacheDir;

  static const List<String> _folderCoverNames = <String>[
    'cover.jpg',
    'cover.jpeg',
    'cover.png',
    'folder.jpg',
    'folder.jpeg',
    'folder.png',
    'album.jpg',
    'album.png',
    'albumart.jpg',
    'front.jpg',
  ];

  /// Encodes a Scoped-Storage-safe local artwork descriptor URI for a local track.
  static String buildLocalArtUri({
    required String id,
    String? contentUri,
    String? filePath,
    int? albumId,
  }) {
    final safeHost = id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final params = <String, String>{};
    if (contentUri != null && contentUri.isNotEmpty) {
      params['uri'] = contentUri;
    }
    if (filePath != null && filePath.isNotEmpty) {
      params['path'] = filePath;
    }
    if (albumId != null && albumId > 0) {
      params['albumId'] = albumId.toString();
    }
    return Uri(
      scheme: scheme,
      host: safeHost.isEmpty ? 'track' : safeHost,
      queryParameters: params.isEmpty ? null : params,
    ).toString();
  }

  static bool isLocalArtworkScheme(String url) {
    final trimmed = url.trim();
    return trimmed.startsWith('$scheme://') || trimmed.startsWith('content://');
  }

  static bool isDirectLocalFile(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return false;
    return trimmed.startsWith('file://') ||
        trimmed.startsWith('/') ||
        RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(trimmed);
  }

  static bool isHttpUrl(String url) {
    final trimmed = url.trim();
    return trimmed.startsWith('http://') || trimmed.startsWith('https://');
  }

  static String toFilePath(String url) {
    final trimmed = url.trim();
    if (trimmed.startsWith('file://')) {
      try {
        return Uri.parse(trimmed).toFilePath(windows: Platform.isWindows);
      } catch (_) {
        var raw = Uri.decodeFull(trimmed.replaceFirst('file://', ''));
        if (Platform.isWindows && raw.startsWith('/') && raw.length > 2 && raw[2] == ':') {
          raw = raw.substring(1);
        }
        return raw;
      }
    }
    return trimmed;
  }

  /// Synchronous lookup: returns `(hit: true, path: ...)` if already resolved in memory
  /// or if [artworkUrl] is already a direct local file path.
  static ({bool hit, String? path}) lookupSync(String artworkUrl) {
    final trimmed = artworkUrl.trim();
    if (trimmed.isEmpty) return (hit: true, path: null);
    if (isDirectLocalFile(trimmed)) {
      return (hit: true, path: toFilePath(trimmed));
    }
    if (_memoryResolved.containsKey(trimmed)) {
      return (hit: true, path: _memoryResolved[trimmed]);
    }
    return (hit: false, path: null);
  }

  /// Clears in-memory and native negative artwork caches (e.g. when user taps Rescan).
  static Future<void> clearCache({bool full = false}) async {
    _memoryResolved.clear();
    _inFlight.clear();
    await NativeStorageBridge.clearLocalArtworkCache(full: full);
  }

  @visibleForTesting
  static void clearMemoryCacheForTest() {
    _memoryResolved.clear();
    _inFlight.clear();
  }

  static void _remember(String key, String? resolvedPath) {
    if (!_memoryResolved.containsKey(key) && _memoryResolved.length >= _maxMemEntries) {
      _memoryResolved.remove(_memoryResolved.keys.first);
    }
    _memoryResolved[key] = resolvedPath;
  }

  /// Resolves any local artwork descriptor (`sine-local-art://`, `content://`, `file://`, or raw path)
  /// to a concrete image file path on disk (or `null` if the audio file has no cover art).
  static Future<String?> resolveToLocalFilePath(String artworkUrl) {
    final trimmed = artworkUrl.trim();
    if (trimmed.isEmpty || isHttpUrl(trimmed)) return Future.value(null);
    if (isDirectLocalFile(trimmed)) {
      final path = toFilePath(trimmed);
      return Future.value(path);
    }
    if (_memoryResolved.containsKey(trimmed)) {
      return Future.value(_memoryResolved[trimmed]);
    }
    final existing = _inFlight[trimmed];
    if (existing != null) return existing;

    final future = _resolveInternal(trimmed).whenComplete(() {
      _inFlight.remove(trimmed);
    });
    _inFlight[trimmed] = future;
    return future;
  }

  static Future<String?> _resolveInternal(String trimmed) async {
    String id = 'track_${trimmed.hashCode.abs()}';
    String? contentUri;
    String? filePath;
    int? albumId;

    if (trimmed.startsWith('content://')) {
      contentUri = trimmed;
    } else if (trimmed.startsWith('$scheme://')) {
      try {
        final uri = Uri.parse(trimmed);
        if (uri.host.isNotEmpty) id = uri.host;
        contentUri = uri.queryParameters['uri'];
        filePath = uri.queryParameters['path'];
        final rawAlbum = uri.queryParameters['albumId'];
        if (rawAlbum != null) albumId = int.tryParse(rawAlbum);
      } catch (_) {}
    }

    // 1. Android Native MediaMetadataRetriever + MediaStore loadThumbnail + albumart bridge
    if (!kIsWeb && Platform.isAndroid) {
      final nativePath = await NativeStorageBridge.extractLocalArtwork(
        id: id,
        contentUri: contentUri,
        filePath: filePath,
        albumId: albumId,
      );
      if (nativePath != null && nativePath.isNotEmpty) {
        _remember(trimmed, nativePath);
        return nativePath;
      }
    }

    // 2. Pure-Dart fallback for direct files (FLAC METADATA_BLOCK_PICTURE, MP3 APIC, M4A/ALAC covr, folder art)
    if (filePath != null && filePath.isNotEmpty) {
      final dartExtracted = await extractAndCacheFromFile(File(filePath), cacheKey: id);
      if (dartExtracted != null && dartExtracted.isNotEmpty) {
        _remember(trimmed, dartExtracted);
        return dartExtracted;
      }
    }

    _remember(trimmed, null);
    return null;
  }

  static Future<Directory> _getCacheDirectory() async {
    if (_fallbackCacheDir != null && _fallbackCacheDir!.existsSync()) {
      return _fallbackCacheDir!;
    }
    try {
      final tmp = await getTemporaryDirectory();
      final dir = Directory('${tmp.path}${Platform.pathSeparator}local_artwork');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      _fallbackCacheDir = dir;
      return dir;
    } catch (_) {
      final dir = Directory(
        '${Directory.systemTemp.path}${Platform.pathSeparator}sine_local_artwork',
      );
      if (!dir.existsSync()) dir.createSync(recursive: true);
      _fallbackCacheDir = dir;
      return dir;
    }
  }

  /// Extracts embedded cover art or sibling folder cover for a direct [audioFile] and writes it to disk cache.
  static Future<String?> extractAndCacheFromFile(
    File audioFile, {
    String? cacheKey,
  }) async {
    try {
      if (!audioFile.existsSync()) return null;
      final dir = await _getCacheDirectory();
      final safeKey = (cacheKey ?? 'file_${audioFile.path.hashCode.abs()}')
          .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

      for (final ext in const ['.jpg', '.png']) {
        final existing = File('${dir.path}${Platform.pathSeparator}track_$safeKey$ext');
        if (existing.existsSync() && existing.lengthSync() > 32) {
          return existing.path;
        }
      }

      final bytes = extractEmbeddedPictureBytes(audioFile);
      if (bytes != null && bytes.length > 32) {
        final isPng = bytes.length >= 4 &&
            bytes[0] == 0x89 &&
            bytes[1] == 0x50 &&
            bytes[2] == 0x4E &&
            bytes[3] == 0x47;
        final ext = isPng ? '.png' : '.jpg';
        final outFile = File('${dir.path}${Platform.pathSeparator}track_$safeKey$ext');
        await outFile.writeAsBytes(bytes, flush: true);
        return outFile.path;
      }

      // Check sibling folder cover image (cover.jpg, folder.jpg, album.jpg, etc.)
      final parent = audioFile.parent;
      if (parent.existsSync()) {
        for (final name in _folderCoverNames) {
          final candidate = File('${parent.path}${Platform.pathSeparator}$name');
          if (candidate.existsSync() && candidate.lengthSync() > 64) {
            return candidate.path;
          }
        }
      }
    } catch (e) {
      debugPrint('[LocalArtworkExtractor] extractAndCacheFromFile error: $e');
    }
    return null;
  }

  /// Pure-Dart header-only embedded picture parser for FLAC, MP3 (ID3v2.2/2.3/2.4), and M4A/ALAC.
  /// Uses [RandomAccessFile] seeks so large 50+ MB lossless files are never loaded into memory.
  static Uint8List? extractEmbeddedPictureBytes(File file) {
    RandomAccessFile? raf;
    try {
      raf = file.openSync(mode: FileMode.read);
      final fileLen = raf.lengthSync();
      if (fileLen < 16) return null;

      final magic = raf.readSync(12);
      if (magic.length < 10) return null;

      // 1. FLAC ("fLaC") -> RFC 9639 METADATA_BLOCK_PICTURE (block type 6)
      if (magic[0] == 0x66 &&
          magic[1] == 0x4C &&
          magic[2] == 0x61 &&
          magic[3] == 0x43) {
        return _extractFlacPicture(raf, fileLen);
      }

      // 2. ID3v2 ("ID3") -> MP3 / FLAC-with-ID3 / AAC / WAV with ID3 header
      if (magic[0] == 0x49 && magic[1] == 0x44 && magic[2] == 0x33) {
        return _extractId3v2Picture(raf, fileLen, magic);
      }

      // 3. ISO BMFF / MP4 / M4A / ALAC ("ftyp" at bytes 4..7)
      if (magic.length >= 8 &&
          magic[4] == 0x66 &&
          magic[5] == 0x74 &&
          magic[6] == 0x79 &&
          magic[7] == 0x70) {
        return _extractMp4CovrPicture(raf, fileLen);
      }
    } catch (_) {
    } finally {
      try {
        raf?.closeSync();
      } catch (_) {}
    }
    return null;
  }

  static int _u32be(Uint8List b, int o) =>
      ((b[o] & 0xFF) << 24) |
      ((b[o + 1] & 0xFF) << 16) |
      ((b[o + 2] & 0xFF) << 8) |
      (b[o + 3] & 0xFF);

  static int _u24be(Uint8List b, int o) =>
      ((b[o] & 0xFF) << 16) | ((b[o + 1] & 0xFF) << 8) | (b[o + 2] & 0xFF);

  static int _syncsafe32(Uint8List b, int o) =>
      ((b[o] & 0x7F) << 21) |
      ((b[o + 1] & 0x7F) << 14) |
      ((b[o + 2] & 0x7F) << 7) |
      (b[o + 3] & 0x7F);

  static bool _looksLikeImage(Uint8List data, int offset) {
    if (offset < 0 || offset + 4 > data.length) return false;
    // JPEG: FF D8 FF
    if (data[offset] == 0xFF && data[offset + 1] == 0xD8 && data[offset + 2] == 0xFF) {
      return true;
    }
    // PNG: 89 50 4E 47
    if (data[offset] == 0x89 &&
        data[offset + 1] == 0x50 &&
        data[offset + 2] == 0x4E &&
        data[offset + 3] == 0x47) {
      return true;
    }
    // WebP: "RIFF"...."WEBP"
    if (offset + 12 <= data.length &&
        data[offset] == 0x52 &&
        data[offset + 1] == 0x49 &&
        data[offset + 2] == 0x46 &&
        data[offset + 3] == 0x46 &&
        data[offset + 8] == 0x57 &&
        data[offset + 9] == 0x45 &&
        data[offset + 10] == 0x42 &&
        data[offset + 11] == 0x50) {
      return true;
    }
    return false;
  }

  static int _scanForImageMagic(Uint8List data, int startOffset) {
    final limit = data.length - 4;
    for (int i = startOffset.clamp(0, limit); i <= limit; i++) {
      if (_looksLikeImage(data, i)) return i;
    }
    return -1;
  }

  static Uint8List? _extractFlacPicture(RandomAccessFile raf, int fileLen) {
    raf.setPositionSync(4);
    Uint8List? fallbackPic;
    int blocksRead = 0;

    while (raf.positionSync() + 4 <= fileLen && blocksRead < 64) {
      blocksRead++;
      final hdr = raf.readSync(4);
      if (hdr.length < 4) break;
      final isLast = (hdr[0] & 0x80) != 0;
      final blockType = hdr[0] & 0x7F;
      final blockLen = _u24be(hdr, 1);
      final nextPos = raf.positionSync() + blockLen;
      if (blockLen < 0 || nextPos > fileLen) break;

      if (blockType == 6 && blockLen >= 32 && blockLen <= 16 * 1024 * 1024) {
        final block = raf.readSync(blockLen);
        if (block.length == blockLen) {
          final picType = _u32be(block, 0);
          final mimeLen = _u32be(block, 4);
          var off = 8 + mimeLen;
          if (off + 4 <= block.length) {
            final descLen = _u32be(block, off);
            off += 4 + descLen + 16; // +16 skips width, height, depth, colors
            if (off + 4 <= block.length) {
              final dataLen = _u32be(block, off);
              off += 4;
              if (dataLen > 16 && off + dataLen <= block.length) {
                final picBytes = Uint8List.sublistView(block, off, off + dataLen);
                if (picType == 3) {
                  return Uint8List.fromList(picBytes);
                }
                fallbackPic ??= Uint8List.fromList(picBytes);
              }
            }
          }
        }
      }

      raf.setPositionSync(nextPos);
      if (isLast) break;
    }

    // If FLAC follows an embedded picture block or trails into audio without front-cover type 3
    return fallbackPic;
  }

  static Uint8List? _extractId3v2Picture(
    RandomAccessFile raf,
    int fileLen,
    Uint8List header12,
  ) {
    final verMajor = header12[3];
    final flags = header12[5];
    final tagSize = _syncsafe32(header12, 6);
    if (tagSize <= 0) return null;

    final readLen = tagSize.clamp(0, (fileLen - 10).clamp(0, 12 * 1024 * 1024));
    raf.setPositionSync(10);
    final buf = raf.readSync(readLen);
    if (buf.isEmpty) return null;

    int pos = 0;
    // Skip optional extended header
    if ((flags & 0x40) != 0 && buf.length >= 4) {
      final extSize = verMajor == 4 ? _syncsafe32(buf, 0) : _u32be(buf, 0);
      pos += verMajor == 4 ? extSize : (extSize + 4);
    }

    Uint8List? fallbackPic;

    if (verMajor == 2) {
      while (pos + 6 <= buf.length) {
        if (buf[pos] == 0) break;
        final id = String.fromCharCodes(buf.sublist(pos, pos + 3));
        final frameSize = _u24be(buf, pos + 3);
        pos += 6;
        if (frameSize <= 0 || pos + frameSize > buf.length) break;
        if (id == 'PIC' && frameSize > 12) {
          final frame = Uint8List.sublistView(buf, pos, pos + frameSize);
          final imgStart = _scanForImageMagic(frame, 5);
          if (imgStart >= 0) {
            final picType = frame[4];
            final extracted = Uint8List.fromList(frame.sublist(imgStart));
            if (picType == 3) return extracted;
            fallbackPic ??= extracted;
          }
        }
        pos += frameSize;
      }
      return fallbackPic;
    }

    while (pos + 10 <= buf.length) {
      if (buf[pos] == 0) break;
      final id = String.fromCharCodes(buf.sublist(pos, pos + 4));
      final frameSize = verMajor == 4 ? _syncsafe32(buf, pos + 4) : _u32be(buf, pos + 4);
      final flag1 = buf[pos + 9];
      pos += 10;
      if (frameSize <= 0 || pos + frameSize > buf.length) break;

      if (id == 'APIC' && frameSize > 14) {
        final frame = Uint8List.sublistView(buf, pos, pos + frameSize);
        int p = 0;
        // ID3v2.4 Data Length Indicator adds 4 syncsafe bytes before frame payload
        if (verMajor == 4 && (flag1 & 0x01) != 0 && frame.length > 4) {
          p += 4;
        }
        final encoding = frame[p];
        p++;
        // Null-terminated MIME type
        while (p < frame.length && frame[p] != 0) {
          p++;
        }
        p++; // skip 0x00
        int picType = 3;
        if (p < frame.length) {
          picType = frame[p];
          p++;
        }
        // Skip null-terminated description
        if (encoding == 1 || encoding == 2) {
          while (p + 1 < frame.length && !(frame[p] == 0 && frame[p + 1] == 0)) {
            p += 2;
          }
          p += 2;
        } else {
          while (p < frame.length && frame[p] != 0) {
            p++;
          }
          p++;
        }

        int imgOffset = -1;
        if (_looksLikeImage(frame, p)) {
          imgOffset = p;
        } else {
          imgOffset = _scanForImageMagic(frame, 1);
        }
        if (imgOffset >= 0 && imgOffset < frame.length) {
          final extracted = Uint8List.fromList(frame.sublist(imgOffset));
          if (picType == 3) return extracted;
          fallbackPic ??= extracted;
        }
      }
      pos += frameSize;
    }

    return fallbackPic;
  }

  static Uint8List? _extractMp4CovrPicture(RandomAccessFile raf, int fileLen) {
    return _walkMp4Boxes(raf, 0, fileLen, inCovr: false, depth: 0);
  }

  static Uint8List? _walkMp4Boxes(
    RandomAccessFile raf,
    int start,
    int end, {
    required bool inCovr,
    required int depth,
  }) {
    if (depth > 10) return null;
    int pos = start;
    while (pos + 8 <= end) {
      raf.setPositionSync(pos);
      final hdr = raf.readSync(8);
      if (hdr.length < 8) break;
      int boxSize = _u32be(hdr, 0);
      final boxType = String.fromCharCodes(hdr.sublist(4, 8));
      int headerLen = 8;

      if (boxSize == 1) {
        if (pos + 16 > end) break;
        final ext = raf.readSync(8);
        if (ext.length < 8) break;
        boxSize = (_u32be(ext, 0) * 4294967296) + _u32be(ext, 4);
        headerLen = 16;
      } else if (boxSize == 0) {
        boxSize = end - pos;
      }

      if (boxSize < headerLen || pos + boxSize > end) break;
      final payloadStart = pos + headerLen;
      final boxEnd = pos + boxSize;

      if (inCovr && boxType == 'data') {
        final payloadLen = boxEnd - (payloadStart + 8);
        if (payloadLen > 16 && payloadLen <= 16 * 1024 * 1024) {
          raf.setPositionSync(payloadStart + 8);
          final img = raf.readSync(payloadLen);
          if (_looksLikeImage(img, 0)) {
            return img;
          }
          final magicIdx = _scanForImageMagic(img, 0);
          if (magicIdx >= 0) {
            return Uint8List.fromList(img.sublist(magicIdx));
          }
        }
      } else if (boxType == 'moov' ||
          boxType == 'udta' ||
          boxType == 'ilst' ||
          boxType == 'covr') {
        final found = _walkMp4Boxes(
          raf,
          payloadStart,
          boxEnd,
          inCovr: inCovr || boxType == 'covr',
          depth: depth + 1,
        );
        if (found != null) return found;
      } else if (boxType == 'meta') {
        // ISO 14496-12 FullBox: 4-byte version/flags header before child boxes
        if (payloadStart + 4 < boxEnd) {
          final found = _walkMp4Boxes(
            raf,
            payloadStart + 4,
            boxEnd,
            inCovr: inCovr,
            depth: depth + 1,
          );
          if (found != null) return found;
        }
      }

      pos = boxEnd;
    }
    return null;
  }
}
