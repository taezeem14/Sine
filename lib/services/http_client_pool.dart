import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// Shared persistent HTTP connection pool for low-latency InnerTube,
/// streaming metadata, lyrics, and API calls.
///
/// Reusing keep-alive TLS sockets eliminates the ~150-300 ms DNS + TCP + TLS
/// handshake overhead on every track tap, search query, and mix batch.
class HttpClientPool {
  HttpClientPool._();

  static HttpClient? _ioHttpClient;
  static http.Client? _httpClient;
  static bool _prewarmScheduled = false;

  /// Persistent shared [http.Client] backed by a keep-alive `dart:io` pool.
  static http.Client get client {
    if (_httpClient != null) return _httpClient!;
    final raw = HttpClient()
      ..idleTimeout = const Duration(seconds: 60)
      ..connectionTimeout = const Duration(seconds: 8)
      ..maxConnectionsPerHost = 8
      ..autoUncompress = true;
    _ioHttpClient = raw;
    _httpClient = IOClient(raw);
    return _httpClient!;
  }

  /// Optional test seam for replacing or resetting the shared HTTP client.
  @visibleForTesting
  static void setClientForTest(http.Client? testClient) {
    if (_httpClient != null && testClient == null) {
      _httpClient!.close();
    }
    _httpClient = testClient;
    if (testClient == null) {
      _ioHttpClient = null;
      _prewarmScheduled = false;
    }
  }

  /// Pre-warms DNS + TCP + TLS 1.3 keep-alive sockets to YouTube InnerTube
  /// so the user's first track tap skips cold TLS handshake latency.
  static Future<void> prewarmYouTube() async {
    if (_prewarmScheduled) return;
    _prewarmScheduled = true;
    try {
      await Future.wait([
        client
            .head(
              Uri.parse('https://www.youtube.com/generate_204'),
              headers: const {
                'User-Agent': 'com.google.visionos.youtube/1.04(RealityDevice17,1; U; CPU visionOS 26_6_0 like Mac OS X; US)',
              },
            )
            .timeout(const Duration(seconds: 4)),
        client
            .head(
              Uri.parse('https://music.youtube.com/generate_204'),
              headers: const {
                'User-Agent':
                    'Mozilla/5.0 (Macintosh; Intel Mac OS X 14_6) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15',
              },
            )
            .timeout(const Duration(seconds: 4))
            .catchError((_) => http.Response('', 204)),
        client
            .head(
              Uri.parse('https://youtubei.googleapis.com/generate_204'),
              headers: const {
                'User-Agent': 'com.google.visionos.youtube/1.04(RealityDevice17,1; U; CPU visionOS 26_6_0 like Mac OS X; US)',
              },
            )
            .timeout(const Duration(seconds: 4))
            .catchError((_) => http.Response('', 204)),
      ]);
    } catch (_) {
      // Best-effort warmup; offline or blocked environments fail silently.
    }
  }

  /// Closes underlying sockets cleanly (used on shutdown/test teardown).
  static void close() {
    _httpClient?.close();
    _ioHttpClient?.close(force: true);
    _httpClient = null;
    _ioHttpClient = null;
    _prewarmScheduled = false;
  }
}
