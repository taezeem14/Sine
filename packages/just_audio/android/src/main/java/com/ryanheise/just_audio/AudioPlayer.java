package com.ryanheise.just_audio;

import android.annotation.TargetApi;
import android.content.Context;
import android.media.AudioDeviceCallback;
import android.media.AudioDeviceInfo;
import android.media.AudioManager;
import android.media.audiofx.AudioEffect;
import android.media.audiofx.BassBoost;
import android.media.audiofx.Equalizer;
import android.media.audiofx.LoudnessEnhancer;
import android.media.audiofx.Virtualizer;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import androidx.media3.common.C;
import androidx.media3.common.Format;
import androidx.media3.common.audio.AudioProcessor;
import androidx.media3.common.audio.BaseAudioProcessor;
import androidx.media3.common.audio.SonicAudioProcessor;
import androidx.media3.exoplayer.DefaultLivePlaybackSpeedControl;
import androidx.media3.exoplayer.DefaultLoadControl;
import androidx.media3.exoplayer.DefaultRenderersFactory;
import androidx.media3.exoplayer.ExoPlaybackException;
import androidx.media3.exoplayer.LivePlaybackSpeedControl;
import androidx.media3.exoplayer.LoadControl;
import androidx.media3.common.MediaItem;
import androidx.media3.common.PlaybackException;
import androidx.media3.common.PlaybackParameters;
import androidx.media3.common.Player;
import androidx.media3.common.Player.PositionInfo;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.common.Timeline;
import androidx.media3.common.Tracks;
import androidx.media3.common.TrackSelectionParameters;
import androidx.media3.common.TrackSelectionParameters.AudioOffloadPreferences;
import androidx.media3.common.AudioAttributes;
import androidx.media3.exoplayer.NoSampleRenderer;
import androidx.media3.exoplayer.Renderer;
import androidx.media3.exoplayer.RenderersFactory;
import androidx.media3.exoplayer.audio.AudioRendererEventListener;
import androidx.media3.exoplayer.audio.AudioSink;
import androidx.media3.exoplayer.audio.DefaultAudioSink;
import androidx.media3.exoplayer.audio.MediaCodecAudioRenderer;
import androidx.media3.exoplayer.audio.SilenceSkippingAudioProcessor;
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector;
import androidx.media3.extractor.DefaultExtractorsFactory;
import androidx.media3.common.Metadata;
import androidx.media3.exoplayer.metadata.MetadataOutput;
import androidx.media3.extractor.metadata.icy.IcyHeaders;
import androidx.media3.extractor.metadata.icy.IcyInfo;
import androidx.media3.exoplayer.source.ClippingMediaSource; // Deprecated
// For some reason, this import triggers the [deprecation] warning, despite the
// warnings being suppressed at each use.
// import androidx.media3.exoplayer.source.ConcatenatingMediaSource; // Deprecated
import androidx.media3.exoplayer.source.MediaSource; // Deprecated
import androidx.media3.exoplayer.source.ProgressiveMediaSource; // Deprecated
import androidx.media3.exoplayer.source.ShuffleOrder;
import androidx.media3.exoplayer.source.ShuffleOrder.DefaultShuffleOrder;
import androidx.media3.exoplayer.source.SilenceMediaSource; // Deprecated
import androidx.media3.common.TrackGroup;
import androidx.media3.exoplayer.dash.DashMediaSource; // Deprecated
import androidx.media3.exoplayer.hls.HlsMediaSource; // Deprecated
import androidx.media3.exoplayer.trackselection.TrackSelectionArray;
import androidx.media3.datasource.DataSource;
import androidx.media3.datasource.DataSpec;
import androidx.media3.datasource.DefaultDataSource;
import androidx.media3.datasource.DefaultHttpDataSource;
import androidx.media3.datasource.HttpDataSource;
import androidx.media3.datasource.HttpUtil;
import androidx.media3.datasource.TransferListener;
import androidx.media3.common.MimeTypes;
import androidx.media3.common.util.Util;
import io.flutter.Log;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.EventChannel;
import io.flutter.plugin.common.EventChannel.EventSink;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.MethodChannel.MethodCallHandler;
import io.flutter.plugin.common.MethodChannel.Result;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashMap;
import java.util.Iterator;
import java.lang.ref.WeakReference;
import java.util.List;
import java.util.Map;
import java.util.Random;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

public class AudioPlayer implements MethodCallHandler, Player.Listener, MetadataOutput {
    public static final int ERROR_ABORT = 10000000;

    static final String TAG = "AudioPlayer";

    private static Random random = new Random();
    private static final List<WeakReference<AudioPlayer>> activePlayers = new ArrayList<WeakReference<AudioPlayer>>();
    private static volatile boolean sineNativeBassEnabled = false;
    private static volatile int sineNativeBassStrength = 0;
    private static volatile boolean sineVirtualizerEnabled = false;
    private static volatile int sineVirtualizerStrength = 0;
    private static volatile boolean sinePreferZeroPriorityEffects = false;
    private static volatile boolean sineHalDisableVirtualizer = false;
    // Process-level mirrors survive just_audio platform teardown/recreation on idle/error
    private static volatile Boolean sineEqEnabled = null;
    private static final Map<Short, Short> sineEqBandLevels = new HashMap<Short, Short>();
    private static volatile Boolean sineLoudnessEnabled = null;
    private static volatile Integer sineLoudnessGainMb = null;

    private final Context context;
    private final MethodChannel methodChannel;
    private final BetterEventChannel eventChannel;
    private final BetterEventChannel dataEventChannel;

    private ProcessingState processingState;
    private long updatePosition;
    private long updateTime;
    private long bufferedPosition;
    private Long seekPos;
    private Result prepareResult;
    private Result playResult;
    private Result seekResult;
    private Map<String, MediaSource> mediaSources = new HashMap<String, MediaSource>();
    private IcyInfo icyInfo;
    private IcyHeaders icyHeaders;
    private AudioAttributes pendingAudioAttributes;
    private LoadControl loadControl;
    private boolean offloadSchedulingEnabled;
    private AudioOffloadPreferences audioOffloadPreferences;
    private boolean useLazyPreparation;
    private LivePlaybackSpeedControl livePlaybackSpeedControl;
    private List<Object> rawAudioEffects;
    private List<AudioEffect> audioEffects = new ArrayList<AudioEffect>();
    private Map<String, AudioEffect> audioEffectsMap = new HashMap<String, AudioEffect>();
    // Persist live native DSP state across ExoPlayer audioSessionId changes (route/Bluetooth/track swaps)
    private Boolean savedEqEnabled = null;
    private final Map<Short, Short> savedEqBandLevels = new HashMap<Short, Short>();
    private Boolean savedLoudnessEnabled = null;
    private Integer savedLoudnessGainMb = null;
    private BassBoost sineBassBoost;
    @SuppressWarnings("deprecation")
    private Virtualizer sineVirtualizer;
    private Object sineAudioDeviceCallback;
    private int lastPlaylistLength = 0;
    private Map<String, Object> pendingPlaybackEvent;
    private int rendererDspFallbackLevel = 0;
    private List<MediaSource> lastPreparedMediaSources;
    private ShuffleOrder lastPreparedShuffleOrder;
    private Integer lastPreparedIndex;
    private final PreSonicHeadroomAudioProcessor preSonicHeadroomProcessor = new PreSonicHeadroomAudioProcessor();

    private ExoPlayer player;
    private Integer audioSessionId;
    private Integer errorCode;
    private String errorMessage;
    private Integer currentIndex;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Runnable bufferWatcher = new Runnable() {
        @Override
        public void run() {
            if (player == null) {
                return;
            }

            long newBufferedPosition = player.getBufferedPosition();
            if (newBufferedPosition != bufferedPosition) {
                // This method updates bufferedPosition.
                broadcastImmediatePlaybackEvent();
            }
            switch (player.getPlaybackState()) {
            case Player.STATE_BUFFERING:
                handler.postDelayed(this, 200);
                break;
            case Player.STATE_READY:
                if (player.getPlayWhenReady()) {
                    handler.postDelayed(this, 500);
                } else {
                    handler.postDelayed(this, 1000);
                }
                break;
            default:
                // Stop watching buffer
            }
        }
    };

    public AudioPlayer(
        final Context applicationContext,
        final BinaryMessenger messenger,
        final String id,
        Map<?, ?> audioLoadConfiguration,
        List<Object> rawAudioEffects,
        Map<?, ?> audioOffloadPreferences,
        Boolean offloadSchedulingEnabled,
        boolean useLazyPreparation
    ) {
        this.context = applicationContext;
        this.rawAudioEffects = rawAudioEffects;
        this.offloadSchedulingEnabled = offloadSchedulingEnabled != null ? offloadSchedulingEnabled : false;
        this.useLazyPreparation = useLazyPreparation;

        if (audioOffloadPreferences != null) {
            this.audioOffloadPreferences = new AudioOffloadPreferences.Builder()
                .setIsGaplessSupportRequired((Boolean)audioOffloadPreferences.get("isGaplessSupportRequired"))
                .setIsSpeedChangeSupportRequired((Boolean)audioOffloadPreferences.get("isSpeedChangeSupportRequired"))
                .setAudioOffloadMode((Integer)audioOffloadPreferences.get("audioOffloadMode"))
                .build();
        } else {
            final int offloadMode = offloadSchedulingEnabled
                ? AudioOffloadPreferences.AUDIO_OFFLOAD_MODE_ENABLED
                : AudioOffloadPreferences.AUDIO_OFFLOAD_MODE_DISABLED;
            this.audioOffloadPreferences = new AudioOffloadPreferences.Builder()
                .setIsGaplessSupportRequired(!offloadSchedulingEnabled)
                .setIsSpeedChangeSupportRequired(!offloadSchedulingEnabled)
                .setAudioOffloadMode(offloadMode)
                .build();
        }

        methodChannel = new MethodChannel(messenger, "com.ryanheise.just_audio.methods." + id);
        methodChannel.setMethodCallHandler(this);
        eventChannel = new BetterEventChannel(messenger, "com.ryanheise.just_audio.events." + id);
        dataEventChannel = new BetterEventChannel(messenger, "com.ryanheise.just_audio.data." + id);
        processingState = ProcessingState.idle;
        if (audioLoadConfiguration != null) {
            Map<?, ?> loadControlMap = (Map<?, ?>)audioLoadConfiguration.get("androidLoadControl");
            if (loadControlMap != null) {
                DefaultLoadControl.Builder builder = new DefaultLoadControl.Builder()
                    .setBufferDurationsMs(
                        (int)((getLong(loadControlMap.get("minBufferDuration")))/1000),
                        (int)((getLong(loadControlMap.get("maxBufferDuration")))/1000),
                        (int)((getLong(loadControlMap.get("bufferForPlaybackDuration")))/1000),
                        (int)((getLong(loadControlMap.get("bufferForPlaybackAfterRebufferDuration")))/1000)
                    )
                    .setPrioritizeTimeOverSizeThresholds((Boolean)loadControlMap.get("prioritizeTimeOverSizeThresholds"))
                    .setBackBuffer((int)((getLong(loadControlMap.get("backBufferDuration")))/1000), false);
                if (loadControlMap.get("targetBufferBytes") != null) {
                    builder.setTargetBufferBytes((Integer)loadControlMap.get("targetBufferBytes"));
                }
                loadControl = builder.build();
            }
            Map<?, ?> livePlaybackSpeedControlMap = (Map<?, ?>)audioLoadConfiguration.get("androidLivePlaybackSpeedControl");
            if (livePlaybackSpeedControlMap != null) {
                DefaultLivePlaybackSpeedControl.Builder builder = new DefaultLivePlaybackSpeedControl.Builder()
                    .setFallbackMinPlaybackSpeed((float)((double)((Double)livePlaybackSpeedControlMap.get("fallbackMinPlaybackSpeed"))))
                    .setFallbackMaxPlaybackSpeed((float)((double)((Double)livePlaybackSpeedControlMap.get("fallbackMaxPlaybackSpeed"))))
                    .setMinUpdateIntervalMs(((getLong(livePlaybackSpeedControlMap.get("minUpdateInterval")))/1000))
                    .setProportionalControlFactor((float)((double)((Double)livePlaybackSpeedControlMap.get("proportionalControlFactor"))))
                    .setMaxLiveOffsetErrorMsForUnitSpeed(((getLong(livePlaybackSpeedControlMap.get("maxLiveOffsetErrorForUnitSpeed")))/1000))
                    .setTargetLiveOffsetIncrementOnRebufferMs(((getLong(livePlaybackSpeedControlMap.get("targetLiveOffsetIncrementOnRebuffer")))/1000))
                    .setMinPossibleLiveOffsetSmoothingFactor((float)((double)((Double)livePlaybackSpeedControlMap.get("minPossibleLiveOffsetSmoothingFactor"))));
                livePlaybackSpeedControl = builder.build();
            }
        }
        if (sineEqEnabled != null) {
            this.savedEqEnabled = sineEqEnabled;
        }
        synchronized (sineEqBandLevels) {
            this.savedEqBandLevels.putAll(sineEqBandLevels);
        }
        if (sineLoudnessEnabled != null) {
            this.savedLoudnessEnabled = sineLoudnessEnabled;
        }
        if (sineLoudnessGainMb != null) {
            this.savedLoudnessGainMb = sineLoudnessGainMb;
        }
        synchronized (activePlayers) {
            activePlayers.add(new WeakReference<AudioPlayer>(this));
        }
    }

    private void startWatchingBuffer() {
        handler.removeCallbacks(bufferWatcher);
        handler.post(bufferWatcher);
    }

    private void setAudioSessionId(int audioSessionId) {
        if (audioSessionId == C.AUDIO_SESSION_ID_UNSET) {
            this.audioSessionId = null;
        } else {
            this.audioSessionId = audioSessionId;
        }
        clearAudioEffects();
        final boolean allowEnableEffectsNow =
            rendererDspFallbackLevel < 2 &&
            (processingState != ProcessingState.idle || (player != null && player.getPlayWhenReady()));
        if (this.audioSessionId != null && rawAudioEffects != null && rendererDspFallbackLevel < 2) {
            for (Object rawAudioEffect : rawAudioEffects) {
                Map<?, ?> json = (Map<?, ?>)rawAudioEffect;
                String type = (String)json.get("type");
                if ("AndroidLoudnessEnhancer".equals(type) && rendererDspFallbackLevel >= 1) {
                    continue;
                }
                AudioEffect audioEffect = decodeAudioEffect(rawAudioEffect, this.audioSessionId);
                if (audioEffect == null) {
                    continue;
                }
                audioEffects.add(audioEffect);
                audioEffectsMap.put(type, audioEffect);
                try {
                    if ("AndroidEqualizer".equals(type) && audioEffect instanceof Equalizer) {
                        Equalizer eq = (Equalizer) audioEffect;
                        boolean shouldEnable = savedEqEnabled != null
                            ? savedEqEnabled
                            : Boolean.TRUE.equals(json.get("enabled"));
                        if (allowEnableEffectsNow && shouldEnable) {
                            eq.setEnabled(true);
                            applySavedBandsToEqualizer(eq);
                        }
                    } else if ("AndroidLoudnessEnhancer".equals(type) && audioEffect instanceof LoudnessEnhancer) {
                        LoudnessEnhancer le = (LoudnessEnhancer) audioEffect;
                        if (savedLoudnessGainMb != null) {
                            le.setTargetGain(savedLoudnessGainMb);
                        }
                        boolean shouldEnable = savedLoudnessEnabled != null
                            ? savedLoudnessEnabled
                            : Boolean.TRUE.equals(json.get("enabled"));
                        if (allowEnableEffectsNow && shouldEnable && savedLoudnessGainMb != null && savedLoudnessGainMb > 0) {
                            le.setEnabled(true);
                        }
                    } else if (allowEnableEffectsNow && Boolean.TRUE.equals(json.get("enabled"))) {
                        audioEffect.setEnabled(true);
                    }
                } catch (Throwable e) {
                    Log.w(TAG, "Failed restoring audio effect state for " + type + ": " + e);
                }
            }
        }
        if (allowEnableEffectsNow) {
            applySineNativeDsp();
        }
        enqueuePlaybackEvent();
    }

    @Override
    public void onAudioSessionIdChanged(int audioSessionId) {
        setAudioSessionId(audioSessionId);
        broadcastPendingPlaybackEvent();
    }

    @Override
    public void onMetadata(Metadata metadata) {
        for (int i = 0; i < metadata.length(); i++) {
            final Metadata.Entry entry = metadata.get(i);
            if (entry instanceof IcyInfo) {
                icyInfo = (IcyInfo) entry;
                broadcastImmediatePlaybackEvent();
            }
        }
    }

    @Override
    public void onTracksChanged(Tracks tracks) {
        for (int i = 0; i < tracks.getGroups().size(); i++) {
            TrackGroup trackGroup = tracks.getGroups().get(i).getMediaTrackGroup();

            for (int j = 0; j < trackGroup.length; j++) {
                Metadata metadata = trackGroup.getFormat(j).metadata;

                if (metadata != null) {
                    for (int k = 0; k < metadata.length(); k++) {
                        final Metadata.Entry entry = metadata.get(k);
                        if (entry instanceof IcyHeaders) {
                            icyHeaders = (IcyHeaders) entry;
                            broadcastImmediatePlaybackEvent();
                        }
                    }
                }
            }
        }
    }

    private boolean updatePositionIfChanged() {
        if (player == null) return false;
        if (!player.getPlayWhenReady() || processingState != ProcessingState.ready) {
            if (getCurrentPosition() == updatePosition) return false;
        }
        updatePosition = getCurrentPosition();
        updateTime = System.currentTimeMillis();
        return true;
    }

    private void updatePosition() {
        updatePosition = getCurrentPosition();
        updateTime = System.currentTimeMillis();
    }

    @Override
    public void onPositionDiscontinuity(PositionInfo oldPosition, PositionInfo newPosition, int reason) {
        updatePosition();
        switch (reason) {
        case Player.DISCONTINUITY_REASON_AUTO_TRANSITION:
        case Player.DISCONTINUITY_REASON_SEEK:
            updateCurrentIndex();
            break;
        }
        broadcastImmediatePlaybackEvent();
    }

    @Override
    public void onTimelineChanged(Timeline timeline, int reason) {
        if (updateCurrentIndex()) {
            broadcastImmediatePlaybackEvent();
        }
        if (player.getPlaybackState() == Player.STATE_ENDED) {
            try {
                if (player.getPlayWhenReady()) {
                    if (lastPlaylistLength == 0 && player.getMediaItemCount() > 0) {
                        player.seekTo(0, 0L);
                    } else if (player.hasNextMediaItem()) {
                        player.seekToNextMediaItem();
                    }
                } else {
                    if (player.getCurrentMediaItemIndex() < player.getMediaItemCount()) {
                        player.seekTo(player.getCurrentMediaItemIndex(), 0L);
                    }
                }
            } catch (Exception e) {
                e.printStackTrace();
            }
        }
        lastPlaylistLength = player.getMediaItemCount();
    }

    private boolean updateCurrentIndex() {
        Integer newIndex = player.getCurrentMediaItemIndex();
        // newIndex is never null.
        // currentIndex is sometimes null.
        if (!newIndex.equals(currentIndex)) {
            currentIndex = newIndex;
            return true;
        }
        return false;
    }

    @Override
    public void onPlaybackStateChanged(int playbackState) {
        switch (playbackState) {
        case Player.STATE_READY:
            if (player.getPlayWhenReady()) {
                updatePosition();
                scheduleDeferredDspSync(false);
            }
            processingState = ProcessingState.ready;
            errorCode = null;
            errorMessage = null;
            broadcastImmediatePlaybackEvent();
            if (prepareResult != null) {
                Map<String, Object> response = new HashMap<>();
                response.put("duration", getDuration() == C.TIME_UNSET ? null : (1000 * getDuration()));
                prepareResult.success(response);
                prepareResult = null;
                if (pendingAudioAttributes != null) {
                    player.setAudioAttributes(pendingAudioAttributes, false);
                    pendingAudioAttributes = null;
                }
            }
            if (seekResult != null) {
                completeSeek();
            }
            break;
        case Player.STATE_BUFFERING:
            updatePositionIfChanged();
            if (processingState != ProcessingState.buffering && processingState != ProcessingState.loading) {
                processingState = ProcessingState.buffering;
                errorCode = null;
                errorMessage = null;
                broadcastImmediatePlaybackEvent();
            }
            startWatchingBuffer();
            break;
        case Player.STATE_ENDED:
            if (processingState != ProcessingState.completed) {
                updatePosition();
                processingState = ProcessingState.completed;
                errorCode = null;
                errorMessage = null;
                broadcastImmediatePlaybackEvent();
            }
            if (prepareResult != null) {
                Map<String, Object> response = new HashMap<>();
                response.put("duration", getDuration() == C.TIME_UNSET ? null : (1000 * getDuration()));
                prepareResult.success(response);
                prepareResult = null;
                if (pendingAudioAttributes != null) {
                    player.setAudioAttributes(pendingAudioAttributes, false);
                    pendingAudioAttributes = null;
                }
            }
            if (playResult != null) {
                playResult.success(new HashMap<String, Object>());
                playResult = null;
            }
            break;
        }
    }

    private void scheduleDeferredDspSync(final boolean forceRebind) {
        handler.post(() -> {
            if (player != null && rendererDspFallbackLevel < 2 &&
                (player.getPlayWhenReady() || processingState == ProcessingState.ready)) {
                ensureEqAndLoudnessIntegrity(forceRebind);
                applySineNativeDsp();
            }
        });
    }

    @SuppressWarnings("deprecation")
    private boolean isAnySineDspActive() {
        return Boolean.TRUE.equals(savedEqEnabled)
            || Boolean.TRUE.equals(savedLoudnessEnabled)
            || sineNativeBassEnabled
            || sineVirtualizerEnabled
            || !audioEffects.isEmpty()
            || sineBassBoost != null
            || sineVirtualizer != null;
    }

    @Override
    public void onPlayerError(PlaybackException error) {
        if (error instanceof ExoPlaybackException) {
            final ExoPlaybackException exoError = (ExoPlaybackException)error;
            switch (exoError.type) {
            case ExoPlaybackException.TYPE_SOURCE:
                Log.e(TAG, "TYPE_SOURCE: " + exoError.getSourceException().getMessage());
                break;

            case ExoPlaybackException.TYPE_RENDERER:
                Log.e(TAG, "TYPE_RENDERER: " + exoError.getRendererException().getMessage());
                if (player != null && lastPreparedMediaSources != null && !lastPreparedMediaSources.isEmpty()
                        && rendererDspFallbackLevel < 2 && isAnySineDspActive()) {
                    long resumePos = 0L;
                    try {
                        long pos = player.getCurrentPosition();
                        if (pos > 0 && pos != C.TIME_UNSET) {
                            resumePos = pos;
                        }
                    } catch (Throwable ignored) {}
                    rendererDspFallbackLevel++;
                    Log.w(TAG, "Recovering from TYPE_RENDERER with DSP fallback level " + rendererDspFallbackLevel);
                    if (rendererDspFallbackLevel == 1) {
                        sinePreferZeroPriorityEffects = true;
                        sineHalDisableVirtualizer = true;
                        releaseSineNativeDsp();
                        removeAudioEffectByType("AndroidLoudnessEnhancer");
                        ensureEqAndLoudnessIntegrity(true);
                    } else {
                        clearAudioEffects();
                    }
                    try {
                        int windowIndex = currentIndex != null
                            ? currentIndex
                            : (lastPreparedIndex != null ? lastPreparedIndex : 0);
                        if (windowIndex < 0 || windowIndex >= lastPreparedMediaSources.size()) {
                            windowIndex = 0;
                        }
                        processingState = ProcessingState.loading;
                        errorCode = null;
                        errorMessage = null;
                        enqueuePlaybackEvent();
                        player.stop();
                        player.setMediaSources(lastPreparedMediaSources, windowIndex, resumePos);
                        if (lastPreparedShuffleOrder != null) {
                            player.setShuffleOrder(lastPreparedShuffleOrder);
                        }
                        player.prepare();
                        player.setPlayWhenReady(true);
                        broadcastImmediatePlaybackEvent();
                        return;
                    } catch (Throwable recErr) {
                        Log.w(TAG, "DSP fallback recovery prepare failed: " + recErr);
                    }
                }
                break;

            case ExoPlaybackException.TYPE_UNEXPECTED:
                Log.e(TAG, "TYPE_UNEXPECTED: " + exoError.getUnexpectedException().getMessage());
                break;

            default:
                Log.e(TAG, "default ExoPlaybackException: " + exoError.getUnexpectedException().getMessage());
            }
            // TODO: send both errorCode and type
            sendError(exoError.type, exoError.getMessage(), mapOf("index", currentIndex));
        } else {
            Log.e(TAG, "default PlaybackException: " + error.getMessage());
            sendError(error.errorCode, error.getMessage(), mapOf("index", currentIndex));
        }
    }

    private void completeSeek() {
        seekPos = null;
        seekResult.success(new HashMap<String, Object>());
        seekResult = null;
    }

    @Override
    public void onMethodCall(final MethodCall call, final Result result) {
        ensurePlayerInitialized();

        try {
            switch (call.method) {
            case "load":
                Long initialPosition = getLong(call.argument("initialPosition"));
                Integer initialIndex = call.argument("initialIndex");
                Map<?, ?> audioSourceMap = call.argument("audioSource");
                MediaSource[] children = getAudioSourcesArray(audioSourceMap.get("children"));
                ShuffleOrder shuffleOrder = decodeShuffleOrder(mapGet(audioSourceMap, "shuffleOrder"));
                load(Arrays.asList(children), shuffleOrder,
                        initialPosition == null ? C.TIME_UNSET : initialPosition / 1000,
                        initialIndex, result);
                break;
            case "play":
                play(result);
                break;
            case "pause":
                pause();
                result.success(new HashMap<String, Object>());
                break;
            case "setVolume":
                setVolume((float) ((double) ((Double) call.argument("volume"))));
                result.success(new HashMap<String, Object>());
                break;
            case "setSpeed":
                setSpeed((float) ((double) ((Double) call.argument("speed"))));
                result.success(new HashMap<String, Object>());
                break;
            case "setPitch":
                setPitch((float) ((double) ((Double) call.argument("pitch"))));
                result.success(new HashMap<String, Object>());
                break;
            case "setSkipSilence":
                setSkipSilenceEnabled((Boolean) call.argument("enabled"));
                result.success(new HashMap<String, Object>());
                break;
            case "setLoopMode":
                setLoopMode((Integer) call.argument("loopMode"));
                result.success(new HashMap<String, Object>());
                break;
            case "setShuffleMode":
                setShuffleModeEnabled((Integer) call.argument("shuffleMode") == 1);
                result.success(new HashMap<String, Object>());
                break;
            case "setShuffleOrder":
                setShuffleOrder(call.argument("audioSource"));
                result.success(new HashMap<String, Object>());
                break;
            case "setAutomaticallyWaitsToMinimizeStalling":
                result.success(new HashMap<String, Object>());
                break;
            case "setCanUseNetworkResourcesForLiveStreamingWhilePaused":
                result.success(new HashMap<String, Object>());
                break;
            case "setPreferredPeakBitRate":
                result.success(new HashMap<String, Object>());
                break;
            case "seek":
                Long position = getLong(call.argument("position"));
                Integer index = call.argument("index");
                seek(position == null ? C.TIME_UNSET : position / 1000, index, result);
                break;
            case "concatenatingInsertAll":
                if (((String)call.argument("id")).length() == 0) {
                    player.addMediaSources(call.argument("index"), getAudioSources(call.argument("children"))); 
                    player.setShuffleOrder(decodeShuffleOrder(call.argument("shuffleOrder")));
                    result.success(new HashMap<String, Object>());
                } else {
                    concatenating(call.argument("id"))
                        .addMediaSources(call.argument("index"), getAudioSources(call.argument("children")), handler, () -> result.success(new HashMap<String, Object>()));
                    concatenating(call.argument("id"))
                        .setShuffleOrder(decodeShuffleOrder(call.argument("shuffleOrder")));
                }
                break;
            case "concatenatingRemoveRange":
                if (((String)call.argument("id")).length() == 0) {
                    player.removeMediaItems(call.argument("startIndex"), call.argument("endIndex"));
                    player.setShuffleOrder(decodeShuffleOrder(call.argument("shuffleOrder")));
                    result.success(new HashMap<String, Object>());
                } else {
                    concatenating(call.argument("id"))
                        .removeMediaSourceRange(call.argument("startIndex"), call.argument("endIndex"), handler, () -> result.success(new HashMap<String, Object>()));
                    concatenating(call.argument("id"))
                        .setShuffleOrder(decodeShuffleOrder(call.argument("shuffleOrder")));
                }
                break;
            case "concatenatingMove":
                if (((String)call.argument("id")).length() == 0) {
                    player.moveMediaItem(call.argument("currentIndex"), call.argument("newIndex"));
                    player.setShuffleOrder(decodeShuffleOrder(call.argument("shuffleOrder")));
                    result.success(new HashMap<String, Object>());
                } else {
                    concatenating(call.argument("id"))
                        .moveMediaSource(call.argument("currentIndex"), call.argument("newIndex"), handler, () -> result.success(new HashMap<String, Object>()));
                    concatenating(call.argument("id"))
                        .setShuffleOrder(decodeShuffleOrder(call.argument("shuffleOrder")));
                }
                break;
            case "setAndroidAudioAttributes":
                setAudioAttributes(call.argument("contentType"), call.argument("flags"), call.argument("usage"));
                result.success(new HashMap<String, Object>());
                break;
            case "audioEffectSetEnabled":
                audioEffectSetEnabled(call.argument("type"), call.argument("enabled"));
                result.success(new HashMap<String, Object>());
                break;
            case "androidLoudnessEnhancerSetTargetGain":
                loudnessEnhancerSetTargetGain(call.argument("targetGain"));
                result.success(new HashMap<String, Object>());
                break;
            case "androidEqualizerGetParameters":
                result.success(equalizerAudioEffectGetParameters());
                break;
            case "androidEqualizerBandSetGain":
                equalizerBandSetGain(call.argument("bandIndex"), call.argument("gain"));
                result.success(new HashMap<String, Object>());
                break;
            default:
                result.notImplemented();
                break;
            }
        } catch (IllegalStateException e) {
            e.printStackTrace();
            result.error("Illegal state: " + e.getMessage(), e.toString(), null);
        } catch (Exception e) {
            e.printStackTrace();
            result.error("Error: " + e, e.toString(), null);
        } finally {
            broadcastPendingPlaybackEvent();
        }
    }

    private ShuffleOrder decodeShuffleOrder(List<Integer> indexList) {
        int[] shuffleIndices = new int[indexList.size()];
        for (int i = 0; i < shuffleIndices.length; i++) {
            shuffleIndices[i] = indexList.get(i);
        }
        return new DefaultShuffleOrder(shuffleIndices, random.nextLong());
    }

    @SuppressWarnings("deprecation")
    private androidx.media3.exoplayer.source.ConcatenatingMediaSource concatenating(final Object index) {
        return (androidx.media3.exoplayer.source.ConcatenatingMediaSource)mediaSources.get((String)index);
    }

    @SuppressWarnings("deprecation")
    private void setShuffleOrder(final Object json) {
        Map<?, ?> map = (Map<?, ?>)json;
        String id = mapGet(map, "id");
        MediaSource mediaSource = mediaSources.get(id);
        if (mediaSource == null) return;
        switch ((String)mapGet(map, "type")) {
        case "concatenating":
            androidx.media3.exoplayer.source.ConcatenatingMediaSource concatenatingMediaSource = (androidx.media3.exoplayer.source.ConcatenatingMediaSource)mediaSource;
            concatenatingMediaSource.setShuffleOrder(decodeShuffleOrder(mapGet(map, "shuffleOrder")));
            List<Object> children = mapGet(map, "children");
            for (Object child : children) {
                setShuffleOrder(child);
            }
            break;
        case "looping":
            setShuffleOrder(mapGet(map, "child"));
            break;
        }
    }

    private MediaSource getAudioSource(final Object json) {
        Map<?, ?> map = (Map<?, ?>)json;
        String id = (String)map.get("id");
        MediaSource mediaSource = mediaSources.get(id);
        if (mediaSource == null) {
            mediaSource = decodeAudioSource(map);
            mediaSources.put(id, mediaSource);
        }
        return mediaSource;
    }

    private DefaultExtractorsFactory buildExtractorsFactory(Map<?, ?> options) {
        DefaultExtractorsFactory extractorsFactory = new DefaultExtractorsFactory();
        boolean constantBitrateSeekingEnabled = true;
        boolean constantBitrateSeekingAlwaysEnabled = false;
        int mp3Flags = 0;
        if (options != null) {
            Map<?, ?> androidExtractorOptions = (Map<?, ?>)options.get("androidExtractorOptions");
            if (androidExtractorOptions != null) {
                constantBitrateSeekingEnabled = (Boolean)androidExtractorOptions.get("constantBitrateSeekingEnabled");
                constantBitrateSeekingAlwaysEnabled = (Boolean)androidExtractorOptions.get("constantBitrateSeekingAlwaysEnabled");
                mp3Flags = (Integer)androidExtractorOptions.get("mp3Flags");
            }
        }
        extractorsFactory.setConstantBitrateSeekingEnabled(constantBitrateSeekingEnabled);
        extractorsFactory.setConstantBitrateSeekingAlwaysEnabled(constantBitrateSeekingAlwaysEnabled);
        extractorsFactory.setMp3ExtractorFlags(mp3Flags);
        return extractorsFactory;
    }

    @SuppressWarnings("deprecation")
    private MediaSource decodeAudioSource(final Object json) {
        Map<?, ?> map = (Map<?, ?>)json;
        String id = (String)map.get("id");
        switch ((String)map.get("type")) {
        case "progressive":
            return new ProgressiveMediaSource.Factory(buildDataSourceFactory(mapGet(map, "headers")), buildExtractorsFactory(mapGet(map, "options")))
                    .createMediaSource(new MediaItem.Builder()
                            .setUri(Uri.parse((String)map.get("uri")))
                            .setTag(id)
                            .build());
        case "dash":
            return new DashMediaSource.Factory(buildDataSourceFactory(mapGet(map, "headers")))
                    .createMediaSource(new MediaItem.Builder()
                            .setUri(Uri.parse((String)map.get("uri")))
                            .setMimeType(MimeTypes.APPLICATION_MPD)
                            .setTag(id)
                            .build());
        case "hls":
            return new HlsMediaSource.Factory(buildDataSourceFactory(mapGet(map, "headers")))
                    .createMediaSource(new MediaItem.Builder()
                            .setUri(Uri.parse((String)map.get("uri")))
                            .setMimeType(MimeTypes.APPLICATION_M3U8)
                            .build());
        case "silence":
            return new SilenceMediaSource.Factory()
                    .setDurationUs(getLong(map.get("duration")))
                    .setTag(id)
                    .createMediaSource();
        case "concatenating":
            return new androidx.media3.exoplayer.source.ConcatenatingMediaSource(
                    false, // isAtomic
                    (Boolean)map.get("useLazyPreparation"),
                    decodeShuffleOrder(mapGet(map, "shuffleOrder")),
                    getAudioSourcesArray(map.get("children")));
        case "clipping":
            Long start = getLong(map.get("start"));
            Long end = getLong(map.get("end"));
            return new ClippingMediaSource(getAudioSource(map.get("child")),
                    start != null ? start : 0,
                    end != null ? end : C.TIME_END_OF_SOURCE);
        case "looping":
            Integer count = (Integer)map.get("count");
            MediaSource looperChild = getAudioSource(map.get("child"));
            MediaSource[] looperChildren = new MediaSource[count];
            for (int i = 0; i < looperChildren.length; i++) {
                looperChildren[i] = looperChild;
            }
            return new androidx.media3.exoplayer.source.ConcatenatingMediaSource(looperChildren);
        default:
            throw new IllegalArgumentException("Unknown AudioSource type: " + map.get("type"));
        }
    }

    private MediaSource[] getAudioSourcesArray(final Object json) {
        List<MediaSource> mediaSources = getAudioSources(json);
        MediaSource[] mediaSourcesArray = new MediaSource[mediaSources.size()];
        mediaSources.toArray(mediaSourcesArray);
        return mediaSourcesArray;
    }

    private List<MediaSource> getAudioSources(final Object json) {
        if (!(json instanceof List)) throw new RuntimeException("List expected: " + json);
        List<?> audioSources = (List<?>)json;
        List<MediaSource> mediaSources = new ArrayList<MediaSource>();
        for (int i = 0 ; i < audioSources.size(); i++) {
            mediaSources.add(getAudioSource(audioSources.get(i)));
        }
        return mediaSources;
    }

    private AudioEffect decodeAudioEffect(final Object json, int audioSessionId) {
        Map<?, ?> map = (Map<?, ?>)json;
        String type = (String)map.get("type");
        try {
            switch (type) {
            case "AndroidLoudnessEnhancer":
                if (Build.VERSION.SDK_INT < 19)
                    throw new RuntimeException("AndroidLoudnessEnhancer requires minSdkVersion >= 19");
                int targetGain = (int)Math.round((((Double)map.get("targetGain")) * 100.0)); // target gain needs to be provided in milliBel, the user provides the value in deciBel
                LoudnessEnhancer loudnessEnhancer = new LoudnessEnhancer(audioSessionId);
                loudnessEnhancer.setTargetGain(targetGain);
                return loudnessEnhancer;
            case "AndroidEqualizer":
                // Prefer elevated priority unless HAL fallback requested priority 0
                if (!sinePreferZeroPriorityEffects) {
                    try {
                        return new Equalizer(1000, audioSessionId);
                    } catch (Throwable ignored) {}
                }
                return new Equalizer(0, audioSessionId);
            default:
                throw new IllegalArgumentException("Unknown AudioEffect type: " + map.get("type"));
            }
        } catch (Throwable e) {
            Log.e(TAG, "Error creating AudioEffect " + type + " on session " + audioSessionId + ": " + e);
            return null;
        }
    }

    private void clearAudioEffects() {
        for (Iterator<AudioEffect> it = audioEffects.iterator(); it.hasNext();) {
            AudioEffect audioEffect = it.next();
            safeReleaseAudioEffect(audioEffect);
            it.remove();
        }
        audioEffectsMap.clear();
        releaseSineNativeDsp();
    }

    public static synchronized void setSineDspTuning(
        boolean bassEnabled,
        int bassStrength,
        boolean virtualizerEnabled,
        int virtualizerStrength
    ) {
        setSineDspTuning(bassEnabled, bassStrength, virtualizerEnabled, virtualizerStrength, false);
    }

    public static synchronized void setSineDspTuning(
        boolean bassEnabled,
        int bassStrength,
        boolean virtualizerEnabled,
        int virtualizerStrength,
        final boolean forceRebind
    ) {
        sineNativeBassEnabled = bassEnabled;
        sineNativeBassStrength = Math.max(0, Math.min(1000, bassStrength));
        sineVirtualizerEnabled = virtualizerEnabled;
        sineVirtualizerStrength = Math.max(0, Math.min(1000, virtualizerStrength));

        final List<AudioPlayer> snapshot = new ArrayList<AudioPlayer>();
        synchronized (activePlayers) {
            for (Iterator<WeakReference<AudioPlayer>> it = activePlayers.iterator(); it.hasNext();) {
                AudioPlayer ref = it.next().get();
                if (ref == null) {
                    it.remove();
                } else {
                    snapshot.add(ref);
                }
            }
        }
        for (final AudioPlayer ap : snapshot) {
            ap.handler.post(() -> {
                if (forceRebind) {
                    ap.ensureEqAndLoudnessIntegrity(true);
                }
                ap.applySineNativeDsp();
            });
        }
    }

    private void safeReleaseAudioEffect(AudioEffect effect) {
        if (effect == null) return;
        try {
            effect.setEnabled(false);
        } catch (Throwable ignored) {
        }
        try {
            effect.release();
        } catch (Throwable ignored) {
        }
    }

    private boolean hasRawEffectType(String type) {
        if (rawAudioEffects == null) return false;
        for (Object raw : rawAudioEffects) {
            if (raw instanceof Map && type.equals(((Map<?, ?>) raw).get("type"))) {
                return true;
            }
        }
        return false;
    }

    private boolean isRawEffectEnabled(String type) {
        if (rawAudioEffects == null) return false;
        for (Object raw : rawAudioEffects) {
            if (raw instanceof Map) {
                Map<?, ?> m = (Map<?, ?>) raw;
                if (type.equals(m.get("type"))) {
                    return Boolean.TRUE.equals(m.get("enabled"));
                }
            }
        }
        return false;
    }

    private void applySavedBandsToEqualizer(Equalizer eq) {
        if (eq == null) return;
        try {
            short[] range = eq.getBandLevelRange();
            if (range == null || range.length < 2) return;
            short minMb = range[0];
            short maxMb = range[1];
            short numBands = eq.getNumberOfBands();
            for (Map.Entry<Short, Short> entry : savedEqBandLevels.entrySet()) {
                short bandIdx = entry.getKey();
                if (bandIdx >= 0 && bandIdx < numBands) {
                    short clamped = (short) Math.max(minMb, Math.min(maxMb, entry.getValue()));
                    try {
                        eq.setBandLevel(bandIdx, clamped);
                    } catch (Throwable ignored) {}
                }
            }
        } catch (Throwable e) {
            Log.w(TAG, "applySavedBandsToEqualizer skipped cleanly: " + e);
        }
    }

    private Equalizer createEqualizerEffect(int sessionId) {
        if (!sinePreferZeroPriorityEffects) {
            try {
                return new Equalizer(1000, sessionId);
            } catch (Throwable ignored) {}
        }
        try {
            return new Equalizer(0, sessionId);
        } catch (Throwable e) {
            Log.w(TAG, "Equalizer unavailable on session " + sessionId + ": " + e);
            return null;
        }
    }

    private void removeAudioEffectByType(String type) {
        AudioEffect old = audioEffectsMap.remove(type);
        if (old != null) {
            audioEffects.remove(old);
            safeReleaseAudioEffect(old);
        }
    }

    private void ensureEqAndLoudnessIntegrity(boolean forceRecreateOnControlLoss) {
        if (audioSessionId == null || audioSessionId == 0 || rendererDspFallbackLevel >= 2) {
            return;
        }
        final int sessionId = audioSessionId;
        final boolean isPlaybackActiveOrPrepared =
            processingState != ProcessingState.idle || (player != null && player.getPlayWhenReady());

        if (hasRawEffectType("AndroidEqualizer") || audioEffectsMap.containsKey("AndroidEqualizer")) {
            final boolean targetEqEnabled = savedEqEnabled != null
                ? savedEqEnabled
                : isRawEffectEnabled("AndroidEqualizer");
            AudioEffect existing = audioEffectsMap.get("AndroidEqualizer");
            boolean recreate = !(existing instanceof Equalizer);
            if (!recreate) {
                Equalizer eq = (Equalizer) existing;
                try {
                    boolean hasCtrl = eq.hasControl();
                    boolean curEnabled = eq.getEnabled();
                    if (forceRecreateOnControlLoss && !hasCtrl) {
                        recreate = true;
                    } else if (!targetEqEnabled) {
                        if (curEnabled) {
                            eq.setEnabled(false);
                        }
                    } else if (isPlaybackActiveOrPrepared) {
                        if (curEnabled != targetEqEnabled || (forceRecreateOnControlLoss && targetEqEnabled)) {
                            int status = eq.setEnabled(targetEqEnabled);
                            if (status != AudioEffect.SUCCESS) {
                                recreate = true;
                            }
                        }
                        if (!recreate) {
                            applySavedBandsToEqualizer(eq);
                        }
                    }
                } catch (Throwable ignored) {
                    recreate = true;
                }
            }
            if (recreate) {
                try {
                    removeAudioEffectByType("AndroidEqualizer");
                    Equalizer fresh = createEqualizerEffect(sessionId);
                    if (fresh != null) {
                        audioEffects.add(fresh);
                        audioEffectsMap.put("AndroidEqualizer", fresh);
                        if (targetEqEnabled && isPlaybackActiveOrPrepared) {
                            int st = fresh.setEnabled(true);
                            if (st != AudioEffect.SUCCESS) {
                                sinePreferZeroPriorityEffects = true;
                            }
                            applySavedBandsToEqualizer(fresh);
                        } else if (!targetEqEnabled) {
                            fresh.setEnabled(false);
                        }
                    }
                } catch (Throwable e) {
                    Log.w(TAG, "Failed recreating Equalizer on session " + sessionId + ": " + e);
                }
            }
        }

        if (Build.VERSION.SDK_INT >= 19
                && (hasRawEffectType("AndroidLoudnessEnhancer") || audioEffectsMap.containsKey("AndroidLoudnessEnhancer"))) {
            final boolean targetLoud = rendererDspFallbackLevel < 1 && (savedLoudnessEnabled != null
                ? savedLoudnessEnabled
                : isRawEffectEnabled("AndroidLoudnessEnhancer"));
            final boolean shouldAttachLoudness =
                targetLoud && isPlaybackActiveOrPrepared && savedLoudnessGainMb != null && savedLoudnessGainMb > 0;
            if (!shouldAttachLoudness) {
                removeAudioEffectByType("AndroidLoudnessEnhancer");
                return;
            }
            AudioEffect existing = audioEffectsMap.get("AndroidLoudnessEnhancer");
            boolean recreate = !(existing instanceof LoudnessEnhancer);
            if (!recreate) {
                LoudnessEnhancer le = (LoudnessEnhancer) existing;
                try {
                    boolean hasCtrl = le.hasControl();
                    boolean curEnabled = le.getEnabled();
                    if (forceRecreateOnControlLoss && !hasCtrl) {
                        recreate = true;
                    } else {
                        le.setTargetGain(savedLoudnessGainMb);
                        if (!curEnabled || forceRecreateOnControlLoss) {
                            int status = le.setEnabled(true);
                            if (status != AudioEffect.SUCCESS) {
                                recreate = true;
                            }
                        }
                    }
                } catch (Throwable ignored) {
                    recreate = true;
                }
            }
            if (recreate) {
                try {
                    removeAudioEffectByType("AndroidLoudnessEnhancer");
                    LoudnessEnhancer fresh = new LoudnessEnhancer(sessionId);
                    audioEffects.add(fresh);
                    audioEffectsMap.put("AndroidLoudnessEnhancer", fresh);
                    fresh.setTargetGain(savedLoudnessGainMb);
                    int st = fresh.setEnabled(true);
                    if (st != AudioEffect.SUCCESS) {
                        removeAudioEffectByType("AndroidLoudnessEnhancer");
                    }
                } catch (Throwable e) {
                    removeAudioEffectByType("AndroidLoudnessEnhancer");
                    Log.w(TAG, "Failed recreating LoudnessEnhancer on session " + sessionId + ": " + e);
                }
            }
        }
    }

    @SuppressWarnings("deprecation")
    private void applySineNativeDsp() {
        if (audioSessionId == null || audioSessionId == 0 || rendererDspFallbackLevel >= 1) {
            releaseSineNativeDsp();
            return;
        }
        final boolean isPlaybackActiveOrPrepared =
            processingState != ProcessingState.idle || (player != null && player.getPlayWhenReady());
        if (!isPlaybackActiveOrPrepared) {
            return;
        }
        final int sessionId = audioSessionId;
        try {
            if (sineNativeBassEnabled && sineNativeBassStrength > 0) {
                if (sineBassBoost != null) {
                    try {
                        if (!sineBassBoost.hasControl()) {
                            safeReleaseAudioEffect(sineBassBoost);
                            sineBassBoost = null;
                        }
                    } catch (Throwable ignored) {
                        safeReleaseAudioEffect(sineBassBoost);
                        sineBassBoost = null;
                    }
                }
                if (sineBassBoost == null) {
                    if (!sinePreferZeroPriorityEffects) {
                        try {
                            sineBassBoost = new BassBoost(1000, sessionId);
                        } catch (Throwable ignored) {}
                    }
                    if (sineBassBoost == null) {
                        sineBassBoost = new BassBoost(0, sessionId);
                    }
                }
                if (sineBassBoost.getStrengthSupported()) {
                    short strength = (short) Math.max(0, Math.min(1000, sineNativeBassStrength));
                    sineBassBoost.setStrength(strength);
                }
                if (sineBassBoost.setEnabled(true) != AudioEffect.SUCCESS) {
                    safeReleaseAudioEffect(sineBassBoost);
                    sineBassBoost = new BassBoost(0, sessionId);
                    if (sineBassBoost.getStrengthSupported()) {
                        sineBassBoost.setStrength((short) Math.max(0, Math.min(1000, sineNativeBassStrength)));
                    }
                    if (sineBassBoost.setEnabled(true) != AudioEffect.SUCCESS) {
                        safeReleaseAudioEffect(sineBassBoost);
                        sineBassBoost = null;
                    }
                }
            } else if (sineBassBoost != null) {
                safeReleaseAudioEffect(sineBassBoost);
                sineBassBoost = null;
            }
        } catch (Throwable e) {
            safeReleaseAudioEffect(sineBassBoost);
            sineBassBoost = null;
            Log.w(TAG, "Error configuring native BassBoost on session " + sessionId + ": " + e);
        }

        try {
            if (sineVirtualizerEnabled && sineVirtualizerStrength > 0 && !sineHalDisableVirtualizer) {
                if (sineVirtualizer != null) {
                    try {
                        if (!sineVirtualizer.hasControl()) {
                            safeReleaseAudioEffect(sineVirtualizer);
                            sineVirtualizer = null;
                        }
                    } catch (Throwable ignored) {
                        safeReleaseAudioEffect(sineVirtualizer);
                        sineVirtualizer = null;
                    }
                }
                if (sineVirtualizer == null) {
                    if (Build.VERSION.SDK_INT < 33 && !sinePreferZeroPriorityEffects) {
                        try {
                            sineVirtualizer = new Virtualizer(1000, sessionId);
                        } catch (Throwable ignored) {}
                    }
                    if (sineVirtualizer == null) {
                        sineVirtualizer = new Virtualizer(0, sessionId);
                    }
                }
                if (!sineVirtualizer.getStrengthSupported()) {
                    safeReleaseAudioEffect(sineVirtualizer);
                    sineVirtualizer = null;
                    sineHalDisableVirtualizer = true;
                } else {
                    short vStrength = (short) Math.max(0, Math.min(1000, sineVirtualizerStrength));
                    sineVirtualizer.setStrength(vStrength);
                    if (sineVirtualizer.setEnabled(true) != AudioEffect.SUCCESS) {
                        safeReleaseAudioEffect(sineVirtualizer);
                        sineVirtualizer = null;
                        sineHalDisableVirtualizer = true;
                    }
                }
            } else if (sineVirtualizer != null) {
                safeReleaseAudioEffect(sineVirtualizer);
                sineVirtualizer = null;
            }
        } catch (Throwable e) {
            safeReleaseAudioEffect(sineVirtualizer);
            sineVirtualizer = null;
            sineHalDisableVirtualizer = true;
            Log.w(TAG, "Error configuring native Virtualizer on session " + sessionId + ": " + e);
        }
    }

    @SuppressWarnings("deprecation")
    private void releaseSineNativeDsp() {
        safeReleaseAudioEffect(sineBassBoost);
        sineBassBoost = null;
        safeReleaseAudioEffect(sineVirtualizer);
        sineVirtualizer = null;
    }

    @TargetApi(Build.VERSION_CODES.M)
    private void registerSineAudioDeviceCallback() {
        if (sineAudioDeviceCallback != null) return;
        try {
            AudioManager am = (AudioManager) context.getSystemService(Context.AUDIO_SERVICE);
            if (am == null) return;
            AudioDeviceCallback cb = new AudioDeviceCallback() {
                private void scheduleRouteRebind(AudioDeviceInfo[] devices) {
                    boolean hasOutput = false;
                    if (devices != null) {
                        for (AudioDeviceInfo info : devices) {
                            if (info != null && info.isSink()) {
                                hasOutput = true;
                                break;
                            }
                        }
                    }
                    if (!hasOutput) return;
                    handler.postDelayed(() -> {
                        if (player != null) {
                            ensureEqAndLoudnessIntegrity(true);
                            applySineNativeDsp();
                        }
                    }, 150L);
                }

                @Override
                public void onAudioDevicesAdded(AudioDeviceInfo[] addedDevices) {
                    scheduleRouteRebind(addedDevices);
                }

                @Override
                public void onAudioDevicesRemoved(AudioDeviceInfo[] removedDevices) {
                    scheduleRouteRebind(removedDevices);
                }
            };
            am.registerAudioDeviceCallback(cb, handler);
            sineAudioDeviceCallback = cb;
        } catch (Throwable ignored) {
        }
    }

    @TargetApi(Build.VERSION_CODES.M)
    private void unregisterSineAudioDeviceCallback() {
        if (sineAudioDeviceCallback == null) return;
        try {
            AudioManager am = (AudioManager) context.getSystemService(Context.AUDIO_SERVICE);
            if (am != null && sineAudioDeviceCallback instanceof AudioDeviceCallback) {
                am.unregisterAudioDeviceCallback((AudioDeviceCallback) sineAudioDeviceCallback);
            }
        } catch (Throwable ignored) {
        }
        sineAudioDeviceCallback = null;
    }

    private DataSource.Factory buildDataSourceFactory(Map<?, ?> headers) {
        final Map<String, String> stringHeaders = castToStringMap(headers);
        String userAgent = null;
        if (stringHeaders != null) {
            userAgent = stringHeaders.remove("User-Agent");
            if (userAgent == null) {
                userAgent = stringHeaders.remove("user-agent");
            }
        }
        if (userAgent == null) {
            userAgent = Util.getUserAgent(context, "just_audio");
        }
        DefaultHttpDataSource.Factory httpDataSourceFactory = new DefaultHttpDataSource.Factory()
            .setUserAgent(userAgent)
            .setAllowCrossProtocolRedirects(true);
        if (stringHeaders != null && stringHeaders.size() > 0) {
            httpDataSourceFactory.setDefaultRequestProperties(stringHeaders);
        }
        DataSource.Factory chunkedHttpFactory = new GoogleVideoChunkedDataSource.Factory(httpDataSourceFactory);
        return new DefaultDataSource.Factory(context, chunkedHttpFactory);
    }

    private void load(final List<MediaSource> mediaSources, ShuffleOrder shuffleOrder, final long initialPosition, final Integer initialIndex, final Result result) {
        currentIndex = initialIndex != null ? initialIndex : 0;
        rendererDspFallbackLevel = 0;
        lastPreparedMediaSources = new ArrayList<MediaSource>(mediaSources);
        lastPreparedShuffleOrder = shuffleOrder;
        lastPreparedIndex = initialIndex;
        switch (processingState) {
        case idle:
            break;
        case loading:
            abortExistingConnection(false);
            player.stop();
            break;
        default:
            player.stop();
            break;
        }
        prepareResult = result;
        updatePosition();
        processingState = ProcessingState.loading;
        errorCode = null;
        errorMessage = null;
        enqueuePlaybackEvent();
        int windowIndex = initialIndex != null ? initialIndex : 0;
        player.setMediaSources(mediaSources, windowIndex, initialPosition);
        player.setShuffleOrder(shuffleOrder);
        player.prepare();
    }

    private void ensurePlayerInitialized() {
        if (player == null) {
            RenderersFactory renderersFactory = (eventHandler, videoListener, audioListener, textOutput, metadataOutput) -> {
                DefaultRenderersFactory defaultRenderersFactory = new DefaultRenderersFactory(context) {
                    @Override
                    protected void buildAudioRenderers(
                        Context ctx,
                        int extensionRendererMode,
                        MediaCodecSelector mediaCodecSelector,
                        boolean enableDecoderFallback,
                        AudioSink audioSink,
                        Handler evtHandler,
                        AudioRendererEventListener eventListener,
                        ArrayList<Renderer> out
                    ) {
                        super.buildAudioRenderers(
                            ctx,
                            extensionRendererMode,
                            mediaCodecSelector,
                            enableDecoderFallback,
                            audioSink,
                            evtHandler,
                            eventListener,
                            out
                        );
                        for (int i = 0; i < out.size(); i++) {
                            if (out.get(i) instanceof MediaCodecAudioRenderer) {
                                out.set(i, new MediaCodecAudioRenderer(
                                    ctx,
                                    getCodecAdapterFactory(),
                                    mediaCodecSelector,
                                    enableDecoderFallback,
                                    evtHandler,
                                    eventListener,
                                    audioSink
                                ) {
                                    @Override
                                    protected float getCodecOperatingRateV23(
                                        float targetPlaybackSpeed,
                                        Format format,
                                        Format[] streamFormats
                                    ) {
                                        float stableSpeed =
                                            (targetPlaybackSpeed >= 0.95f && targetPlaybackSpeed <= 1.05f)
                                                ? 1.0f
                                                : targetPlaybackSpeed;
                                        return super.getCodecOperatingRateV23(stableSpeed, format, streamFormats);
                                    }
                                });
                                break;
                            }
                        }
                    }

                    @Override
                    protected AudioSink buildAudioSink(
                        Context ctx,
                        boolean enableFloatOutput,
                        boolean enableAudioTrackPlaybackParams
                    ) {
                        return new DefaultAudioSink.Builder(ctx)
                            // Keep 16-bit PCM so Android Equalizer & BassBoost attach reliably across HALs,
                            // and route all speed/pitch changes through Media3 SonicAudioProcessor (not OEM AudioTrack HAL).
                            .setEnableFloatOutput(false)
                            .setEnableAudioTrackPlaybackParams(false)
                            .setAudioProcessorChain(
                                new DefaultAudioSink.DefaultAudioProcessorChain(
                                    new AudioProcessor[] { preSonicHeadroomProcessor },
                                    new SilenceSkippingAudioProcessor(),
                                    new SonicAudioProcessor()
                                )
                            )
                            .build();
                    }
                };
                defaultRenderersFactory.setEnableAudioTrackPlaybackParams(false);
                Renderer[] defaultRenderers = defaultRenderersFactory
                    .createRenderers(eventHandler, videoListener, audioListener, textOutput, metadataOutput);
                Renderer[] allRenderers = Arrays.copyOf(defaultRenderers, defaultRenderers.length + 1);
                allRenderers[defaultRenderers.length] = new ObserverRenderer();
                return allRenderers;
            };
            ExoPlayer.Builder builder = new ExoPlayer.Builder(context, renderersFactory);
            builder.setUseLazyPreparation(useLazyPreparation);
            if (loadControl != null) {
                builder.setLoadControl(loadControl);
            }
            if (livePlaybackSpeedControl != null) {
                builder.setLivePlaybackSpeedControl(livePlaybackSpeedControl);
            }
            player = builder.build();
            player.setTrackSelectionParameters(
                player.getTrackSelectionParameters()
                    .buildUpon()
                    .setAudioOffloadPreferences(audioOffloadPreferences)
                    .build()
            );
            int sessionId = player.getAudioSessionId();
            if (sessionId == C.AUDIO_SESSION_ID_UNSET && Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                try {
                    AudioManager am = (AudioManager) context.getSystemService(Context.AUDIO_SERVICE);
                    if (am != null) {
                        int generated = am.generateAudioSessionId();
                        if (generated != AudioManager.ERROR && generated != C.AUDIO_SESSION_ID_UNSET) {
                            player.setAudioSessionId(generated);
                            sessionId = generated;
                        }
                    }
                } catch (Exception e) {
                    Log.w(TAG, "Could not pre-allocate audioSessionId: " + e);
                }
            }
            setAudioSessionId(sessionId);
            player.addListener(this);
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                registerSineAudioDeviceCallback();
            }
        }
    }

    private void setAudioAttributes(int contentType, int flags, int usage) {
        AudioAttributes.Builder builder = new AudioAttributes.Builder();
        builder.setContentType(contentType);
        builder.setFlags(flags);
        builder.setUsage(usage);
        //builder.setAllowedCapturePolicy((Integer)json.get("allowedCapturePolicy"));
        AudioAttributes audioAttributes = builder.build();
        if (processingState == ProcessingState.loading) {
            // audio attributes should be set either before or after loading to
            // avoid an ExoPlayer glitch.
            pendingAudioAttributes = audioAttributes;
        } else {
            player.setAudioAttributes(audioAttributes, false);
        }
    }

    private void audioEffectSetEnabled(String type, boolean enabled) {
        if ("AndroidEqualizer".equals(type)) {
            savedEqEnabled = enabled;
            sineEqEnabled = enabled;
        } else if ("AndroidLoudnessEnhancer".equals(type)) {
            savedLoudnessEnabled = enabled;
            sineLoudnessEnabled = enabled;
        }
        if (rendererDspFallbackLevel >= 2 && enabled) {
            return;
        }
        if ("AndroidLoudnessEnhancer".equals(type) && (!enabled || rendererDspFallbackLevel >= 1)) {
            removeAudioEffectByType("AndroidLoudnessEnhancer");
            return;
        }
        // Defer enabling DSP onto an unstarted idle session until ExoPlayer opens/starts AudioTrack
        final boolean isPlaybackActiveOrPrepared =
            processingState != ProcessingState.idle || (player != null && player.getPlayWhenReady());
        if (enabled && !isPlaybackActiveOrPrepared) {
            return;
        }
        AudioEffect effect = audioEffectsMap.get(type);
        if (effect == null && audioSessionId != null && audioSessionId != 0) {
            ensureEqAndLoudnessIntegrity(false);
            effect = audioEffectsMap.get(type);
        }
        if (effect == null) {
            return;
        }
        try {
            int status = effect.setEnabled(enabled);
            if (status != AudioEffect.SUCCESS) {
                Log.w(TAG, "AudioEffect.setEnabled(" + enabled + ") returned status=" + status + " for " + type + ", rebinding...");
                if ("AndroidEqualizer".equals(type)) {
                    sinePreferZeroPriorityEffects = true;
                }
                ensureEqAndLoudnessIntegrity(true);
            } else if (enabled && effect instanceof Equalizer) {
                applySavedBandsToEqualizer((Equalizer) effect);
            }
        } catch (Throwable e) {
            Log.w(TAG, "Error toggling AudioEffect " + type + ": " + e);
            ensureEqAndLoudnessIntegrity(true);
        }
    }

    private void loudnessEnhancerSetTargetGain(double targetGain) {
        int targetGainMillibels = (int)Math.round(targetGain * 100.0); // target gain needs to be provided in milliBel, the user provides the value in deciBel
        savedLoudnessGainMb = targetGainMillibels;
        sineLoudnessGainMb = targetGainMillibels;
        if (rendererDspFallbackLevel >= 1 || targetGainMillibels <= 0 || !Boolean.TRUE.equals(savedLoudnessEnabled)) {
            if (targetGainMillibels <= 0 || rendererDspFallbackLevel >= 1) {
                removeAudioEffectByType("AndroidLoudnessEnhancer");
            }
            return;
        }
        final boolean isPlaybackActiveOrPrepared =
            processingState != ProcessingState.idle || (player != null && player.getPlayWhenReady());
        if (!isPlaybackActiveOrPrepared) {
            return;
        }
        AudioEffect effect = audioEffectsMap.get("AndroidLoudnessEnhancer");
        if (effect == null && audioSessionId != null && audioSessionId != 0) {
            ensureEqAndLoudnessIntegrity(false);
            effect = audioEffectsMap.get("AndroidLoudnessEnhancer");
        }
        if (effect instanceof LoudnessEnhancer) {
            try {
                ((LoudnessEnhancer)effect).setTargetGain(targetGainMillibels);
            } catch (Throwable e) {
                Log.w(TAG, "Error setting LoudnessEnhancer gain: " + e);
            }
        }
    }

    private Map<String, Object> equalizerAudioEffectGetParameters() {
        ArrayList<Object> rawBands = new ArrayList<>();
        if (rendererDspFallbackLevel >= 2) {
            return mapOf(
                "parameters", mapOf(
                    "minDecibels", -15.0,
                    "maxDecibels", 15.0,
                    "bands", rawBands
                )
            );
        }
        AudioEffect effect = audioEffectsMap.get("AndroidEqualizer");
        if (!(effect instanceof Equalizer) && audioSessionId != null && audioSessionId != 0) {
            ensureEqAndLoudnessIntegrity(false);
            effect = audioEffectsMap.get("AndroidEqualizer");
        }
        if (!(effect instanceof Equalizer)) {
            return mapOf(
                "parameters", mapOf(
                    "minDecibels", -15.0,
                    "maxDecibels", 15.0,
                    "bands", rawBands
                )
            );
        }
        try {
            Equalizer equalizer = (Equalizer) effect;
            short[] levelRange = equalizer.getBandLevelRange();
            double minDb = (levelRange != null && levelRange.length > 0) ? (levelRange[0] / 100.0) : -15.0;
            double maxDb = (levelRange != null && levelRange.length > 1) ? (levelRange[1] / 100.0) : 15.0;
            short numBands = equalizer.getNumberOfBands();
            for (short i = 0; i < numBands; i++) {
                int[] freqRange = equalizer.getBandFreqRange(i);
                int lowMhz = (freqRange != null && freqRange.length > 0) ? freqRange[0] : 0;
                int highMhz = (freqRange != null && freqRange.length > 1) ? freqRange[1] : 0;
                rawBands.add(mapOf(
                    "index", i,
                    "lowerFrequency", (double)lowMhz / 1000.0, // returns a value in milliHertz, we want Hertz
                    "upperFrequency", (double)highMhz / 1000.0, // returns a value in milliHertz, we want Hertz
                    "centerFrequency", (double)equalizer.getCenterFreq(i) / 1000.0, // returns a value in milliHertz, we want Hertz
                    "gain", equalizer.getBandLevel(i) / 100.0 // returns a value in milliBel, we want deciBel
                ));
            }
            return mapOf(
                "parameters", mapOf(
                    "minDecibels", minDb,
                    "maxDecibels", maxDb,
                    "bands", rawBands
                )
            );
        } catch (Throwable e) {
            Log.w(TAG, "Error querying Equalizer parameters cleanly ignored: " + e);
            rawBands.clear();
            return mapOf(
                "parameters", mapOf(
                    "minDecibels", -15.0,
                    "maxDecibels", 15.0,
                    "bands", rawBands
                )
            );
        }
    }

    private void equalizerBandSetGain(int bandIndex, double gain) {
        short millibels = (short) Math.round(gain * 100.0); // target gain needs to be provided in milliBel, the user provides the value in deciBel
        savedEqBandLevels.put((short) bandIndex, millibels);
        synchronized (sineEqBandLevels) {
            sineEqBandLevels.put((short) bandIndex, millibels);
        }
        if (rendererDspFallbackLevel >= 2) {
            return;
        }
        AudioEffect effect = audioEffectsMap.get("AndroidEqualizer");
        if (!(effect instanceof Equalizer) && audioSessionId != null && audioSessionId != 0) {
            ensureEqAndLoudnessIntegrity(false);
            effect = audioEffectsMap.get("AndroidEqualizer");
        }
        if (effect instanceof Equalizer) {
            try {
                Equalizer eq = (Equalizer) effect;
                short[] range = eq.getBandLevelRange();
                if (range != null && range.length >= 2) {
                    short clamped = (short) Math.max(range[0], Math.min(range[1], millibels));
                    eq.setBandLevel((short) bandIndex, clamped);
                }
            } catch (Throwable e) {
                Log.w(TAG, "Error setting EQ band " + bandIndex + " gain=" + gain + ": " + e);
            }
        }
    }

    /// Creates an event based on the current state.
    private Map<String, Object> createPlaybackEvent() {
        final Map<String, Object> event = new HashMap<String, Object>();
        Long duration = getDuration() == C.TIME_UNSET ? null : (1000 * getDuration());
        bufferedPosition = player != null ? player.getBufferedPosition() : 0L;
        event.put("processingState", processingState.ordinal());
        event.put("updatePosition", 1000 * updatePosition);
        event.put("updateTime", updateTime);
        event.put("bufferedPosition", 1000 * Math.max(updatePosition, bufferedPosition));
        event.put("icyMetadata", collectIcyMetadata());
        event.put("duration", duration);
        event.put("currentIndex", currentIndex);
        event.put("androidAudioSessionId", audioSessionId);
        event.put("errorCode", errorCode);
        event.put("errorMessage", errorMessage);
        return event;
    }

    // Broadcast the pending playback event if it was set.
    private void broadcastPendingPlaybackEvent() {
        if (pendingPlaybackEvent != null) {
            eventChannel.success(pendingPlaybackEvent);
            pendingPlaybackEvent = null;
        }
    }

    // Set a pending playback event that should be broadcast at
    // a later time. If we're in a Flutter method call, it will
    // be broadcast just before that method call returns. If
    // we're in an asynchronous callback, it is up to the caller
    // to eventually broadcast that event via
    // broadcastPendingPlaybackEvent.
    //
    // If this is called multiple times before
    // broadcastPendingPlaybackEvent, only the last event is
    // broadcast.
    private void enqueuePlaybackEvent() {
        pendingPlaybackEvent = createPlaybackEvent();
    }

    // Broadcasts a new event immediately.
    private void broadcastImmediatePlaybackEvent() {
        enqueuePlaybackEvent();
        broadcastPendingPlaybackEvent();
    }

    private Map<String, Object> collectIcyMetadata() {
        final Map<String, Object> icyData = new HashMap<>();
        if (icyInfo != null) {
            final Map<String, String> info = new HashMap<>();
            info.put("title", icyInfo.title);
            info.put("url", icyInfo.url);
            icyData.put("info", info);
        }
        if (icyHeaders != null) {
            final Map<String, Object> headers = new HashMap<>();
            headers.put("bitrate", icyHeaders.bitrate);
            headers.put("genre", icyHeaders.genre);
            headers.put("name", icyHeaders.name);
            headers.put("metadataInterval", icyHeaders.metadataInterval);
            headers.put("url", icyHeaders.url);
            headers.put("isPublic", icyHeaders.isPublic);
            icyData.put("headers", headers);
        }
        return icyData;
    }

    private long getCurrentPosition() {
        if (processingState == ProcessingState.idle || processingState == ProcessingState.loading) {
            long pos = player.getCurrentPosition();
            if (pos < 0) pos = 0;
            return pos;
        } else if (seekPos != null && seekPos != C.TIME_UNSET) {
            return seekPos;
        } else {
            return player.getCurrentPosition();
        }
    }

    private long getDuration() {
        if (processingState == ProcessingState.idle || processingState == ProcessingState.loading || player == null) {
            return C.TIME_UNSET;
        } else {
            return player.getDuration();
        }
    }

    private void sendError(int errorCode, String errorMsg, Object details) {
        sendError(errorCode, errorMsg, details, true);
    }

    private void sendError(int errorCode, String errorMsg, Object details, boolean switchToIdle) {
        eventChannel.error(String.valueOf(errorCode), errorMsg, details);
        this.errorCode = errorCode;
        this.errorMessage = errorMsg;
        if (switchToIdle) {
            processingState = ProcessingState.idle;
        }
        broadcastImmediatePlaybackEvent();
        if (prepareResult != null) {
            prepareResult.error(String.valueOf(errorCode), errorMsg, details);
            prepareResult = null;
        }
    }

    private String getLowerCaseExtension(Uri uri) {
        // Until ExoPlayer provides automatic detection of media source types, we
        // rely on the file extension. When this is absent, as a temporary
        // workaround we allow the app to supply a fake extension in the URL
        // fragment. e.g.  https://somewhere.com/somestream?x=etc#.m3u8
        String fragment = uri.getFragment();
        String filename = fragment != null && fragment.contains(".") ? fragment : uri.getPath();
        return filename.replaceAll("^.*\\.", "").toLowerCase();
    }

    public void play(Result result) {
        if (player.getPlayWhenReady()) {
            scheduleDeferredDspSync(false);
            result.success(new HashMap<String, Object>());
            return;
        }
        if (playResult != null) {
            playResult.success(new HashMap<String, Object>());
        }
        playResult = result;
        player.setPlayWhenReady(true);
        scheduleDeferredDspSync(false);
        updatePosition();
        if (processingState == ProcessingState.completed && playResult != null) {
            playResult.success(new HashMap<String, Object>());
            playResult = null;
        }
    }

    public void pause() {
        if (!player.getPlayWhenReady()) return;
        player.setPlayWhenReady(false);
        updatePosition();
        enqueuePlaybackEvent();
        if (playResult != null) {
            playResult.success(new HashMap<String, Object>());
            playResult = null;
        }
    }

    public void setVolume(final float volume) {
        player.setVolume(volume);
    }

    public void setSpeed(final float speed) {
        final float clampedSpeed = Math.max(0.25f, Math.min(3.0f, speed));
        PlaybackParameters params = player.getPlaybackParameters();
        preSonicHeadroomProcessor.updateForPlaybackParameters(clampedSpeed, params.pitch);
        if (params.speed == clampedSpeed) return;
        player.setPlaybackParameters(new PlaybackParameters(clampedSpeed, params.pitch));
        if (player.getPlayWhenReady())
            updatePosition();
        enqueuePlaybackEvent();
    }

    public void setPitch(final float pitch) {
        final float clampedPitch = Math.max(0.5f, Math.min(2.0f, pitch));
        PlaybackParameters params = player.getPlaybackParameters();
        preSonicHeadroomProcessor.updateForPlaybackParameters(params.speed, clampedPitch);
        if (params.pitch == clampedPitch) return;
        player.setPlaybackParameters(new PlaybackParameters(params.speed, clampedPitch));
        enqueuePlaybackEvent();
    }

    public void setSkipSilenceEnabled(final boolean enabled) {
        player.setSkipSilenceEnabled(enabled);
    }

    public void setLoopMode(final int mode) {
        player.setRepeatMode(mode);
    }

    public void setShuffleModeEnabled(final boolean enabled) {
        player.setShuffleModeEnabled(enabled);
    }

    public void seek(final long position, final Integer index, final Result result) {
        if (processingState == ProcessingState.idle || processingState == ProcessingState.loading) {
            result.success(new HashMap<String, Object>());
            return;
        }
        abortSeek();
        seekPos = position;
        seekResult = result;
        try {
            int windowIndex = index != null ? index : player.getCurrentMediaItemIndex();
            player.seekTo(windowIndex, position);
        } catch (RuntimeException e) {
            seekResult = null;
            seekPos = null;
            throw e;
        }
    }

    public void dispose() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            unregisterSineAudioDeviceCallback();
        }
        synchronized (activePlayers) {
            for (Iterator<WeakReference<AudioPlayer>> it = activePlayers.iterator(); it.hasNext();) {
                AudioPlayer ref = it.next().get();
                if (ref == null || ref == this) {
                    it.remove();
                }
            }
        }
        if (processingState == ProcessingState.loading) {
            abortExistingConnection(true);
        }
        if (playResult != null) {
            playResult.success(new HashMap<String, Object>());
            playResult = null;
        }
        mediaSources.clear();
        clearAudioEffects();
        if (player != null) {
            player.release();
            player = null;
            processingState = ProcessingState.idle;
            broadcastImmediatePlaybackEvent();
        }
        eventChannel.endOfStream();
        dataEventChannel.endOfStream();
    }

    private void abortSeek() {
        if (seekResult != null) {
            try {
                seekResult.success(new HashMap<String, Object>());
            } catch (RuntimeException e) {
                // Result already sent
            }
            seekResult = null;
            seekPos = null;
        }
    }

    private void abortExistingConnection(boolean switchToIdle) {
        sendError(ERROR_ABORT, "Connection aborted", null, switchToIdle);
    }

    // Dart can't distinguish between int sizes so
    // Flutter may send us a Long or an Integer
    // depending on the number of bits required to
    // represent it.
    public static Long getLong(Object o) {
        return (o == null || o instanceof Long) ? (Long)o : Long.valueOf(((Integer)o).intValue());
    }

    @SuppressWarnings("unchecked")
    static <T> T mapGet(Object o, String key) {
        if (o instanceof Map) {
            return (T) ((Map<?, ?>)o).get(key);
        } else {
            return null;
        }
    }

    static Map<String, Object> mapOf(Object... args) {
        Map<String, Object> map = new HashMap<>();
        for (int i = 0; i < args.length; i += 2) {
            map.put((String)args[i], args[i + 1]);
        }
        return map;
    }

    static Map<String, String> castToStringMap(Map<?, ?> map) {
        if (map == null) return null;
        Map<String, String> map2 = new HashMap<>();
        for (Object key : map.keySet()) {
            map2.put((String)key, (String)map.get(key));
        }
        return map2;
    }

    enum ProcessingState {
        idle,
        loading,
        buffering,
        ready,
        completed
    }

    public class ObserverRenderer extends NoSampleRenderer {
        private long lastPosUs = 0L;
        private int consecutivePosCount = 0;

        @Override
        public void render(long positionUs, long elapsedRealtimeUs) {
            if (positionUs == lastPosUs) {
                consecutivePosCount++;
            } else {
                if (consecutivePosCount >= 3) {
                    handler.post(() -> {
                        if (updatePositionIfChanged()) {
                            broadcastImmediatePlaybackEvent();
                        }
                    });
                }
                consecutivePosCount = 0;
            }
            lastPosUs = positionUs;
        }

        @Override
        public String getName() {
            return "ObserverRenderer";
        }
    }

    /**
     * Attenuates PCM samples BEFORE SonicAudioProcessor performs overlap-add / resampling so
     * mastered -0.1 dBFS tracks do not overflow 16-bit integer math during slowed/pitched playback.
     */
    private static final class PreSonicHeadroomAudioProcessor extends BaseAudioProcessor {
        private volatile float targetLinearGain = 1.0f;
        private int encoding = C.ENCODING_INVALID;
        private int bytesPerSample = 0;

        void updateForPlaybackParameters(final float speed, final float pitch) {
            final boolean isModified = Math.abs(speed - 1.0f) > 0.005f || Math.abs(pitch - 1.0f) > 0.005f;
            // -3.1 dB headroom before Sonic WSOLA/PICOLA transient summation eliminates 16-bit OLA clipping.
            targetLinearGain = isModified ? 0.70f : 1.0f;
        }

        @Override
        protected AudioFormat onConfigure(AudioFormat inputAudioFormat) throws UnhandledAudioFormatException {
            encoding = inputAudioFormat.encoding;
            switch (encoding) {
            case C.ENCODING_PCM_16BIT:
                bytesPerSample = 2;
                break;
            case C.ENCODING_PCM_24BIT:
                bytesPerSample = 3;
                break;
            case C.ENCODING_PCM_32BIT:
            case C.ENCODING_PCM_FLOAT:
                bytesPerSample = 4;
                break;
            default:
                throw new UnhandledAudioFormatException(inputAudioFormat);
            }
            return inputAudioFormat;
        }

        @Override
        public void queueInput(ByteBuffer inputBuffer) {
            if (!inputBuffer.hasRemaining()) {
                return;
            }
            final float gain = targetLinearGain;
            final int remaining = inputBuffer.remaining();
            if (bytesPerSample <= 0) {
                final ByteBuffer output = replaceOutputBuffer(remaining);
                output.put(inputBuffer);
                output.flip();
                return;
            }
            final int sampleCount = remaining / bytesPerSample;
            final int alignedBytes = sampleCount * bytesPerSample;
            if (alignedBytes <= 0) {
                return;
            }
            final ByteBuffer output = replaceOutputBuffer(alignedBytes);
            if (Math.abs(gain - 1.0f) < 0.001f) {
                if (alignedBytes == remaining) {
                    output.put(inputBuffer);
                } else {
                    for (int i = 0; i < alignedBytes; i++) {
                        output.put(inputBuffer.get());
                    }
                }
                output.flip();
                return;
            }
            inputBuffer.order(ByteOrder.LITTLE_ENDIAN);
            output.order(ByteOrder.LITTLE_ENDIAN);
            switch (encoding) {
            case C.ENCODING_PCM_16BIT:
                for (int i = 0; i < sampleCount; i++) {
                    final float scaled = inputBuffer.getShort() * gain;
                    final int clamped = Math.max(-32768, Math.min(32767, Math.round(scaled)));
                    output.putShort((short) clamped);
                }
                break;
            case C.ENCODING_PCM_FLOAT:
                for (int i = 0; i < sampleCount; i++) {
                    final float scaled = inputBuffer.getFloat() * gain;
                    output.putFloat(Math.max(-1.0f, Math.min(1.0f, scaled)));
                }
                break;
            case C.ENCODING_PCM_24BIT:
                for (int i = 0; i < sampleCount; i++) {
                    final int b0 = inputBuffer.get() & 0xFF;
                    final int b1 = inputBuffer.get() & 0xFF;
                    final int b2 = inputBuffer.get();
                    final int sample = (b2 << 16) | (b1 << 8) | b0;
                    final long scaled = Math.round(sample * (double) gain);
                    final int clamped = (int) Math.max(-8388608L, Math.min(8388607L, scaled));
                    output.put((byte) (clamped & 0xFF));
                    output.put((byte) ((clamped >> 8) & 0xFF));
                    output.put((byte) ((clamped >> 16) & 0xFF));
                }
                break;
            case C.ENCODING_PCM_32BIT:
                for (int i = 0; i < sampleCount; i++) {
                    final long scaled = Math.round(inputBuffer.getInt() * (double) gain);
                    final int clamped = (int) Math.max(Integer.MIN_VALUE, Math.min(Integer.MAX_VALUE, scaled));
                    output.putInt(clamped);
                }
                break;
            default:
                output.put(inputBuffer);
                break;
            }
            output.flip();
        }
    }

    /**
     * Wraps DefaultHttpDataSource to fetch unbounded *.googlevideo.com requests in
     * bounded 512 KiB HTTP Range chunks (Metrolist / InnerTune anti-throttle pattern),
     * avoiding YouTube's ~28 KiB/s unbounded stream throttling while staying transparent
     * to ExoPlayer seeks and non-GoogleVideo URLs.
     */
    private static final class GoogleVideoChunkedDataSource implements DataSource {
        static final long CHUNK_SIZE_BYTES = 512L * 1024L;
        private static final Pattern CONTENT_RANGE_SPAN_PATTERN =
            Pattern.compile("bytes\\s+(\\d+)-(\\d+)/(?:\\d+|\\*)");

        static final class Factory implements DataSource.Factory {
            private final DataSource.Factory upstreamFactory;

            Factory(DataSource.Factory upstreamFactory) {
                this.upstreamFactory = upstreamFactory;
            }

            @Override
            public DataSource createDataSource() {
                return new GoogleVideoChunkedDataSource(upstreamFactory.createDataSource());
            }
        }

        private final DataSource upstream;
        private DataSpec baseDataSpec;
        private long currentPosition = 0L;
        private long totalResourceLength = C.LENGTH_UNSET;
        private long chunkBytesRemaining = 0L;
        private boolean bypassChunking = false;

        GoogleVideoChunkedDataSource(DataSource upstream) {
            this.upstream = upstream;
        }

        private static boolean shouldChunk(DataSpec dataSpec) {
            if (dataSpec == null || dataSpec.uri == null) return false;
            if (dataSpec.httpMethod != DataSpec.HTTP_METHOD_GET) return false;
            if (dataSpec.length != C.LENGTH_UNSET) return false;
            final String scheme = dataSpec.uri.getScheme();
            if (scheme == null) return false;
            if (!"https".equalsIgnoreCase(scheme) && !"http".equalsIgnoreCase(scheme)) {
                return false;
            }
            final String host = dataSpec.uri.getHost();
            if (host == null) return false;
            final String lowerHost = host.toLowerCase();
            return "googlevideo.com".equals(lowerHost) || lowerHost.endsWith(".googlevideo.com");
        }

        private static String getHeaderIgnoreCase(Map<String, List<String>> headers, String target) {
            if (headers == null || target == null) return null;
            List<String> direct = headers.get(target);
            if (direct != null && !direct.isEmpty()) {
                return direct.get(0);
            }
            for (Map.Entry<String, List<String>> entry : headers.entrySet()) {
                final String k = entry.getKey();
                if (k != null && k.equalsIgnoreCase(target)) {
                    final List<String> vals = entry.getValue();
                    if (vals != null && !vals.isEmpty()) {
                        return vals.get(0);
                    }
                }
            }
            return null;
        }

        private static long parseChunkLength(Map<String, List<String>> headers, String contentRange) {
            if (contentRange != null) {
                final Matcher m = CONTENT_RANGE_SPAN_PATTERN.matcher(contentRange.trim());
                if (m.find()) {
                    try {
                        final long start = Long.parseLong(m.group(1));
                        final long end = Long.parseLong(m.group(2));
                        if (end >= start) {
                            return (end - start) + 1L;
                        }
                    } catch (NumberFormatException ignored) {}
                }
            }
            final String contentLen = getHeaderIgnoreCase(headers, "Content-Length");
            if (contentLen != null) {
                try {
                    return Long.parseLong(contentLen.trim());
                } catch (NumberFormatException ignored) {}
            }
            return C.LENGTH_UNSET;
        }

        @Override
        public void addTransferListener(TransferListener transferListener) {
            upstream.addTransferListener(transferListener);
        }

        @Override
        public long open(DataSpec dataSpec) throws IOException {
            baseDataSpec = null;
            currentPosition = 0L;
            totalResourceLength = C.LENGTH_UNSET;
            chunkBytesRemaining = 0L;
            bypassChunking = false;

            if (!shouldChunk(dataSpec)) {
                bypassChunking = true;
                return upstream.open(dataSpec);
            }

            baseDataSpec = dataSpec;
            currentPosition = dataSpec.position;
            final DataSpec firstChunkSpec = dataSpec.buildUpon()
                .setPosition(currentPosition)
                .setLength(CHUNK_SIZE_BYTES)
                .build();

            final long openedLen = upstream.open(firstChunkSpec);
            final Map<String, List<String>> headers = upstream.getResponseHeaders();
            final String contentRange = getHeaderIgnoreCase(headers, "Content-Range");
            if (contentRange == null) {
                // Server ignored Range header (returned 200 full body); reopen unbounded so full track plays.
                try {
                    upstream.close();
                } catch (IOException ignored) {}
                bypassChunking = true;
                baseDataSpec = null;
                return upstream.open(dataSpec);
            }

            final long docSize = HttpUtil.getDocumentSize(contentRange);
            totalResourceLength = docSize;
            final long parsedSpan = parseChunkLength(headers, contentRange);
            if (openedLen == 0) {
                chunkBytesRemaining = 0L;
            } else if (parsedSpan > 0) {
                chunkBytesRemaining = parsedSpan;
            } else if (totalResourceLength != C.LENGTH_UNSET) {
                chunkBytesRemaining = Math.min(CHUNK_SIZE_BYTES, Math.max(0L, totalResourceLength - currentPosition));
            } else {
                chunkBytesRemaining = openedLen;
            }

            return totalResourceLength != C.LENGTH_UNSET
                ? Math.max(0L, totalResourceLength - currentPosition)
                : C.LENGTH_UNSET;
        }

        private boolean openNextChunk() throws IOException {
            try {
                upstream.close();
            } catch (IOException ignored) {}
            if (baseDataSpec == null) {
                return false;
            }
            if (totalResourceLength != C.LENGTH_UNSET && currentPosition >= totalResourceLength) {
                return false;
            }
            long nextLen = CHUNK_SIZE_BYTES;
            if (totalResourceLength != C.LENGTH_UNSET) {
                nextLen = Math.min(CHUNK_SIZE_BYTES, totalResourceLength - currentPosition);
                if (nextLen <= 0L) {
                    return false;
                }
            }
            final DataSpec nextSpec = baseDataSpec.buildUpon()
                .setPosition(currentPosition)
                .setLength(nextLen)
                .build();
            final long openedLen;
            try {
                openedLen = upstream.open(nextSpec);
            } catch (HttpDataSource.InvalidResponseCodeException e) {
                if (e.responseCode == 416) {
                    chunkBytesRemaining = 0L;
                    return false;
                }
                throw e;
            }

            final Map<String, List<String>> headers = upstream.getResponseHeaders();
            final String contentRange = getHeaderIgnoreCase(headers, "Content-Range");
            final long docSize = HttpUtil.getDocumentSize(contentRange);
            if (docSize != C.LENGTH_UNSET) {
                totalResourceLength = docSize;
            }
            final long parsedSpan = parseChunkLength(headers, contentRange);
            if (openedLen == 0) {
                chunkBytesRemaining = 0L;
                return false;
            } else if (parsedSpan > 0) {
                chunkBytesRemaining = parsedSpan;
            } else if (totalResourceLength != C.LENGTH_UNSET) {
                chunkBytesRemaining = Math.min(nextLen, Math.max(0L, totalResourceLength - currentPosition));
            } else {
                chunkBytesRemaining = openedLen;
            }
            return chunkBytesRemaining != 0L;
        }

        @Override
        public int read(byte[] buffer, int offset, int length) throws IOException {
            if (bypassChunking) {
                return upstream.read(buffer, offset, length);
            }
            if (length == 0) {
                return 0;
            }
            while (true) {
                if (totalResourceLength != C.LENGTH_UNSET && currentPosition >= totalResourceLength) {
                    return C.RESULT_END_OF_INPUT;
                }
                if (chunkBytesRemaining == 0L) {
                    if (!openNextChunk()) {
                        return C.RESULT_END_OF_INPUT;
                    }
                }
                final int toRead = (chunkBytesRemaining > 0L && chunkBytesRemaining < length)
                    ? (int) chunkBytesRemaining
                    : length;
                final int readBytes = upstream.read(buffer, offset, toRead);
                if (readBytes == C.RESULT_END_OF_INPUT) {
                    if (totalResourceLength != C.LENGTH_UNSET && currentPosition >= totalResourceLength) {
                        return C.RESULT_END_OF_INPUT;
                    }
                    if (chunkBytesRemaining > 0L) {
                        // Upstream terminated prematurely within bounded slice -> end of input
                        return C.RESULT_END_OF_INPUT;
                    }
                    if (!openNextChunk()) {
                        return C.RESULT_END_OF_INPUT;
                    }
                    continue;
                }
                if (readBytes > 0) {
                    currentPosition += readBytes;
                    if (chunkBytesRemaining > 0L) {
                        chunkBytesRemaining -= readBytes;
                    }
                }
                return readBytes;
            }
        }

        @Override
        public Uri getUri() {
            final Uri upstreamUri = upstream.getUri();
            if (upstreamUri != null) return upstreamUri;
            return baseDataSpec != null ? baseDataSpec.uri : null;
        }

        @Override
        public Map<String, List<String>> getResponseHeaders() {
            return upstream.getResponseHeaders();
        }

        @Override
        public void close() throws IOException {
            baseDataSpec = null;
            currentPosition = 0L;
            totalResourceLength = C.LENGTH_UNSET;
            chunkBytesRemaining = 0L;
            bypassChunking = false;
            upstream.close();
        }
    }
}
