import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import '../models/song.dart';
import 'stream_resolver_service.dart';
import 'sponsorblock_service.dart';
import 'youtube_importer_service.dart';
import 'piped_service.dart';
import 'local_artwork_extractor.dart';
import 'log_service.dart';
import 'widget_service.dart';


Future<AudioHandler> initAudioHandler() async {
  try {
    return await AudioService.init(
      builder: () => SineAudioHandler(),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.taezeem.sine.channel.audio',
        androidNotificationChannelName: 'Sine Playback',
        androidNotificationOngoing: false,
        androidStopForegroundOnPause: true,
        androidNotificationIcon: 'mipmap/ic_launcher',
      ),
    ).timeout(
      const Duration(seconds: 4),
      onTimeout: () {
        debugPrint('AudioService.init timeout -> using fallback local SineAudioHandler');
        return SineAudioHandler();
      },
    );
  } catch (e, st) {
    debugPrint('AudioService.init error: $e\n$st -> using fallback local SineAudioHandler');
    return SineAudioHandler();
  }
}

typedef EmberAudioHandler = SineAudioHandler;

class SineAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  static const Map<String, List<double>> _spotifyPresetMap = {
    // Genre Classics & Master Presets
    'dance': [4.5, 3.0, -1.0, 0.0, 3.0, 4.0],
    'deep': [5.5, 3.5, 1.5, -1.0, -2.5, -4.0],
    'electronic': [4.5, 2.5, 0.0, -1.0, 2.0, 4.5],
    'flat': [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
    'hip-hop': [5.5, 4.0, 1.0, 1.0, 3.0, 3.0],
    'jazz': [3.0, 2.0, -1.0, 1.0, 2.0, 3.0],
    'latin': [4.0, 2.0, 0.0, 0.0, 3.0, 4.0],
    'loudness': [6.0, 3.0, -1.0, 0.0, 2.0, 5.0],
    'lounge': [2.0, 3.0, 1.0, -1.0, 0.0, -1.5],
    'piano': [1.0, 2.0, 3.0, 2.0, 3.0, 2.0],
    'pop': [3.0, 2.0, 2.0, 3.0, 2.0, 2.0],
    'r&b': [5.5, 4.0, 1.0, 2.0, 3.0, 2.0],
    'rock': [5.0, 3.0, -1.0, 1.0, 3.0, 4.0],
    'small speakers': [-3.0, 2.0, 4.0, 3.0, 3.0, 2.0],
    'spoken word': [-4.0, -1.0, 3.0, 4.0, 2.0, -2.0],
    'treble booster': [-1.0, 0.0, 0.0, 2.0, 4.0, 6.0],
    'treble reducer': [0.0, 0.0, 0.0, -1.0, -3.0, -5.0],
    'vocal booster': [-2.0, 0.0, 3.0, 4.0, 2.0, -1.0],
    'bass boost': [6.0, 4.0, 1.5, 0.0, 0.0, 0.0],
    'lo-fi': [-1.0, 2.0, 3.0, 1.0, -2.0, -4.0],
    'warm tape': [2.0, 1.0, 0.0, 0.0, -1.0, -2.0],
    'vocal air': [0.0, 0.5, 1.0, 2.0, 2.5, 2.0],
    'acoustic': [1.0, 0.5, 0.5, 0.5, 1.2, 1.0],
    'club': [5.0, 3.5, -0.5, 1.5, 3.5, 4.5],
    'bass reducer': [-5.0, -3.0, -1.0, 0.0, 0.0, 0.0],
  };

  final AndroidEqualizer _equalizer = AndroidEqualizer();
  final AndroidLoudnessEnhancer _loudnessEnhancer = AndroidLoudnessEnhancer();
  late final AudioPlayer _player;

  Song? _currentSong;
  int _playRequestId = 0;
  String? _activeStreamUrl;
  String? get activeStreamUrl => _activeStreamUrl;
  bool _isSwappingStream = false;
  bool get isSwappingStream => _isSwappingStream;
  int _swapRequestId = 0;
  AsyncCallback? _onSkipNext;
  AsyncCallback? _onSkipPrevious;
  AsyncCallback? _onCompleted;
  ValueChanged<Song>? _onPlaybackFailed;
  VoidCallback? _onStopped;
  bool _isStopping = false;
  bool _stopOnTaskRemoved = false;

  bool get stopOnTaskRemoved => _stopOnTaskRemoved;

  void setStopOnTaskRemoved(bool enabled) {
    _stopOnTaskRemoved = enabled;
  }

  bool get hasActiveBackgroundPlayback =>
      _player.playing ||
      playbackState.value.playing ||
      _isReconnecting ||
      _isSwappingStream ||
      (_currentTrackActive &&
          (playbackState.value.processingState == AudioProcessingState.loading ||
              playbackState.value.processingState == AudioProcessingState.buffering));

  @visibleForTesting
  void simulateActivePlaybackForTest(Song song, {bool playing = true}) {
    _currentSong = song;
    _currentTrackActive = playing;
    _activeStreamUrl = song.streamUrl;
    mediaItem.add(
      MediaItem(
        id: song.id,
        album: 'Sine',
        title: song.title,
        artist: song.artist,
        duration: song.duration,
      ),
    );
    playbackState.add(
      playbackState.value.copyWith(
        playing: playing,
        processingState: playing ? AudioProcessingState.ready : AudioProcessingState.idle,
      ),
    );
  }

  /// Guard to prevent ProcessingState.completed from firing _onCompleted
  /// multiple times or prematurely during loading/transitioning
  bool _completionHandled = true;
  bool _currentTrackActive = false;
  bool _wasPlayingBeforeInterrupt = false;
  double _preDuckVolume = 1.0;
  bool _isDucked = false;

  bool _eqEnabled = false;
  double _bassBoost = 0.0;
  double _vocalBoost = 0.0;
  String _currentPreset = 'Flat';
  String? _isolationDspMode;
  static const MethodChannel _dspChannel = MethodChannel('com.taezeem.spotify_newpipe/dsp');
  final Map<int, double> _userCustomBandGains = {0: 0.0, 1: 0.0, 2: 0.0, 3: 0.0, 4: 0.0, 5: 0.0};
  final Map<int, double> _appliedHardwareBandGains = {};

  double get vocalBoost => _vocalBoost;

  int _lastEqSyncedPlayRequestId = -1;
  bool _isSyncingDsp = false;
  bool _pendingDspSync = false;
  bool _pendingForceRebind = false;
  Completer<void>? _activeSyncCompleter;

  void setCustomBandGains(Map<int, double> gains) {
    _userCustomBandGains.addAll(gains);
  }

  Map<int, double> get userCustomBandGains => Map.unmodifiable(_userCustomBandGains);

  bool _clippingProtectionEnabled = true;
  double _masterVolume = 1.0;
  double _headroomAttenuation = 1.0;
  bool get clippingProtectionEnabled => _clippingProtectionEnabled;
  double get headroomAttenuation => _headroomAttenuation;

  List<SponsorSegment> _activeSponsorSegments = [];
  final Set<String> _skippedSegmentKeys = {};
  bool _isSkippingSponsor = false;

  /// Clean Android ExoPlayer streaming headers for GoogleVideo CDN
  /// Never send web CORS headers (Origin/Referer/Sec-Fetch-*) on Android streams,
  /// nor hardcoded Range headers (Range: bytes=0-) which conflict with ExoPlayer's internal chunker.
  static const Map<String, String> _youtubeHeaders = {
    'User-Agent': 'com.google.android.youtube/20.10.38 (Linux; U; Android 11)',
    'Accept': '*/*',
  };

  static const Map<String, String> _proxyHeaders = {
    'User-Agent': 'Sine/1.0 (Android ExoPlayer)',
    'Accept': '*/*',
  };

  static Map<String, String>? _headersForPlaybackUrl(String url, bool isYouTubeStream) {
    final matched = YouTubeImporterService.headersForStreamUrl(url);
    if (matched != null) {
      return matched.isEmpty ? null : matched;
    }
    final uri = Uri.tryParse(url);
    final clientParam = uri?.queryParameters['c']?.toUpperCase();
    if (clientParam == 'VISIONOS' || clientParam == 'ANDROID_KIDS' || clientParam == 'ANDROID_VR') {
      return null;
    }
    return isYouTubeStream ? _youtubeHeaders : null;
  }

  Duration _lastKnownPosition = Duration.zero;
  bool _isReconnecting = false;
  int _consecutiveReconnectAttempts = 0;
  static const int _maxReconnectAttempts = 3;

  static String _resolveFilePath(String uriOrPath) {
    if (uriOrPath.startsWith('file://')) {
      try {
        return Uri.parse(uriOrPath).toFilePath(windows: Platform.isWindows);
      } catch (_) {
        var raw = Uri.decodeFull(uriOrPath.replaceFirst('file://', ''));
        if (Platform.isWindows && raw.startsWith('/') && raw.length > 2 && raw[2] == ':') {
          raw = raw.substring(1);
        }
        return raw;
      }
    }
    return uriOrPath;
  }


  SineAudioHandler() {
    _player = AudioPlayer(
      handleInterruptions: false,
      audioLoadConfiguration: const AudioLoadConfiguration(
        androidLoadControl: AndroidLoadControl(
          minBufferDuration: Duration(seconds: 15),
          maxBufferDuration: Duration(seconds: 45),
          bufferForPlaybackDuration: Duration(milliseconds: 750),
          bufferForPlaybackAfterRebufferDuration: Duration(milliseconds: 1800),
          backBufferDuration: Duration(seconds: 10),
        ),
        darwinLoadControl: DarwinLoadControl(
          automaticallyWaitsToMinimizeStalling: false,
          preferredForwardBufferDuration: Duration(seconds: 2),
        ),
      ),
      audioPipeline: AudioPipeline(
        androidAudioEffects: [
          _equalizer,
          _loudnessEnhancer,
        ],
      ),
      androidAudioOffloadPreferences: const AndroidAudioOffloadPreferences(
        audioOffloadMode: AndroidAudioOffloadMode.disabled,
      ),
    );
    _initAudioStreams();
    _initAudioSession();
  }

  /// Starts ExoPlayer playback without awaiting the track-end Future returned by
  /// just_audio's AudioPlayer.play() (which only resolves when paused/completed).
  void _triggerPlayNonBlocking() {
    unawaited(
      _player.play().catchError((Object e) {
        debugPrint('[AudioHandler] Non-blocking play() error: $e');
      }),
    );
  }

  Future<void> _initAudioSession() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());

      session.becomingNoisyEventStream.listen((_) {
        debugPrint('Audio output became noisy (headphones unplugged). Auto-pausing...');
        pause();
      });

      session.interruptionEventStream.listen((event) {
        if (event.begin) {
          _wasPlayingBeforeInterrupt = _player.playing;
          switch (event.type) {
            case AudioInterruptionType.duck:
              if (!_isDucked) {
                _preDuckVolume = _player.volume;
                _isDucked = true;
              }
              _player.setVolume((_preDuckVolume * 0.35).clamp(0.01, 1.0));
              break;
            case AudioInterruptionType.pause:
            case AudioInterruptionType.unknown:
              pause();
              break;
          }
        } else {
          switch (event.type) {
            case AudioInterruptionType.duck:
              _isDucked = false;
              _updateHeadroomGain();
              break;
            case AudioInterruptionType.pause:
              if (_wasPlayingBeforeInterrupt) play();
              break;
            case AudioInterruptionType.unknown:
              break;
          }
        }
      });
    } catch (e) {
      debugPrint('AudioSession initialization error: $e');
    }
  }

  AudioPlayer get player => _player;
  Song? get currentSong => _currentSong;
  AndroidEqualizer get equalizer => _equalizer;
  AndroidLoudnessEnhancer get loudnessEnhancer => _loudnessEnhancer;

  void setNavigationCallbacks({
    AsyncCallback? onSkipNext,
    AsyncCallback? onSkipPrevious,
    AsyncCallback? onCompleted,
    ValueChanged<Song>? onPlaybackFailed,
    VoidCallback? onStopped,
  }) {
    _onSkipNext = onSkipNext;
    _onSkipPrevious = onSkipPrevious;
    _onCompleted = onCompleted;
    _onPlaybackFailed = onPlaybackFailed;
    _onStopped = onStopped;
  }

  void _initAudioStreams() {
    // Broadcast playback state changes
    _player.playbackEventStream.listen(
      (PlaybackEvent event) {
        if (_isSwappingStream) {
          // Suppress intermediate idle/Duration.zero events from ExoPlayer during seamless swap
          return;
        }

        final playing = _player.playing;
        final currentProcessing = playbackState.value.processingState;
        final exProcessing = _player.processingState;

        AudioProcessingState mappedState;
        if (exProcessing == ProcessingState.idle && currentProcessing == AudioProcessingState.loading && _currentSong != null) {
          mappedState = AudioProcessingState.loading;
        } else {
          mappedState = const {
            ProcessingState.idle: AudioProcessingState.idle,
            ProcessingState.loading: AudioProcessingState.loading,
            ProcessingState.buffering: AudioProcessingState.buffering,
            ProcessingState.ready: AudioProcessingState.ready,
            ProcessingState.completed: AudioProcessingState.completed,
          }[exProcessing] ?? AudioProcessingState.idle;
        }

        playbackState.add(
          playbackState.value.copyWith(
            controls: [
              MediaControl.skipToPrevious,
              if (playing) MediaControl.pause else MediaControl.play,
              MediaControl.stop,
              MediaControl.skipToNext,
            ],
            systemActions: const {
              MediaAction.seek,
              MediaAction.seekForward,
              MediaAction.seekBackward,
            },
            androidCompactActionIndices: const [0, 1, 3],
            processingState: mappedState,
            playing: playing,
            updatePosition: _player.position,
            bufferedPosition: _player.bufferedPosition,
            speed: _player.speed,
            queueIndex: event.currentIndex,
          ),
        );
        _syncWidget();
      },
      onError: (Object e, StackTrace st) {
        LogService.w('AudioHandler', 'playbackEventStream error: $e');
        if (_currentTrackActive && _currentSong != null && !_isReconnecting && !_isSwappingStream) {
          _handleMidStreamNetworkDrop();
        }
      },
    );

    // just_audio 0.10.x delivers native ExoPlayer errors on errorStream
    _player.errorStream.listen(
      (PlayerException e) {
        LogService.w('AudioHandler', 'errorStream error (${e.code}): ${e.message}');
        if (_currentTrackActive && _currentSong != null && !_isReconnecting && !_isSwappingStream) {
          _handleMidStreamNetworkDrop();
        }
      },
    );

    // Synchronize mediaItem duration dynamically when ExoPlayer resolves stream duration
    _player.durationStream.listen(
      (dur) {
        if (dur != null && mediaItem.value != null && mediaItem.value!.duration != dur) {
          mediaItem.add(mediaItem.value!.copyWith(duration: dur));
        }
      },
      onError: (Object e, StackTrace st) {
        LogService.w('AudioHandler', 'durationStream error: $e');
      },
    );

    // Auto-advance when song finishes (guarded to fire only when track genuinely started and completed playback)
    _player.playerStateStream.listen(
      (state) async {
        if (_isSwappingStream) {
          // CRITICAL: Block spurious completion/idle events during seamless stream swap
          return;
        }

        LogService.instance.recordExoState('${state.processingState.name} (playing: ${state.playing})');
        if (state.playing && state.processingState == ProcessingState.ready) {
          _currentTrackActive = true;
          _completionHandled = false;
          // Arm hardware equalizer, bass boost, and headroom on the active AudioTrack without forcing teardown
          if (_lastEqSyncedPlayRequestId != _playRequestId) {
            _lastEqSyncedPlayRequestId = _playRequestId;
            final int capturedReqId = _playRequestId;
            unawaited(_restorePlaybackParameters(forceRebindEq: false));
            Future<void>.delayed(const Duration(milliseconds: 220), () {
              if (_playRequestId == capturedReqId && _player.playing && _eqEnabled) {
                unawaited(_scheduleDspSync(forceRebind: false));
              }
            });
          }
        }

        if (state.processingState == ProcessingState.completed && _currentTrackActive && !_completionHandled) {
          final total = _player.duration;
          final pos = _player.position;
          // Verify track genuinely played near completion (> 85% or within 4s of end)
          // Also handle short tracks (<= 5 seconds) cleanly
          final isNearEnd = total != null &&
              ((total.inSeconds <= 5 && total.inMilliseconds > 0 && (pos.inMilliseconds / total.inMilliseconds) >= 0.75) ||
               (total.inSeconds > 5 && (pos.inSeconds >= (total.inSeconds - 4) || (total.inMilliseconds > 0 && (pos.inMilliseconds / total.inMilliseconds) >= 0.85))));

          if (!isNearEnd) {
            debugPrint('[AudioHandler] Premature completion event detected (pos: ${pos.inSeconds}s, total: ${total?.inSeconds}s). Attempting auto-reconnect...');
            _handleMidStreamNetworkDrop();
            return;
          }

          _currentTrackActive = false;
          _completionHandled = true;
          _consecutiveReconnectAttempts = 0;
          debugPrint('[AudioHandler] Track "${_currentSong?.title}" completed playback cleanly. Gapless: $_gaplessPlayback. Invoking onCompleted.');
          if (!_gaplessPlayback) {
            await Future<void>.delayed(const Duration(milliseconds: 250));
          }
          _onCompleted?.call().catchError((e) {
            debugPrint('[AudioHandler] Error in _onCompleted callback: $e');
          });
        }
      },
      onError: (Object e, StackTrace st) {
        LogService.w('AudioHandler', 'playerStateStream error: $e');
        if (_currentTrackActive && _currentSong != null && !_isReconnecting) {
          _handleMidStreamNetworkDrop();
        }
      },
    );

    // Crossfade & SponsorBlock handling
    _player.positionStream.listen(
      (pos) {
        _lastKnownPosition = pos;
        final total = _player.duration;
        if (_crossfadeSeconds > 0 && total != null && total.inSeconds > _crossfadeSeconds) {
          final remaining = total - pos;
          if (remaining <= Duration(seconds: _crossfadeSeconds) && remaining > Duration.zero) {
            final fadeMultiplier = (remaining.inMilliseconds / (_crossfadeSeconds * 1000.0)).clamp(0.05, 1.0);
            _crossfadeFadeMultiplier = fadeMultiplier;
            _updateHeadroomGain();
          } else if (_crossfadeFadeMultiplier < 1.0) {
            _crossfadeFadeMultiplier = 1.0;
            _updateHeadroomGain();
          }
        } else if (_crossfadeFadeMultiplier < 1.0) {
          _crossfadeFadeMultiplier = 1.0;
          _updateHeadroomGain();
        }
        if (_activeSponsorSegments.isNotEmpty && !_isSkippingSponsor) {
          final currentSec = pos.inMilliseconds / 1000.0;
          final totalSec = (_player.duration?.inMilliseconds ?? 0) / 1000.0;
          for (final segment in _activeSponsorSegments) {
            if (segment.end <= segment.start) continue;

            final segmentKey = '${segment.start.toStringAsFixed(1)}_${segment.end.toStringAsFixed(1)}';
            if (_skippedSegmentKeys.contains(segmentKey)) continue;

            if (currentSec >= segment.start && currentSec < (segment.end - 0.2)) {
              _isSkippingSponsor = true;
              _skippedSegmentKeys.add(segmentKey);

              // Handle outro segment reaching track end
              if (totalSec > 10.0 && segment.end >= (totalSec - 1.5)) {
                debugPrint('SponsorBlock: Outro reached [${segment.start}s - ${segment.end}s]. Completing track cleanly.');
                _isSkippingSponsor = false;
                _currentTrackActive = false;
                _completionHandled = true;
                _lastKnownPosition = _player.duration ?? Duration(seconds: totalSec.toInt());
                _player.pause().catchError((_) {});
                _onCompleted?.call();
                return;
              }

              final targetMs = (segment.end * 1000).toInt() + 100;
              final maxDurationMs = _player.duration?.inMilliseconds ?? targetMs;
              final safeTarget = Duration(milliseconds: targetMs.clamp(0, maxDurationMs > 500 ? maxDurationMs - 200 : maxDurationMs));

              debugPrint('SponsorBlock: auto-skipping ${segment.category} [${segment.start}s - ${segment.end}s] to ${safeTarget.inMilliseconds}ms');

              _player.seek(safeTarget).catchError((e) {
                debugPrint('SponsorBlock seek error: $e');
              }).whenComplete(() {
                _isSkippingSponsor = false;
              });
              break;
            }
          }
        }
      },
      onError: (Object e, StackTrace st) {
        LogService.w('AudioHandler', 'positionStream error: $e');
      },
    );

    // Re-apply DSP Equalizer and Bass Boost whenever a new Android AudioSession ID is bound
    // (Crucial for track changes in playlist, Bluetooth headphone route changes, and earbud reconnects)
    _player.androidAudioSessionIdStream.listen(
      (sessionId) async {
        if (sessionId != null) {
          debugPrint('[AudioHandler] Android AudioSessionId bound ($sessionId). Re-applying Equalizer & DSP parameters...');
          // Give ExoPlayer native audio sink a brief window to complete initialization
          await Future<void>.delayed(const Duration(milliseconds: 60));
          await _restorePlaybackParameters(forceRebindEq: false);
        }
      },
      onError: (Object e) {
        debugPrint('[AudioHandler] androidAudioSessionIdStream error: $e');
      },
    );
  }

  /// NewPipe-style auto-reconnection on mid-stream network drop or socket severance
  Future<void> _handleMidStreamNetworkDrop() async {
    if (_isReconnecting) return;
    if (_currentSong == null) return;
    final targetSong = _currentSong!;
    final resumePos = _lastKnownPosition;

    if (_consecutiveReconnectAttempts >= _maxReconnectAttempts) {
      LogService.w('AudioHandler', 'Max reconnect attempts reached for "${targetSong.title}". Skipping to next track.');
      _isReconnecting = false;
      _currentTrackActive = false;
      _completionHandled = true;
      _consecutiveReconnectAttempts = 0;
      _onPlaybackFailed?.call(targetSong);
      return;
    }

    _isReconnecting = true;
    _consecutiveReconnectAttempts++;

    final backoffMs = _consecutiveReconnectAttempts * 750;
    LogService.stream('AudioHandler', 'Network interrupted. Reconnecting (attempt $_consecutiveReconnectAttempts/$_maxReconnectAttempts) in ${backoffMs}ms from ${resumePos.inSeconds}s...');

    playbackState.add(
      playbackState.value.copyWith(
        processingState: AudioProcessingState.buffering,
        playing: true,
        updatePosition: resumePos,
      ),
    );

    await Future.delayed(Duration(milliseconds: backoffMs));
    if (_currentSong?.id != targetSong.id) {
      _isReconnecting = false;
      return;
    }

    // Invalidate stream cache so we obtain fresh stream URLs and tokens
    StreamResolverService.invalidateCache(targetSong.id);
    YouTubeImporterService.invalidateCache(targetSong.id);

    try {
      final candidates = await StreamResolverService.resolvePlayableStreamCandidates(targetSong);
      bool reconnected = false;

      for (int i = 0; i < candidates.length; i++) {
        if (_currentSong?.id != targetSong.id) return;
        final url = candidates[i];
        if (url.isEmpty || url.contains('youtube.com/watch') || url.contains('youtu.be/')) continue;
        final isYouTubeStream = url.contains('googlevideo.com') || url.contains('youtube.com');

        try {
          await _player.setUrl(
            url,
            headers: _headersForPlaybackUrl(url, isYouTubeStream),
            initialPosition: resumePos,
            preload: true,
          ).timeout(const Duration(seconds: 12));

          await _restorePlaybackParameters(forceRebindEq: false);
          _triggerPlayNonBlocking();
          reconnected = true;
          _isReconnecting = false;
          _consecutiveReconnectAttempts = 0;
          _currentTrackActive = true;
          _completionHandled = false;
          LogService.stream('AudioHandler', 'Successfully resumed "${targetSong.title}" from ${resumePos.inSeconds}s!');
          return;
        } catch (e) {
          if (e.toString().contains('403')) break; // Fast bypass to proxy
        }
      }

      // Try Piped / Invidious fallback if direct candidates failed
      if (!reconnected && _currentSong?.id == targetSong.id) {
        final videoId = targetSong.id.startsWith('yt_')
            ? targetSong.id.replaceFirst('yt_', '')
            : YouTubeImporterService.extractVideoId(targetSong.streamUrl);
        if (videoId != null && videoId.isNotEmpty) {
          final pipedUrl = await PipedService.getAudioStream(videoId);
          if (pipedUrl != null && pipedUrl.isNotEmpty && _currentSong?.id == targetSong.id) {
            await _player.setUrl(
              pipedUrl,
              headers: _proxyHeaders,
              initialPosition: resumePos,
              preload: true,
            ).timeout(const Duration(seconds: 7));

            await _restorePlaybackParameters(forceRebindEq: false);
            _triggerPlayNonBlocking();
            _isReconnecting = false;
            _consecutiveReconnectAttempts = 0;
            _currentTrackActive = true;
            _completionHandled = false;
            LogService.stream('AudioHandler', 'Successfully resumed "${targetSong.title}" via fallback proxy from ${resumePos.inSeconds}s!');
            return;
          }
        }
      }
    } catch (e) {
      debugPrint('[AudioHandler] Reconnect error: $e');
    }

    _isReconnecting = false;
    if (_consecutiveReconnectAttempts < _maxReconnectAttempts) {
      _handleMidStreamNetworkDrop();
    } else {
      _currentTrackActive = false;
      _completionHandled = true;
      _consecutiveReconnectAttempts = 0;
      playbackState.add(
        playbackState.value.copyWith(
          processingState: AudioProcessingState.idle,
          playing: false,
        ),
      );
      _onPlaybackFailed?.call(targetSong);
    }
  }

  Future<void> playSong(Song song) async {
    final int currentRequestId = ++_playRequestId;

    // Reset flags immediately BEFORE touching ExoPlayer so state transitions during stop() cannot fire _onCompleted
    _currentTrackActive = false;
    _completionHandled = true;
    _crossfadeFadeMultiplier = 1.0;
    _isolationDspMode = null;
    _currentSong = song;
    _activeSponsorSegments = [];
    _isSkippingSponsor = false;
    _skippedSegmentKeys.clear();

    // Pause current source smoothly instead of calling _player.stop().
    // _player.stop() in just_audio disposes ExoPlayer and releases native Android AudioEffects,
    // which causes the hardware Equalizer to detach on subsequent playlist songs.
    try {
      if (_player.playing) {
        await _player.pause();
      }
    } catch (_) {}

    if (currentRequestId != _playRequestId) return;

    // Query SponsorBlock skip segments concurrently
    Future.microtask(() {
      if (currentRequestId != _playRequestId) return;
      String? ytVideoId;
      if (song.id.startsWith('yt_')) {
        ytVideoId = song.id.substring(3);
      } else {
        ytVideoId = YouTubeImporterService.extractVideoId(song.streamUrl);
      }
      if (ytVideoId != null && ytVideoId.isNotEmpty) {
        SponsorBlockService.instance.getSkipSegments(ytVideoId).then((segments) {
          if (currentRequestId == _playRequestId) {
            _activeSponsorSegments = segments;
            if (segments.isNotEmpty) {
              debugPrint('SponsorBlock: Loaded ${segments.length} skip segments for YouTube video $ytVideoId');
            }
          }
        }).catchError((_) {});
      }
    });

    final immediateArtUri = _resolveImmediateArtUri(song.artworkUrl);
    mediaItem.add(
      MediaItem(
        id: song.id,
        album: 'Sine',
        title: song.title,
        artist: song.artist,
        duration: song.duration,
        artUri: immediateArtUri,
      ),
    );
    if (immediateArtUri == null && LocalArtworkExtractor.isLocalArtworkScheme(song.artworkUrl)) {
      unawaited(_hydrateLocalArtworkForCurrentSong(song, currentRequestId));
    }

    // Immediately signal loading + playing state so UI and notification show active playing state
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          MediaControl.pause,
          MediaControl.stop,
          MediaControl.skipToNext,
        ],
        processingState: AudioProcessingState.loading,
        playing: true,
        updatePosition: Duration.zero,
        bufferedPosition: Duration.zero,
      ),
    );

    try {
      final s = song.streamUrl;

      // 0. Android MediaStore content:// URI playback (Scoped Storage compliant)
      if (s.startsWith('content://')) {
        _activeStreamUrl = s;
        await _player.setAudioSource(
          AudioSource.uri(Uri.parse(s)),
          initialPosition: Duration.zero,
          preload: true,
        );
        if (currentRequestId != _playRequestId) {
          try { await _player.pause(); } catch (_) {}
          return;
        }
        await _restorePlaybackParameters(forceRebindEq: false);
        _triggerPlayNonBlocking();
        return;
      }

      final isLocal = s.startsWith('/') || s.startsWith('file://') || RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(s);

      if (isLocal) {
        final localPath = _resolveFilePath(s);
        final file = File(localPath);
        if (await file.exists()) {
          _activeStreamUrl = localPath;
          await _player.setFilePath(localPath, initialPosition: Duration.zero, preload: true);
          if (currentRequestId != _playRequestId) {
            try { await _player.pause(); } catch (_) {}
            return;
          }
          await _restorePlaybackParameters(forceRebindEq: false);
          _triggerPlayNonBlocking();
          return;
        } else {
          // File does not exist locally anymore; fall through to online stream resolver
          LogService.w('AudioHandler', 'Local file not found at $localPath, falling through to online resolver');
        }
      }

      // Online pure YouTube stream resolution via NewPipe extractor
      LogService.instance.recordActiveTrack(song);

      // Resolve direct YouTube Opus / AAC streams
      final candidates = await StreamResolverService.resolvePlayableStreamCandidates(song);
      if (currentRequestId != _playRequestId) return; // Superseded by newer track selection
      if (candidates.isEmpty && s.isNotEmpty && !s.contains('youtube.com/watch') && !s.contains('youtu.be/')) {
        candidates.add(s);
      }
      LogService.instance.recordCandidates(candidates);

      bool started = false;

      for (int i = 0; i < candidates.length; i++) {
        if (currentRequestId != _playRequestId) return; // Superseded by newer track selection
        final url = candidates[i];
        if (url.isEmpty || url.contains('youtube.com/watch') || url.contains('youtu.be/')) continue;
        final isYouTubeStream = url.contains('googlevideo.com') || url.contains('youtube.com');

        try {
          LogService.stream('AudioHandler', 'Connecting to candidate #${i + 1} with Android ExoPlayer headers...');
          _activeStreamUrl = url;
          await _player.setUrl(
            url,
            headers: _headersForPlaybackUrl(url, isYouTubeStream),
            initialPosition: Duration.zero,
            preload: true,
          ).timeout(isYouTubeStream ? const Duration(seconds: 6) : const Duration(seconds: 12));
          if (currentRequestId != _playRequestId) {
            try { await _player.pause(); } catch (_) {}
            return;
          }
          await _restorePlaybackParameters(forceRebindEq: false);
          _triggerPlayNonBlocking();
          started = true;
          LogService.instance.recordPlaybackSuccess(song);
          debugPrint('Successfully playing "${song.title}" via candidate #${i + 1}');
          break;
        } catch (e) {
          LogService.w('AudioHandler', 'Candidate #${i + 1} connection failed: $e');

          // Resilient fallback: Retry candidate with clean ExoPlayer headers if custom headers triggered Source error / 403
          if (isYouTubeStream) {
            try {
              LogService.stream('AudioHandler', 'Retrying candidate #${i + 1} with clean headers...');
              _activeStreamUrl = url;
              await _player.setUrl(
                url,
                headers: null,
                initialPosition: Duration.zero,
                preload: true,
              ).timeout(const Duration(seconds: 5));
              if (currentRequestId != _playRequestId) {
                try { await _player.pause(); } catch (_) {}
                return;
              }
              await _restorePlaybackParameters(forceRebindEq: false);
              _triggerPlayNonBlocking();
              started = true;
              LogService.instance.recordPlaybackSuccess(song);
              debugPrint('Successfully playing "${song.title}" via candidate #${i + 1} (clean headers)');
              break;
            } catch (retryErr) {
              LogService.w('AudioHandler', 'Candidate #${i + 1} retry failed: $retryErr');
            }
          }
        }
      }

      // Tier 1.5: If cached candidates failed/timed out, invalidate cache and perform one fresh direct resolution
      if (!started && currentRequestId == _playRequestId) {
        StreamResolverService.invalidateCache(song.id);
        YouTubeImporterService.invalidateCache(song.id);
        try {
          LogService.stream('AudioHandler', 'Pre-resolved streams exhausted. Attempting fresh direct resolution for "${song.title}"...');
          final freshCandidates = await StreamResolverService.resolvePlayableStreamCandidates(song);
          for (int i = 0; i < freshCandidates.length; i++) {
            if (currentRequestId != _playRequestId) return;
            final url = freshCandidates[i];
            if (url.isEmpty) continue;
            final isYouTubeStream = url.contains('googlevideo.com') || url.contains('youtube.com');
            try {
              LogService.stream('AudioHandler', 'Connecting to fresh candidate #${i + 1}...');
              _activeStreamUrl = url;
              await _player.setUrl(
                url,
                headers: _headersForPlaybackUrl(url, isYouTubeStream),
                initialPosition: Duration.zero,
                preload: true,
              ).timeout(isYouTubeStream ? const Duration(seconds: 6) : const Duration(seconds: 12));
              if (currentRequestId != _playRequestId) {
                try { await _player.pause(); } catch (_) {}
                return;
              }
              await _restorePlaybackParameters(forceRebindEq: false);
              _triggerPlayNonBlocking();
              started = true;
              LogService.instance.recordPlaybackSuccess(song);
              debugPrint('Successfully playing "${song.title}" via fresh candidate #${i + 1}');
              break;
            } catch (e) {
              LogService.w('AudioHandler', 'Fresh candidate #${i + 1} failed: $e');
              if (isYouTubeStream) {
                try {
                  LogService.stream('AudioHandler', 'Retrying fresh candidate #${i + 1} with clean headers...');
                  _activeStreamUrl = url;
                  await _player.setUrl(
                    url,
                    headers: null,
                    initialPosition: Duration.zero,
                    preload: true,
                  ).timeout(const Duration(seconds: 5));
                  if (currentRequestId != _playRequestId) {
                    try { await _player.pause(); } catch (_) {}
                    return;
                  }
                  await _restorePlaybackParameters(forceRebindEq: false);
                  _triggerPlayNonBlocking();
                  started = true;
                  LogService.instance.recordPlaybackSuccess(song);
                  debugPrint('Successfully playing "${song.title}" via fresh candidate #${i + 1} (clean headers)');
                  break;
                } catch (_) {}
              }
            }
          }
        } catch (e) {
          debugPrint('[AudioHandler] Fresh resolution error: $e');
        }
      }

      // Tier 2 Fallback: If all direct YouTube candidate streams fail, try Piped audio proxy
      if (!started && currentRequestId == _playRequestId) {
        final videoId = song.id.startsWith('yt_')
            ? song.id.replaceFirst('yt_', '')
            : YouTubeImporterService.extractVideoId(song.streamUrl);
        if (videoId != null && videoId.isNotEmpty) {
          try {
            LogService.stream('AudioHandler', 'Direct streams failed, attempting Piped proxy fallback for $videoId...');
            final pipedUrl = await PipedService.getAudioStream(videoId);
            if (pipedUrl != null && pipedUrl.isNotEmpty && currentRequestId == _playRequestId) {
              _activeStreamUrl = pipedUrl;
              await _player.setUrl(
                pipedUrl,
                headers: _proxyHeaders,
                initialPosition: Duration.zero,
                preload: true,
              ).timeout(const Duration(seconds: 12));
              if (currentRequestId != _playRequestId) {
                try { await _player.pause(); } catch (_) {}
                return;
              }
              await _restorePlaybackParameters(forceRebindEq: false);
              _triggerPlayNonBlocking();
              started = true;
              LogService.instance.recordPlaybackSuccess(song);
              StreamResolverService.cacheStream(song.id, pipedUrl);
              debugPrint('Successfully playing "${song.title}" via Piped proxy fallback');
            }
          } catch (e) {
            LogService.w('AudioHandler', 'Piped proxy fallback error: $e');
            debugPrint('[AudioHandler] Piped proxy fallback error for "${song.title}": $e');
          }
        }
      }

      if (started) {
        unawaited(_restorePlaybackParameters(forceRebindEq: false));
      }

      if (!started) {
        if (currentRequestId != _playRequestId) return; // Superseded by newer track selection
        debugPrint('All stream candidates failed for "${song.title}". Halting playback gracefully.');
        LogService.instance.recordPlaybackFailure(song, 'All stream candidates exhausted (failed to connect or decode audio)');
        StreamResolverService.invalidateCache(song.id);
        YouTubeImporterService.invalidateCache(song.id);
        playbackState.add(
          playbackState.value.copyWith(
            controls: [
              MediaControl.skipToPrevious,
              MediaControl.play,
              MediaControl.stop,
              MediaControl.skipToNext,
            ],
            processingState: AudioProcessingState.idle,
            playing: false,
          ),
        );
        _onPlaybackFailed?.call(song);
        return;
      }
    } catch (e, st) {
      if (currentRequestId != _playRequestId) return; // Superseded by newer track selection
      debugPrint('Playback error: $e');
      LogService.instance.recordPlaybackFailure(song, e, st);
      StreamResolverService.invalidateCache(song.id);
      YouTubeImporterService.invalidateCache(song.id);
      playbackState.add(
        playbackState.value.copyWith(
          controls: [
            MediaControl.skipToPrevious,
            MediaControl.play,
            MediaControl.stop,
            MediaControl.skipToNext,
          ],
          processingState: AudioProcessingState.idle,
          playing: false,
        ),
      );
      _onPlaybackFailed?.call(song);
    }
  }

  // Equalizer & Audio Shaping Controls (Pure Hardware Multi-Band DSP, No Artificial Gain Blowout)
  Future<void> setEqualizerEnabled(bool enabled) async {
    _eqEnabled = enabled;
    await _scheduleDspSync(forceRebind: enabled);
  }

  Future<void> ensureEqualizerSynced({bool forceRebind = false}) async {
    await _scheduleDspSync(forceRebind: forceRebind);
  }

  Future<void> setClippingProtection(bool enabled) async {
    _clippingProtectionEnabled = enabled;
    await _updateHeadroomGain();
  }

  Future<void> setMasterVolume(double volume) async {
    _masterVolume = volume.clamp(0.0, 1.0);
    _preDuckVolume = _masterVolume;
    await _updateHeadroomGain();
  }

  Uri? _resolveImmediateArtUri(String rawArtworkUrl) {
    final trimmed = rawArtworkUrl.trim();
    if (trimmed.isEmpty) return null;
    if (LocalArtworkExtractor.isHttpUrl(trimmed)) {
      return Uri.tryParse(trimmed);
    }
    if (LocalArtworkExtractor.isDirectLocalFile(trimmed)) {
      return Uri.file(LocalArtworkExtractor.toFilePath(trimmed));
    }
    final sync = LocalArtworkExtractor.lookupSync(trimmed);
    if (sync.hit && sync.path != null && sync.path!.isNotEmpty) {
      return Uri.file(sync.path!);
    }
    if (trimmed.startsWith('content://')) {
      return Uri.tryParse(trimmed);
    }
    return null;
  }

  Future<void> _hydrateLocalArtworkForCurrentSong(Song song, int requestId) async {
    try {
      final path = await LocalArtworkExtractor.resolveToLocalFilePath(song.artworkUrl);
      if (path == null || path.isEmpty) return;
      if (requestId != _playRequestId || _currentSong?.id != song.id) return;
      final current = mediaItem.value;
      if (current != null) {
        mediaItem.add(current.copyWith(artUri: Uri.file(path)));
      }
      _syncWidget(resolvedArtworkPath: path, force: true);
    } catch (_) {}
  }

  void _syncWidget({String? resolvedArtworkPath, bool force = false}) {
    try {
      final title = _currentSong?.title ?? mediaItem.value?.title;
      final artist = _currentSong?.artist ?? mediaItem.value?.artist;
      String? effectiveArtwork = resolvedArtworkPath ?? _currentSong?.artworkUrl;
      if (effectiveArtwork != null && LocalArtworkExtractor.isLocalArtworkScheme(effectiveArtwork)) {
        final sync = LocalArtworkExtractor.lookupSync(effectiveArtwork);
        if (sync.hit && sync.path != null && sync.path!.isNotEmpty) {
          effectiveArtwork = sync.path;
        }
      }
      SineWidgetService.updateWidget(
        title: title,
        artist: artist,
        isPlaying: _player.playing,
        artworkUrl: effectiveArtwork,
        force: force,
      );
    } catch (_) {}
  }

  Future<void> _updateHeadroomGain() async {
    final bool isPitchOrSpeedShifted =
        (_activeSpeed - 1.0).abs() > 0.005 || (_activePitch - 1.0).abs() > 0.005;

    // PreSonicHeadroomAudioProcessor provides -3.1 dB headroom before Sonic WSOLA/PICOLA;
    // apply only a minimal post-Sonic safety cushion (-0.35 dB = 0.96x) here to avoid double-quieting.
    final double pitchSpeedHeadroom = isPitchOrSpeedShifted ? 0.96 : 1.0;

    if (!_clippingProtectionEnabled) {
      _headroomAttenuation = pitchSpeedHeadroom;
      if (!_isDucked) {
        final vol = (_masterVolume * _headroomAttenuation * _normalizationGain * _sleepFadeMultiplier * _crossfadeFadeMultiplier).clamp(0.0, 1.0);
        await _player.setVolume(vol).catchError((_) {});
      }
      return;
    }

    double maxBoost = 0.0;

    if (_eqEnabled) {
      final activePresetLower = _currentPreset.toLowerCase().trim();
      final List<double> sixBandTarget;
      if (activePresetLower == 'custom') {
        sixBandTarget = List<double>.generate(6, (idx) => _userCustomBandGains[idx] ?? 0.0);
      } else if (_spotifyPresetMap.containsKey(activePresetLower)) {
        sixBandTarget = _spotifyPresetMap[activePresetLower]!;
      } else {
        sixBandTarget = const [0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
      }

      // Measure the TRUE peak gain per hardware frequency band rather than naively
      // summing non-overlapping bass (60-150 Hz) and vocal (1-4 kHz) boosts together.
      for (final freq in uiBandCenterFrequenciesHz) {
        final bandPeak = computeHardwareTargetGain(
          freq,
          sixBandTarget,
          bassBoost: _bassBoost,
          vocalBoost: _vocalBoost,
          bassExciter: _bassExciter,
          spatializer: _spatializer,
        );
        if (bandPeak > maxBoost) maxBoost = bandPeak;
      }
    }

    if (maxBoost > 4.0) {
      // Ultra-gentle preamp headroom (max -1.5 dB / 0.84x) so EQ stays full-volume and
      // punchy even on Android OEM HALs where LoudnessEnhancer makeup gain is blocked.
      final excessDb = (maxBoost - 4.0).clamp(0.0, 10.0);
      final attenuationDb = (excessDb * 0.15).clamp(0.0, 1.5);
      final linearFactor = math.pow(10.0, -attenuationDb / 20.0).toDouble();
      _headroomAttenuation = (linearFactor * pitchSpeedHeadroom).clamp(0.82, 1.0);
    } else {
      _headroomAttenuation = pitchSpeedHeadroom;
    }

    if (!_isDucked) {
      try {
        final targetVol = (_masterVolume * _headroomAttenuation * _normalizationGain * _sleepFadeMultiplier * _crossfadeFadeMultiplier).clamp(0.0, 1.0);
        await _player.setVolume(targetVol).catchError((_) {});
      } catch (_) {}
    }
  }

  /// Atomic equalizer configuration helper: updates multiple EQ fields in-memory first
  /// and runs ONE clean DSP sync instead of 2-3 competing MethodChannel bursts.
  Future<void> configureEqualizer({
    bool? enabled,
    String? preset,
    Map<int, double>? customGains,
    double? bassBoost,
    double? vocalBoost,
    double? bassExciter,
    double? spatializer,
  }) async {
    if (enabled != null) _eqEnabled = enabled;
    if (preset != null) _currentPreset = preset;
    if (customGains != null) {
      _userCustomBandGains
        ..clear()
        ..addAll(customGains);
    }
    if (bassBoost != null) _bassBoost = bassBoost.clamp(0.0, 1.0);
    if (vocalBoost != null) _vocalBoost = vocalBoost.clamp(0.0, 1.0);
    if (bassExciter != null) _bassExciter = bassExciter.clamp(0.0, 1.0);
    if (spatializer != null) _spatializer = spatializer.clamp(0.0, 1.0);
    await _scheduleDspSync(forceRebind: false);
  }

  Future<void> setBassBoost(double gain) async {
    _bassBoost = gain.clamp(0.0, 1.0);
    await _scheduleDspSync(forceRebind: false);
  }

  Future<void> setVocalBoost(double gain) async {
    _vocalBoost = gain.clamp(0.0, 1.0);
    await _scheduleDspSync(forceRebind: false);
  }

  Future<void> setBandGain(int bandIndex, double gain) async {
    _userCustomBandGains[bandIndex] = gain;
    _currentPreset = 'Custom';
    await _scheduleDspSync(forceRebind: false);
  }

  Future<void> applyEqualizerPreset(String preset) async {
    _currentPreset = preset;
    await _scheduleDspSync(forceRebind: false);
  }

  /// Log-frequency interpolation mapping Sine's 6 UI anchor frequencies
  /// [60 Hz, 150 Hz, 400 Hz, 1 kHz, 2.4 kHz, 15 kHz] cleanly to any Android hardware
  /// band's real center frequency (5-band, 7-band, or 10-band DSP).
  /// Guarantees UI band 2 (400 Hz) actively shapes both 230 Hz and 910 Hz on 5-band hardware.
  static const List<double> uiBandCenterFrequenciesHz = [
    60.0,
    150.0,
    400.0,
    1000.0,
    2400.0,
    15000.0,
  ];

  @visibleForTesting
  static double interpolateSixBandGain(double hwCenterFreqHz, List<double> sixBandGains) {
    if (sixBandGains.isEmpty) return 0.0;
    if (sixBandGains.length == 1) return sixBandGains.first;
    final freq = hwCenterFreqHz.clamp(20.0, 20000.0);
    final anchors = uiBandCenterFrequenciesHz;
    final count = math.min(sixBandGains.length, anchors.length);
    if (freq <= anchors[0]) return sixBandGains[0];
    if (freq >= anchors[count - 1]) return sixBandGains[count - 1];

    final logFreq = math.log(freq);
    for (int i = 0; i < count - 1; i++) {
      if (freq >= anchors[i] && freq <= anchors[i + 1]) {
        final logLow = math.log(anchors[i]);
        final logHigh = math.log(anchors[i + 1]);
        final t = ((logFreq - logLow) / (logHigh - logLow)).clamp(0.0, 1.0);
        return sixBandGains[i] + (sixBandGains[i + 1] - sixBandGains[i]) * t;
      }
    }
    return sixBandGains[count - 1];
  }

  static double _logBell(double freqHz, double centerHz, double sigmaOctaves) {
    final distOctaves = math.log(freqHz / centerHz) / math.ln2;
    return math.exp(-(distOctaves * distOctaves) / (2.0 * sigmaOctaves * sigmaOctaves));
  }

  /// Frequency-domain shaping for Hearth Bass, Harmonic Bass Exciter, Vocal Clarity,
  /// and 3D Soundstage — isolating sub-bass weight cleanly from 230-350 Hz mud so
  /// bass hits deeper while vocals remain crisp and forward.
  @visibleForTesting
  static double computeAcousticEnhancementDb(
    double hwCenterFreqHz, {
    double bassBoost = 0.0,
    double vocalBoost = 0.0,
    double bassExciter = 0.0,
    double spatializer = 0.0,
  }) {
    final freq = hwCenterFreqHz.clamp(20.0, 20000.0);
    double deltaDb = 0.0;

    final clampedBass = bassBoost.clamp(0.0, 1.0);
    if (clampedBass > 0.0) {
      // Deep Hearth sub-bass chest punch (~58 Hz) + tight kick punch (~130 Hz)
      final subPunch = 6.8 * clampedBass * _logBell(freq, 58.0, 0.72);
      final bodyPunch = 2.4 * clampedBass * _logBell(freq, 130.0, 0.50);
      // Anti-mud carve (~280 Hz) prevents bloated low-mids from masking vocals
      final antiMud = -1.8 * clampedBass * _logBell(freq, 280.0, 0.45);
      deltaDb += subPunch + bodyPunch + antiMud;
    }

    final clampedExciter = bassExciter.clamp(0.0, 1.0);
    if (clampedExciter > 0.0) {
      final subWarmth = 2.2 * clampedExciter * _logBell(freq, 65.0, 0.65);
      final upperHarmonics = 3.0 * clampedExciter * _logBell(freq, 155.0, 0.55);
      final transientBite = 1.5 * clampedExciter * _logBell(freq, 2200.0, 0.65);
      deltaDb += subWarmth + upperHarmonics + transientBite;
    }

    final clampedVocal = vocalBoost.clamp(0.0, 1.0);
    if (clampedVocal > 0.0) {
      final mudCarve = -2.2 * clampedVocal * _logBell(freq, 300.0, 0.50);
      final vocalBody = 2.8 * clampedVocal * _logBell(freq, 1000.0, 0.58);
      final vocalPresence = 4.4 * clampedVocal * _logBell(freq, 2850.0, 0.68);
      final vocalAir = freq >= 4500.0
          ? 2.6 * clampedVocal * ((math.log(freq / 4500.0) / math.log(15000.0 / 4500.0)).clamp(0.0, 1.0))
          : 0.0;
      deltaDb += mudCarve + vocalBody + vocalPresence + vocalAir;
    }

    final clampedSpatial = spatializer.clamp(0.0, 1.0);
    if (clampedSpatial > 0.0) {
      final airShimmer = 2.2 * clampedSpatial * _logBell(freq, 12000.0, 0.80);
      final upperStage = 1.0 * clampedSpatial * _logBell(freq, 2400.0, 0.60);
      final centerDip = -0.8 * clampedSpatial * _logBell(freq, 420.0, 0.50);
      deltaDb += airShimmer + upperStage + centerDip;
    }

    return deltaDb;
  }

  /// Combines log-interpolated 6-band curve with Hearth Bass, Vocal Clarity, Exciter & Spatializer.
  static double computeHardwareTargetGain(
    double hwCenterFreqHz,
    List<double> sixBandGains, {
    double bassBoost = 0.0,
    double vocalBoost = 0.0,
    double bassExciter = 0.0,
    double spatializer = 0.0,
  }) {
    final base = interpolateSixBandGain(hwCenterFreqHz, sixBandGains);
    return base +
        computeAcousticEnhancementDb(
          hwCenterFreqHz,
          bassBoost: bassBoost,
          vocalBoost: vocalBoost,
          bassExciter: bassExciter,
          spatializer: spatializer,
        );
  }

  Future<void> _syncNativeDsp({
    required bool shouldEnableEq,
    bool forceRebind = false,
  }) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      final bool isPitchOrSpeedShifted =
          (_activeSpeed - 1.0).abs() > 0.005 || (_activePitch - 1.0).abs() > 0.005;
      final bassEnabled = shouldEnableEq && _bassBoost > 0.0;
      final double bassScale = isPitchOrSpeedShifted ? 620.0 : 850.0;
      final bassStrength = bassEnabled ? (_bassBoost * bassScale).round().clamp(0, 1000) : 0;
      final virtualizerEnabled = shouldEnableEq && _spatializer > 0.0;
      final virtualizerStrength = virtualizerEnabled ? (_spatializer * 750.0).round().clamp(0, 1000) : 0;
      await _dspChannel.invokeMethod('configureNativeDsp', {
        'bassEnabled': bassEnabled,
        'bassStrength': bassStrength,
        'virtualizerEnabled': virtualizerEnabled,
        'virtualizerStrength': virtualizerStrength,
        'forceRebind': forceRebind,
      });
    } catch (_) {
      // Ignored safely in unit tests or unsupported desktop/legacy runtimes
    }
  }

  /// Serialized single-writer DSP sync queue. Prevents concurrent track/session/UI calls
  /// from interleaving or overriding newer EQ curves with stale futures.
  Future<void> _scheduleDspSync({bool forceRebind = false}) {
    _pendingDspSync = true;
    if (forceRebind) _pendingForceRebind = true;

    if (_isSyncingDsp) {
      return _activeSyncCompleter?.future ?? Future<void>.value();
    }

    final completer = Completer<void>();
    _activeSyncCompleter = completer;
    _isSyncingDsp = true;

    () async {
      try {
        while (_pendingDspSync) {
          final doRebind = _pendingForceRebind;
          _pendingDspSync = false;
          _pendingForceRebind = false;
          await _applyDspEffectsNow(forceRebind: doRebind);
        }
      } finally {
        _isSyncingDsp = false;
        if (!completer.isCompleted) completer.complete();
        _activeSyncCompleter = null;
      }
    }();

    return completer.future;
  }

  Future<void> _applyDspEffectsNow({required bool forceRebind}) async {
    final bool isIsolationDsp = _isolationDspMode != null;
    final bool shouldEnableEq = isIsolationDsp ||
        (_eqEnabled &&
            _currentPreset != 'Vocals Only' &&
            _currentPreset != 'Instruments Only');

    // 1. Update LoudnessEnhancer (just_audio 0.10.x takes true dB, converted *100 to millibels)
    // Bypass positive LoudnessEnhancer limiter gain during pitch/speed shifts or DSP isolation so transients stay crisp.
    try {
      final bool isPitchOrSpeedShifted =
          (_activeSpeed - 1.0).abs() > 0.005 || (_activePitch - 1.0).abs() > 0.005;
      if (!isIsolationDsp && !isPitchOrSpeedShifted && (_bassBoost > 0.0 || _vocalBoost > 0.0) && shouldEnableEq) {
        final targetGain = _bassBoost * 3.5;
        final vocalLoudness = _vocalBoost * 1.4;
        final effectiveGain = math.min(4.2, targetGain + vocalLoudness);
        await _loudnessEnhancer.setEnabled(true).catchError((_) {});
        await _loudnessEnhancer.setTargetGain(effectiveGain).catchError((_) {});
      } else {
        await _loudnessEnhancer.setTargetGain(0.0).catchError((_) {});
        await _loudnessEnhancer.setEnabled(false).catchError((_) {});
      }
    } catch (_) {}

    await _syncNativeDsp(shouldEnableEq: shouldEnableEq && !isIsolationDsp, forceRebind: forceRebind);

    // 2. If disabled, push disabled state and recalculate headroom
    if (!shouldEnableEq) {
      try {
        await _equalizer.setEnabled(false);
      } catch (_) {}
      await _updateHeadroomGain();
      return;
    }

    // 3. Before an Android audio session is created or bound, persist desired enabled flag on AudioEffect without blocking on .parameters
    if (_player.androidAudioSessionId == null || _player.androidAudioSessionId == 0) {
      try {
        await _equalizer.setEnabled(shouldEnableEq);
      } catch (_) {}
      await _updateHeadroomGain();
      return;
    }

    for (int attempt = 0; attempt < 3; attempt++) {
      try {
        await _equalizer.setEnabled(true).catchError((_) {});
        final params = await _equalizer.getLiveParameters().timeout(const Duration(milliseconds: 900));
        final bands = params.bands;
        final n = bands.length;
        if (n == 0) {
          await _updateHeadroomGain();
          if (attempt < 2) {
            await Future<void>.delayed(Duration(milliseconds: 70 * (attempt + 1)));
            continue;
          }
          return;
        }

        final minDb = params.minDecibels;
        final maxDb = params.maxDecibels;
        double clampGain(double g) => g.clamp(minDb, maxDb);

        // Read live state fields rather than a stale closure parameter
        final activePreset = _isolationDspMode != null
            ? (_isolationDspMode == 'vocals' ? 'DSP Vocal Focus' : 'DSP Karaoke Filter')
            : _currentPreset;
        final lowerPreset = _currentPreset.toLowerCase().trim();

        final List<double> sixBandTarget;
        if (_isolationDspMode == 'vocals') {
          sixBandTarget = const [-5.5, -2.5, 4.5, 5.5, 4.0, -3.5];
        } else if (_isolationDspMode == 'karaoke') {
          sixBandTarget = const [2.5, 0.5, -5.0, -6.0, 2.0, 3.0];
        } else if (_spotifyPresetMap.containsKey(lowerPreset)) {
          sixBandTarget = _spotifyPresetMap[lowerPreset]!;
        } else if (_currentPreset == 'Custom') {
          sixBandTarget = List<double>.generate(6, (idx) => _userCustomBandGains[idx] ?? 0.0);
        } else {
          sixBandTarget = const [0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
        }

        for (int i = 0; i < n; i++) {
          final hwFreq = bands[i].centerFrequency > 0
              ? bands[i].centerFrequency
              : uiBandCenterFrequenciesHz[((i / (n > 1 ? (n - 1) : 1)) * (uiBandCenterFrequenciesHz.length - 1))
                  .round()
                  .clamp(0, uiBandCenterFrequenciesHz.length - 1)];
          final g = computeHardwareTargetGain(
            hwFreq,
            sixBandTarget,
            bassBoost: isIsolationDsp ? 0.0 : _bassBoost,
            vocalBoost: isIsolationDsp ? 0.0 : _vocalBoost,
            bassExciter: isIsolationDsp ? 0.0 : _bassExciter,
            spatializer: isIsolationDsp ? 0.0 : _spatializer,
          );
          final finalGain = clampGain(g);
          _appliedHardwareBandGains[i] = finalGain;
          try {
            await bands[i].setGain(finalGain);
          } catch (_) {}
        }

        await _updateHeadroomGain();
        debugPrint('[AudioHandler] Equalizer preset "$activePreset" synced cleanly ($n hardware bands, bass=${(_bassBoost * 100).toInt()}%, vocal=${(_vocalBoost * 100).toInt()}%, session=${_player.androidAudioSessionId}, forceRebind=$forceRebind)');
        return;
      } catch (e) {
        if (attempt < 2) {
          await Future<void>.delayed(Duration(milliseconds: 70 * (attempt + 1)));
        } else {
          await _updateHeadroomGain();
          debugPrint('[AudioHandler] _applyDspEffectsNow error: $e');
        }
      }
    }
  }


  /// Parametric Hardware DSP fallback when AI neural stems & YouTube studio stems are unavailable.
  Future<void> applyIsolationFilter({required bool vocalsOnly}) async {
    _isolationDspMode = vocalsOnly ? 'vocals' : 'karaoke';
    await _scheduleDspSync(forceRebind: false);
  }

  /// Clears parametric isolation EQ override and restores user's configured equalizer curve.
  Future<void> clearIsolationFilter() async {
    if (_isolationDspMode == null) return;
    _isolationDspMode = null;
    await _scheduleDspSync(forceRebind: false);
  }

  /// Seamlessly swaps the active audio stream to [newStreamUrl] (e.g. between Original,
  /// Karaoke / Instruments, and Vocals / Acapella) while preserving exact playback position,
  /// playback speed, volume, and repeat state, without stopping playback or resetting to 0:00.
  Future<bool> swapAudioStream(
    String newStreamUrl, {
    required Duration currentPosition,
    required bool playImmediately,
    bool isLocal = false,
    List<String> fallbackUrls = const [],
    String? originalStreamUrl,
  }) async {
    final candidateUrls = <String>[newStreamUrl, ...fallbackUrls]
        .where((u) => u.trim().isNotEmpty)
        .toList();

    if (candidateUrls.isEmpty) {
      LogService.w('AudioHandler', 'swapAudioStream: received empty newStreamUrl and fallbacks');
      return false;
    }

    // If already playing this exact stream, maintain continuity
    if (_activeStreamUrl == candidateUrls.first) {
      if (playImmediately && !_player.playing) {
        _triggerPlayNonBlocking();
      }
      return true;
    }

    final int currentRequestId = ++_swapRequestId;
    _playRequestId++; // Invalidate previous playSong attempts

    final bool wasPlaying = _player.playing;
    final bool shouldPlay = playImmediately || wasPlaying;
    final Duration targetPosition = currentPosition;
    final String previousActiveStreamUrl = _activeStreamUrl ?? '';

    // If seeking mid-stream (targetPosition > 0), prioritize progressive MP4 streams
    // over WebM streams (which lack front-loaded Cues and crash ExoPlayer with Source error)
    if (targetPosition > Duration.zero) {
      candidateUrls.sort((a, b) {
        final aIsMp4 = a.contains('mime=audio%2Fmp4') ||
            a.contains('itag=140') ||
            a.contains('itag=18') ||
            a.endsWith('.mp4');
        final bIsMp4 = b.contains('mime=audio%2Fmp4') ||
            b.contains('itag=140') ||
            b.contains('itag=18') ||
            b.endsWith('.mp4');
        if (aIsMp4 && !bIsMp4) return -1;
        if (!aIsMp4 && bIsMp4) return 1;
        return 0;
      });
    }

    LogService.stream(
      'AudioHandler',
      'Seamlessly swapping audio stream to "${candidateUrls.first}" at ${targetPosition.inSeconds}s (playImmediately: $shouldPlay, candidates: ${candidateUrls.length})...',
    );

    // 1. Arm completion and auto-advance guards
    _isSwappingStream = true;
    _currentTrackActive = false;
    _completionHandled = true;

    // 2. Broadcast buffering state so notification controls stay alive at target position
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          if (shouldPlay) MediaControl.pause else MediaControl.play,
          MediaControl.stop,
          MediaControl.skipToNext,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 3],
        processingState: AudioProcessingState.buffering,
        playing: shouldPlay,
        updatePosition: targetPosition,
        bufferedPosition: targetPosition,
        speed: _activeSpeed,
      ),
    );

    String? successfulUrl;
    dynamic lastError;
    StackTrace? lastStackTrace;

    for (final candidateUrl in candidateUrls) {
      if (currentRequestId != _swapRequestId) {
        debugPrint('[AudioHandler] swapAudioStream #$currentRequestId superseded by #$_swapRequestId');
        return false;
      }

      try {
        final isLocalFile = isLocal ||
            candidateUrl.startsWith('/') ||
            candidateUrl.startsWith('file://') ||
            RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(candidateUrl);

        final isYouTubeStream = candidateUrl.contains('googlevideo.com') ||
            candidateUrl.contains('youtube.com');
        final headers = (isLocalFile || isYouTubeStream)
            ? _headersForPlaybackUrl(candidateUrl, isYouTubeStream)
            : _proxyHeaders;

        // 3. Switch audio source directly without calling _player.stop()
        if (isLocalFile) {
          final localPath = _resolveFilePath(candidateUrl);
          await _player.setFilePath(
            localPath,
            initialPosition: targetPosition,
            preload: true,
          ).timeout(const Duration(seconds: 10));
        } else {
          try {
            await _player.setUrl(
              candidateUrl,
              headers: headers,
              initialPosition: targetPosition,
              preload: true,
            ).timeout(const Duration(seconds: 10));
          } catch (firstErr) {
            if (!isYouTubeStream || headers == null) rethrow;
            await _player.setUrl(
              candidateUrl,
              headers: null,
              initialPosition: targetPosition,
              preload: true,
            ).timeout(const Duration(seconds: 8));
          }
        }

        successfulUrl = candidateUrl;
        break; // Successfully loaded candidate!
      } catch (e, st) {
        lastError = e;
        lastStackTrace = st;
        LogService.w('AudioHandler', 'Candidate stream failed in swapAudioStream: $e');
      }
    }

    if (successfulUrl != null) {
      // Check if superseded by rapid subsequent toggles
      if (currentRequestId != _swapRequestId) {
        debugPrint('[AudioHandler] swapAudioStream #$currentRequestId superseded by #$_swapRequestId');
        return false;
      }

      // 4. Restore playback parameters (speed, repeat mode, DSP equalizer)
      await _restorePlaybackParameters(forceRebindEq: false);

      // 5. Resume playback without blocking on just_audio's track-end play() Future
      if (shouldPlay) {
        _triggerPlayNonBlocking();
      }

      // 6. Update tracking state & disarm guards immediately
      _activeStreamUrl = successfulUrl;
      _lastKnownPosition = targetPosition;
      _currentTrackActive = true;
      _completionHandled = false;
      _consecutiveReconnectAttempts = 0;
      _isSwappingStream = false;

      LogService.stream(
        'AudioHandler',
        'Successfully swapped audio stream! Playing at ${targetPosition.inSeconds}s (speed: ${_activeSpeed}x)',
      );
      return true;
    }

    // AUTO-RECOVERY: All candidates failed! Restore previous active stream immediately so ExoPlayer doesn't crash or stay silent
    if (currentRequestId != _swapRequestId) {
      return false;
    }
    LogService.w('AudioHandler', 'swapAudioStream all candidates failed: $lastError\n$lastStackTrace');

    final recoveryUrl = (originalStreamUrl != null && originalStreamUrl.isNotEmpty)
        ? originalStreamUrl
        : (previousActiveStreamUrl.isNotEmpty ? previousActiveStreamUrl : null);

    if (recoveryUrl != null) {
      try {
        LogService.stream('AudioHandler', 'Auto-recovering previous audio stream: $recoveryUrl');
        final isLocalRec = recoveryUrl.startsWith('/') ||
            recoveryUrl.startsWith('file://') ||
            RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(recoveryUrl);
        if (isLocalRec) {
          await _player.setFilePath(
            _resolveFilePath(recoveryUrl),
            initialPosition: targetPosition,
            preload: true,
          ).timeout(const Duration(seconds: 8));
        } else {
          final isRecYt = recoveryUrl.contains('googlevideo.com') || recoveryUrl.contains('youtube.com');
          final recHeaders = isRecYt ? _headersForPlaybackUrl(recoveryUrl, true) : _proxyHeaders;
          await _player.setUrl(
            recoveryUrl,
            headers: recHeaders,
            initialPosition: targetPosition,
            preload: true,
          ).timeout(const Duration(seconds: 8));
        }
        await _restorePlaybackParameters();
        if (shouldPlay) {
          _triggerPlayNonBlocking();
        }
        _activeStreamUrl = recoveryUrl;
        _currentTrackActive = true;
      } catch (recErr) {
        LogService.w('AudioHandler', 'Stream auto-recovery failed: $recErr');
      }
    }

    _isSwappingStream = false;
    _completionHandled = false;
    return false;
  }

  @override
  Future<void> skipToNext() async {
    if (_onSkipNext != null) {
      await _onSkipNext!();
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (_onSkipPrevious != null) {
      await _onSkipPrevious!();
    }
  }

  @override
  Future<void> play() async {
    await _applyCorePlaybackParams();
    _triggerPlayNonBlocking();
    _syncWidget();
    unawaited(_restorePlaybackParameters(forceRebindEq: true));
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    _syncWidget();
  }

  @override
  Future<void> seek(Duration position) async {
    final targetSec = position.inMilliseconds / 1000.0;
    _skippedSegmentKeys.removeWhere((key) {
      final parts = key.split('_');
      final end = double.tryParse(parts.length > 1 ? parts[1] : parts[0]) ?? 0.0;
      return end > targetSec;
    });
    await _player.seek(position);
  }

  double _activeSpeed = 1.0;
  double _activePitch = 1.0;
  double _normalizationGain = 1.0;
  double _sleepFadeMultiplier = 1.0;
  double _crossfadeFadeMultiplier = 1.0;

  double get activePitch => _activePitch;
  double get normalizationGain => _normalizationGain;
  double get sleepFadeMultiplier => _sleepFadeMultiplier;
  String _activeRepeatMode = 'off';

  @override
  Future<void> setSpeed(double speed) async {
    _activeSpeed = speed.clamp(0.25, 3.0);
    await _player.setSpeed(_activeSpeed);
    await _scheduleDspSync(forceRebind: false);
    await _updateHeadroomGain();
  }

  Future<void> setPitch(double pitch) async {
    _activePitch = pitch.clamp(0.5, 2.0);
    try {
      await _player.setPitch(_activePitch).catchError((_) {});
    } catch (_) {}
    await _scheduleDspSync(forceRebind: false);
    await _updateHeadroomGain();
  }

  Future<void> setNormalizationGain(double gain) async {
    _normalizationGain = gain.clamp(0.2, 1.0);
    await _updateHeadroomGain();
  }

  Future<void> setSleepFadeMultiplier(double multiplier) async {
    _sleepFadeMultiplier = multiplier.clamp(0.0, 1.0);
    await _updateHeadroomGain();
  }

  Future<void> resetSleepFade() async {
    _sleepFadeMultiplier = 1.0;
    await _updateHeadroomGain();
  }

  bool _loudnessNormalizationEnabled = true;
  bool get loudnessNormalizationEnabled => _loudnessNormalizationEnabled;
  Future<void> setLoudnessNormalizationEnabled(bool enabled) async {
    _loudnessNormalizationEnabled = enabled;
    _normalizationGain = enabled ? 0.92 : 1.0;
    await _updateHeadroomGain();
    await _scheduleDspSync(forceRebind: false);
  }

  bool _skipSilenceEnabled = false;
  bool get skipSilenceEnabled => _skipSilenceEnabled;
  Future<void> setSkipSilenceEnabled(bool enabled) async {
    _skipSilenceEnabled = enabled;
    try {
      await _player.setSkipSilenceEnabled(enabled);
    } catch (_) {}
  }

  double _bassExciter = 0.0;
  double get bassExciter => _bassExciter;
  Future<void> setBassExciter(double val) async {
    _bassExciter = val.clamp(0.0, 1.0);
    await _scheduleDspSync(forceRebind: false);
  }

  double _spatializer = 0.0;
  double get spatializer => _spatializer;
  Future<void> setSpatializer(double val) async {
    _spatializer = val.clamp(0.0, 1.0);
    await _scheduleDspSync(forceRebind: false);
  }

  int _crossfadeSeconds = 0;
  bool _gaplessPlayback = true;
  bool get gaplessPlayback => _gaplessPlayback;

  Future<void> setCrossfadeSeconds(int seconds) async {
    _crossfadeSeconds = seconds.clamp(0, 12);
    if (_crossfadeSeconds == 0 && _crossfadeFadeMultiplier < 1.0) {
      _crossfadeFadeMultiplier = 1.0;
      await _updateHeadroomGain();
    }
  }

  Future<void> setGaplessPlayback(bool enabled) async {
    _gaplessPlayback = enabled;
  }

  Future<void> updateSongMediaItem(Song song) async {
    final current = mediaItem.value;
    if (current != null && current.id == song.id) {
      mediaItem.add(
        current.copyWith(
          title: song.title,
          artist: song.artist,
          artUri: _resolveImmediateArtUri(song.artworkUrl) ?? current.artUri,
        ),
      );
    }
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    switch (repeatMode) {
      case AudioServiceRepeatMode.none:
        await setPlayerRepeatMode('off');
        break;
      case AudioServiceRepeatMode.one:
        await setPlayerRepeatMode('one');
        break;
      case AudioServiceRepeatMode.all:
      case AudioServiceRepeatMode.group:
        await setPlayerRepeatMode('all');
        break;
    }
  }

  Future<void> setPlayerRepeatMode(String mode) async {
    _activeRepeatMode = mode;
    if (mode == 'one') {
      await _player.setLoopMode(LoopMode.one);
    } else {
      await _player.setLoopMode(LoopMode.off);
    }
    final serviceMode = mode == 'one'
        ? AudioServiceRepeatMode.one
        : (mode == 'all' ? AudioServiceRepeatMode.all : AudioServiceRepeatMode.none);
    playbackState.add(playbackState.value.copyWith(repeatMode: serviceMode));
  }

  Future<void> _applyCorePlaybackParams() async {
    try {
      await _player.setSpeed(_activeSpeed).catchError((_) {});
      await _player.setPitch(_activePitch).catchError((_) {});
    } catch (_) {}
    try {
      if (_activeRepeatMode == 'one') {
        await _player.setLoopMode(LoopMode.one).catchError((_) {});
      } else {
        await _player.setLoopMode(LoopMode.off).catchError((_) {});
      }
    } catch (_) {}
  }

  /// Re-applies active speed, loop, and DSP audio effects when a new audio source prepares
  /// while bounding DSP IPC wait so slow Android AudioEffect binder calls never stall playback.
  Future<void> _restorePlaybackParameters({bool forceRebindEq = false}) async {
    await _applyCorePlaybackParams();
    try {
      await _scheduleDspSync(forceRebind: forceRebindEq)
          .timeout(const Duration(milliseconds: 220), onTimeout: () {});
    } catch (_) {}
  }

  @override
  Future<void> onTaskRemoved() async {
    if (!_stopOnTaskRemoved && hasActiveBackgroundPlayback) {
      LogService.i(
        'AudioHandler',
        'Task removed from recents — keeping active playback running in background',
      );
      return;
    }
    LogService.i(
      'AudioHandler',
      'Task removed from recents (idle/paused or stopOnTaskRemoved=true) — stopping playback and foreground service',
    );
    await stop();
    await super.onTaskRemoved();
  }

  @override
  Future<void> onNotificationDeleted() async {
    LogService.i('AudioHandler', 'Media notification dismissed — stopping playback and foreground service');
    await stop();
    await super.onNotificationDeleted();
  }

  @override
  Future<void> stop() async {
    if (_isStopping) return;
    _isStopping = true;
    try {
      _playRequestId++;
      _swapRequestId++;
      _isReconnecting = false;
      _lastEqSyncedPlayRequestId = -1;
      _currentSong = null;
      _activeStreamUrl = null;
      _isSwappingStream = false;
      _currentTrackActive = false;
      _completionHandled = true;
      _crossfadeFadeMultiplier = 1.0;
      _sleepFadeMultiplier = 1.0;
      _isolationDspMode = null;
      await _updateHeadroomGain();
      _isSkippingSponsor = false;
      _activeSponsorSegments = [];
      _skippedSegmentKeys.clear();
      _onStopped?.call();
      mediaItem.add(null);
      playbackState.add(
        playbackState.value.copyWith(
          controls: [
            MediaControl.skipToPrevious,
            MediaControl.play,
            MediaControl.stop,
            MediaControl.skipToNext,
          ],
          processingState: AudioProcessingState.idle,
          playing: false,
        ),
      );
      try {
        final session = await AudioSession.instance;
        await session.setActive(false);
      } catch (_) {}
      try {
        await _player.stop();
      } catch (_) {}
      await super.stop();
      SineWidgetService.updateWidget(
        title: 'No Song Playing',
        artist: 'Tap to open Sine',
        isPlaying: false,
        force: true,
      );
    } finally {
      _isStopping = false;
    }
  }

}
