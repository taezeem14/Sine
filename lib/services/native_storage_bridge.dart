import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'app_lock_service.dart';

class PickedJsonDocument {
  final String name;
  final String content;
  final String? uri;

  const PickedJsonDocument({
    required this.name,
    required this.content,
    this.uri,
  });
}

class SavedJsonDocumentResult {
  final bool saved;
  final bool cancelled;
  final String? name;
  final String? uri;

  const SavedJsonDocumentResult({
    required this.saved,
    this.cancelled = false,
    this.name,
    this.uri,
  });
}

/// Native Android Storage Access Framework (SAF) & MediaStore bridge.
/// Works across Android 8–15 under full Scoped Storage without requiring MANAGE_EXTERNAL_STORAGE.
class NativeStorageBridge {
  NativeStorageBridge._();

  static const MethodChannel _channel = MethodChannel('com.taezeem.spotify_newpipe/storage');

  /// Queries all audio files indexed by Android MediaStore across internal storage & SD cards.
  static Future<List<Map<String, dynamic>>> queryDeviceAudio() async {
    if (kIsWeb || !Platform.isAndroid) return const [];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('queryDeviceAudio');
      if (raw == null) return const [];
      return raw
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
    } catch (e) {
      debugPrint('[NativeStorageBridge] queryDeviceAudio error: $e');
      return const [];
    }
  }

  /// Extracts and disk-caches embedded/MediaStore/folder album artwork for a local track,
  /// returning the local cached JPEG file path (or null if the track has no artwork).
  static Future<String?> extractLocalArtwork({
    required String id,
    String? contentUri,
    String? filePath,
    int? albumId,
  }) async {
    if (kIsWeb || !Platform.isAndroid) return null;
    try {
      final res = await _channel.invokeMethod<String>(
        'extractLocalArtwork',
        {
          'id': id,
          if (contentUri != null && contentUri.isNotEmpty) 'contentUri': contentUri,
          if (filePath != null && filePath.isNotEmpty) 'filePath': filePath,
          if (albumId != null && albumId > 0) 'albumId': albumId,
        },
      );
      if (res == null || res.trim().isEmpty) return null;
      return res.trim();
    } catch (e) {
      debugPrint('[NativeStorageBridge] extractLocalArtwork error: $e');
      return null;
    }
  }

  /// Clears negative lookup markers (or the full local artwork disk cache when [full] is true).
  static Future<void> clearLocalArtworkCache({bool full = false}) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('clearLocalArtworkCache', {'full': full});
    } catch (_) {}
  }

  /// Opens Android's native system "Save As..." dialog (ACTION_CREATE_DOCUMENT) so the user
  /// can save a JSON playlist, backup, or settings file anywhere (Downloads, Drive, SD card).
  static Future<SavedJsonDocumentResult?> saveJsonViaSystemPicker({
    required String fileName,
    required String jsonContent,
  }) async {
    if (kIsWeb || !Platform.isAndroid) return null;
    AppLockService.suppressNextLifecycleLock();
    try {
      final res = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'saveDocumentJson',
        {
          'fileName': fileName,
          'content': jsonContent,
        },
      );
      if (res == null) return null;
      final map = Map<String, dynamic>.from(res);
      return SavedJsonDocumentResult(
        saved: map['saved'] == true,
        cancelled: map['cancelled'] == true,
        name: map['name']?.toString(),
        uri: map['uri']?.toString(),
      );
    } catch (e) {
      debugPrint('[NativeStorageBridge] saveJsonViaSystemPicker error: $e');
      return null;
    } finally {
      AppLockService.finishTransientSystemFlow();
    }
  }

  /// Opens Android's native system File Picker (ACTION_OPEN_DOCUMENT) so the user can pick
  /// any .json file from Downloads, WhatsApp, Telegram, Google Drive, or SD card.
  static Future<PickedJsonDocument?> pickJsonViaSystemPicker() async {
    if (kIsWeb || !Platform.isAndroid) return null;
    AppLockService.suppressNextLifecycleLock();
    try {
      final res = await _channel.invokeMethod<Map<dynamic, dynamic>>('pickDocumentJson');
      if (res == null) return null;
      final map = Map<String, dynamic>.from(res);
      final content = map['content']?.toString();
      if (content == null || content.trim().isEmpty) return null;
      return PickedJsonDocument(
        name: map['name']?.toString() ?? 'imported.json',
        content: content,
        uri: map['uri']?.toString(),
      );
    } catch (e) {
      debugPrint('[NativeStorageBridge] pickJsonViaSystemPicker error: $e');
      return null;
    } finally {
      AppLockService.finishTransientSystemFlow();
    }
  }

  /// Shares an exported JSON file via Android's native Share Sheet (WhatsApp, Telegram, Quick Share, etc.).
  static Future<bool> shareFile(
    File file, {
    String title = 'Share Sine JSON',
    String mimeType = 'application/json',
  }) async {
    if (kIsWeb || !Platform.isAndroid) return false;
    AppLockService.suppressNextLifecycleLock();
    try {
      final ok = await _channel.invokeMethod<bool>(
        'shareFile',
        {
          'filePath': file.path,
          'title': title,
          'mimeType': mimeType,
        },
      );
      return ok == true;
    } catch (e) {
      debugPrint('[NativeStorageBridge] shareFile error: $e');
      return false;
    } finally {
      AppLockService.finishTransientSystemFlow();
    }
  }

  /// Publishes a downloaded audio/video file to Android MediaStore (Music/Sine-Music or Movies/Sine-Videos)
  /// so downloads appear in public collections on Android 10-15 without MANAGE_EXTERNAL_STORAGE.
  static Future<String?> saveMediaToPublicCollection({
    required String filePath,
    required String fileName,
    required String mimeType,
    required bool isVideo,
  }) async {
    if (kIsWeb || !Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>(
        'saveMediaToPublicCollection',
        {
          'filePath': filePath,
          'fileName': fileName,
          'mimeType': mimeType,
          'isVideo': isVideo,
        },
      );
    } catch (e) {
      debugPrint('[NativeStorageBridge] saveMediaToPublicCollection error: $e');
      return null;
    }
  }

  /// Indexes a newly written public media file into Android MediaStore.
  static Future<void> scanMediaFile(String filePath, String mimeType) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>(
        'scanMediaFile',
        {
          'filePath': filePath,
          'mimeType': mimeType,
        },
      );
    } catch (_) {}
  }
}
