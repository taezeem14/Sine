# ⚡ SINE — High-Fidelity Music Streaming (100% Free & Open Source)
<!-- TxA:29/07/2026 -->
<div align="center">

```
  ███████╗██╗███╗   ██╗███████╗
  ██╔════╝██║████╗  ██║██╔════╝
  ███████╗██║██╔██╗ ██║█████╗  
  ╚════██║██║██║╚██╗██║██╔══╝  
  ███████║██║██║ ╚████║███████╗
  ╚══════╝╚═╝╚═╝  ╚═══╝╚══════╝
```

### *Pure acoustics. Zero telemetry. No monthly subscription. 🎧✨*

[![Version](https://img.shields.io/badge/Version-v1.5.5%20(Build%2056)-00D2FF?style=for-the-badge&logo=android&logoColor=white)](https://github.com/taezeem14/Sine/releases/latest)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg?style=for-the-badge)](LICENSE)
[![Privacy](https://img.shields.io/badge/Privacy-Zero%20Telemetry-success?style=for-the-badge&logo=shield&logoColor=white)](https://github.com/taezeem14/Sine)
[![Ads](https://img.shields.io/badge/Ads-ZERO%20ADS-success?style=for-the-badge&logo=adguard&logoColor=white)](https://github.com/taezeem14/Sine)
[![DSP Engine](https://img.shields.io/badge/DSP-Hardware%206--Band%20EQ-FF0055?style=for-the-badge&logo=audio-technica&logoColor=white)](#-open-source-credits--attribution-gpl-30)
[![Donate UPI](https://img.shields.io/badge/Donate-UPI%3A%207006616470%40fam-ff69b4?style=for-the-badge&logo=googlepay&logoColor=white)](#-support-the-project-upi)

<br/>

### [👉 📲 DOWNLOAD LATEST APK (v1.5.5)](https://github.com/taezeem14/Sine/releases/latest/download/Sine-v1.5.5.apk) 👈

*Tap above to download the APK, install on Android 8.0+, and enjoy studio-grade ad-free music instantly.*

<br/>

[🌐 Official Sine Website](https://taezeem14.github.io/Sine/) • [🐛 Report Bug](https://github.com/taezeem14/Sine/issues) • [💬 Request Feature](https://github.com/taezeem14/Sine/issues)

</div>

---

## 📖 Table of Contents
- [What Is Sine?](#-what-is-sine)
- [What's New in v1.5.5](#-whats-new-in-v155)
- [What's New in v1.5.2](#-whats-new-in-v152)
- [What's New in v1.5.1](#-whats-new-in-v151)
- [What's New in v1.5.0](#-whats-new-in-v150)
- [What's New in v1.4.10](#-whats-new-in-v1410)
- [What's New in v1.4.9](#-whats-new-in-v149)
- [What's New in v1.4.8](#-whats-new-in-v148)
- [What's New in v1.4.7](#-whats-new-in-v147)
- [What's New in v1.4.6](#-whats-new-in-v146)
- [What's New in v1.4.5](#-whats-new-in-v145)
- [What's New in v1.4.3](#-whats-new-in-v143)
- [What's New in v1.4.2](#-whats-new-in-v142)
- [What's New in v1.4.1](#-whats-new-in-v141)
- [What's New in v1.4.0](#-whats-new-in-v140)
- [What's New in v1.3.9](#-whats-new-in-v139)
- [What's New in v1.3.8](#-whats-new-in-v138)
- [What's New in v1.3.7](#-whats-new-in-v137)
- [What's New in v1.3.6](#-whats-new-in-v136)
- [What's New in v1.3.5](#-whats-new-in-v135)
- [What's New in v1.3.4](#-whats-new-in-v134)
- [Key Features](#-key-features)
- [Architecture & Playback Pipeline](#-architecture--playback-pipeline)
- [FOSS & Privacy Guarantee](#-foss--privacy-guarantee)
- [Installation Guide](#-installation-guide)
  - [1. Direct GitHub Release APK](#1-direct-github-release-apk)
  - [2. ADB CLI Deployment](#2-adb-cli-deployment)
- [Gestures & Quick Controls](#-gestures--quick-controls)
- [Building from Source](#-building-from-source)
- [Support the Project (UPI)](#-support-the-project-upi)
- [Open Source Credits & Attribution](#-open-source-credits--attribution-gpl-30)

---

## 💅 What Is Sine?

**Sine** is an independent, high-fidelity music streaming client for Android that merges **Spotify's obsidian design language** with **NewPipe's privacy-focused YouTube extraction engine** and a **studio-grade 6-band hardware graph equalizer**.

Commercial streaming platforms charge \$11+/month, clutter interfaces with video podcasts, and harvest your listening habits. Sine provides:
- **Zero Subscriptions & Zero Ads**: Clean, direct audio streaming from YouTube & YouTube Music.
- **Studio Acoustics**: Hardware 6-band graph equalizer with interactive Bezier splines and 25 genre presets.
- **No Logins or Accounts Required**: Zero account bans, zero tracking cookies, and zero Google/Spotify credentials.
- **Pure Local Data**: Playlists, listening history, and cached media remain 100% on your device.
- **Resilient Multi-Client Playback**: Ultra-fast pooled InnerTube extraction prioritizing pure AAC/Opus audio streams with sticky fastest-client selection, matched playback headers, and `YoutubeExplode`/Piped failover.
- **Direct Public Storage Vault**: Music downloads publish cleanly to `Music/Sine-Music` via Android Scoped Storage MediaStore.

---

## 🌟 What's New in v1.5.5

### 🧹 Zero Compilation Spam, Live FLAC Radio Thumbnails, Full-Volume EQ & Cross-Device UI Consistency
- **Stricter Compilation Filtering in Categories**: Blocked `Top 10`, `Top 20`, `Top 50`, `Top 100`, spelled-out countdowns (`Top Ten` / `Top Twenty`), `Best of`, `Greatest Hits`, `Playlist`, `Hits of 20xx`, `30 min mix`, `Mixtape`, and similar compilation videos across all categories, plus renamed `Global Top 50` → `Popular Hits`.
- **Live FLAC & ALAC Thumbnails**: Replaced stale Radio Paradise cover URLs and the shut-down Mother Earth Radio stream with active global **JB Radio-2 (FLAC)** plus live Radio Paradise `now_playing` cover art hydration (`api.radioparadise.com/api/now_playing`), improved Internet Archive raster cover detection with iTunes fallback, added HTTP `User-Agent` headers in `SongArtwork`, and upgraded `CategoryDetailSheet` to `SongArtwork`.
- **Fixed EQ Volume Dimming**: Computed preamp headroom from the true peak gain per frequency band instead of summing non-overlapping bass & vocal boosts, and capped software attenuation at a gentle **−1.5 dB max (`0.84×`)** so EQ stays punchy and loud even on Android OEM HALs that suppress `LoudnessEnhancer`.
- **Consistent UI Across Every Device**: Clamped global `MediaQuery.textScaler` (`0.90–1.15`), standardized `useMaterial3: true` + `VisualDensity.standard` in `EmberTheme`, and constrained docked `MiniPlayer` width on tablets/foldables.

## 🌟 What's New in v1.5.4

### 🎧 Background Playback on Recents, Local Library Artwork, Lossless FLAC/ALAC Streaming & Editorial UI Polish
- **Keep Playing When Closed from Recents**: Changed `AudioService` `stopWithTask` to `false` with smart `onTaskRemoved()` handling so active playback survives swiping Sine from Android Recents (while paused/idle playback still shuts down cleanly), plus a **`Keep Playing When Closed from Recents`** toggle in Settings.
- **Real Local Library Artwork Everywhere**: Added native Android (`MediaMetadataRetriever`, `ContentResolver.loadThumbnail`, MediaStore `albumart`, sibling folder `cover.jpg`/`folder.jpg`) and pure-Dart embedded cover extraction (FLAC `METADATA_BLOCK_PICTURE`, MP3 ID3v2 `APIC`/`PIC`, MP4/ALAC `covr`) rendered through the unified `SongArtwork` widget across Device Library, Downloads, History, Playlists, Queue, Mini Player, Now Playing (with dynamic cover colors), Car Mode, Notifications, and the 4×2 Home Widget.
- **Lossless FLAC & ALAC Streaming**: Added dedicated **Lossless (FLAC / ALAC)** search & category browsing powered by Internet Archive's public DRM-free FLAC/24-bit FLAC/ALAC catalog, curated 16-bit & 24-bit/96kHz FLAC audiophile radio streams (Radio Paradise & Mother Earth Radio), self-hosted **OpenSubsonic / Navidrome / Gonic** bit-perfect `format=raw` streaming, and direct `.flac`/`.alac`/`.wav`/`.aiff` HTTP(S) stream URL playback with honest live codec specs.
- **Grounded Editorial UI Refinement**: Removed decorative fake codec badges, shouting neon banners, and AI-buzzword copy while preserving Pure Black `#000000`, accent themes, fast playback, downloads, Romaji/translation lyrics, classic v1.4.3 Mini Player, and Walkman-grade DSP controls.

## 🌟 What's New in v1.5.3

### 👆 Precision Touch Isolation, Nested Scroll Hardening & Widget Lifecycle Fixes
- **Zero Accidental Touches on Sliders, EQ & Mini Player**: Migrated `SpotifyGraphEqualizer` from raw `Listener` pointers to GestureArena-aware `GestureDetector` tap/double-tap vs. vertical-drag handling, enforced `SliderInteraction.slideThumb` across DSP/pitch/speed/crossfade/Car Mode sliders, isolated `MiniPlayer` margin hits and action-cluster long presses, and blocked touch bleed-through on Car Mode controls.
- **Root-Depth Scroll Filtering & Unified Reorderable Sheets**: Filtered `NotificationListener<ScrollNotification>` events on Home, Search, and Category sheets to vertical root scrollers (`depth == 0`), unified `PlaylistDetailSheet` header and `SliverReorderableList` scrolling inside a single `CustomScrollView`, fixed `SynchronizedLyricsView` viewport centering + fling cooldowns + standalone song loading, and stabilized keyboard/safe-area spacing across shell tabs and bottom sheets.
- **Synchronous List Mutations & Safe Dialog/Overlay Lifecycles**: Committed `PlayerProvider` playlist/download deletions and reorders synchronously before async I/O to eliminate `Dismissible` crashes, introduced `TextControllerBuilder` so dialog controllers dispose safely after exit animations, fixed scrubber mid-drag unmount safety in `NowPlayingScreen`, disposed `OverlayEntry`/animation controllers cleanly, and added landscape/scanner/app-lock overflow and lifecycle guards.

## 🌟 What's New in v1.5.2

### 🎵 True Playlist vs. Infinite Mix Separation, Top-Layer Notifications & Pure Trending English Hits
- **Accurate Two-Type YouTube Playlist Classification**: Parsed YouTube's modern `lockupViewModel` and YouTube Music `musicResponsiveListItemRenderer` playlist rows (`WEB` + `WEB_REMIX`), separated finite editorial/curated playlists (`PL...`, `OLAK5uy_...`, `RDCLAK5uy_...`) from endless personalized YouTube Mixes (`RD<vid>`, `RDMM`, `RDAMVM`, `UL...`), stopped failed standard playlists from falling back into Infinite Mixes, and auto-repaired legacy mislabeled IDs in `Playlist.fromMap`.
- **Notifications Above Opened Playlist Screens + Loaded App Fonts**: Introduced root-Overlay `SineToast` notifications across playlist details, track options, library dialogs, scanner, QR, metadata, lyrics, queue, and shell errors so toasts always render above open modal sheets while enforcing `EmberTheme`'s `PlusJakartaSans` typography (`snackBarTheme` + `dialogTheme` + `prewarmFonts()`).
- **Front Page Curated Strictly to Real Trending English Hits**: Routed Home (`Today's Top Hits`) and genre categories through verified official English YouTube Music charts (`VLRDCLAK5uy_...` / US Top Charts) backed by `CatalogService.isRealEnglishTrendingTrack` — eliminating remixes, slowed/sped-up edits, AI-generated/leak tracks, and non-English spam.

## 🌟 What's New in v1.5.1

### ⚡ Instant Metrolist + NewPipe VISIONOS Audio Engine, 512 KiB Anti-Throttle Chunking & Restored Typography
- **Restored Reliable Playback + Fastest Sound Source (`Metrolist` + `NewPipeExtractor`)**: Switched Tier-0 fast InnerTube extraction from blocked/403-limited `ANDROID`/`IOS`/`ANDROID_VR` profiles to concurrent **`VISIONOS 0.1`** (`music.youtube.com`, backed by `/youtubei/v1/visitor_id` + `/sw.js_data` `visitorData` bootstrap) and **`VISIONOS 1.04`** (`youtubei.googleapis.com`), with **`ANDROID_KIDS 7.36.1`** fallback for kids tracks and peak **OPUS `itag 251` (48 kHz)** -> **AAC `itag 140` (44.1 kHz)** audio quality without PoToken or 1-MiB HTTP 403 drops.
- **512 KiB HTTP Range Anti-Throttle Streaming & Downloads**: Wrapped Media3 `DefaultHttpDataSource` in `GoogleVideoChunkedDataSource` inside `AudioPlayer.java` (`512 KiB` bounded HTTP `Range` chunks for `*.googlevideo.com`, matching `Metrolist`/`InnerTune`) and upgraded `DownloadService` to chunked `.googlevideo.com` Range downloads + `.webm`/`.m4a` container mapping — lifting buffering & download throughput from ~28 KiB/s to 300–550+ KiB/s.
- **Reverted App Typography Back to v1.4.10**: Removed the bundled static `.ttf` font assets (`assets/fonts/`) and restored `EmberTheme`'s original `GoogleFonts` (`Sora`, `PlusJakartaSans`, `SpaceGrotesk`) + `'monospace'` styling verbatim from `v1.4.10`.
- **Clean Header Isolation & Audio Processor Alignment**: Stopped injecting mismatched Chrome/Android headers onto `VISIONOS` / `ANDROID_KIDS` / `ANDROID_VR` CDN streams across `SineAudioHandler`, `DownloadService`, and `StemService`, passed `getCodecAdapterFactory()` into `MediaCodecAudioRenderer`, and added sample-alignment guarding in `PreSonicHeadroomAudioProcessor`.

## 🌟 What's New in v1.5.0

### ⚡ Instant Stream Start, Zero-Clip Slowed/Pitch DSP & Mix Differentiation
- **Instant Pooled InnerTube Resolution**: Added keep-alive TLS prewarming (`HttpClientPool.prewarmYouTube()`), sticky fastest-client tracking + concurrent `ANDROID`/`IOS` InnerTube race, pure AAC/Opus audio stream priority with client-matched playback headers, and `750ms` initial ExoPlayer buffer target so tracks start in milliseconds without quality loss.
- **Studio-Clean Slowed & Pitch Shifting**: Routed time-stretch and pitch scaling through Media3 `SonicAudioProcessor` (`setEnableAudioTrackPlaybackParams(false)`), inserted a zero-allocation `PreSonicHeadroomAudioProcessor` (-3.1 dB pre-Sonic headroom) before `SonicAudioProcessor` in `DefaultAudioSink`, stabilized codec operating rate transitions near `1.0x`, bypassed brickwall `LoudnessEnhancer` limiting when pitch/speed shifted, and persisted `pitchSemitones` cleanly across app restarts and settings backups.
- **Bundled Static App Typography**: Embedded static `Sora`, `PlusJakartaSans`, and `SpaceGrotesk` `.ttf` weights locally and enforced theme typography across dialogs, snackbars, bottom navigation, sheets, chips, and code views with zero offline system-font fallbacks.
- **Crystal-Clear Normal Playlist vs. Infinite YouTube Mix Differentiation**: Added explicit `isMix`/`isInfiniteMix` badges (`INFINITE MIX` vs `PLAYLIST`), auto-refilling cursors across Library, Playlist Detail, Queue Discovery, Backup Merge, and QR Share/Scanner screens.
- **Cleaner Home Screen & Strict Compilation/Top-10 Filtering**: Removed floating speaker overlays from Home tiles and Quick Access cards, banned 1-hour mixes/jukeboxes/full albums/Top-10/Top-50 videos across Home & Categories, and eliminated unfiltered search-page leaks.
- **Acapella, Karaoke & Full-App Reliability Sweep**: Fixed live BS-RoFormer Gradio 6 SSE error/timeout handling, enabled on-device BS-RoFormer fallback in `auto` mode, retired the dead `abidlabs` 503 endpoint, implemented Parametric DSP Vocal Focus / Karaoke Notch fallback in `SineAudioHandler`, guarded stem races, and fixed 12+ bugs across crossfade volume reset, video delete, LRCLib duration matching, sleep timer checkmarks, CarMode scrubbing, and `setAcousticPreset`.

## 🌟 What's New in v1.4.10

### 📱 Newer Android (13 / 14 / 15 / 16) EQ & Playback Compatibility Fixes
- **Fixed EQ Preventing Song Playback on Android 13–16 AIDL Audio HALs**: Eliminated eager priority-1000 `AudioEffect` activation on unstarted sessions, guarded all `Equalizer` / `LoudnessEnhancer` / `BassBoost` / deprecated `Virtualizer` binder calls in `AudioPlayer.java` & `just_audio.dart`, and added automatic `TYPE_RENDERER` DSP fallback recovery so songs always play cleanly even on strict OEM DSP stacks.
- **Non-Blocking DSP Restoration**: Bounded Dart DSP parameter sync wait inside `SineAudioHandler` and removed destructive mid-start EQ teardowns on `STATE_READY` so slow HAL queries never block playback start.
- **Android 12–16 Widget, Scoped Storage & Notifications Hardening**: Fixed cold-start Home Screen widget crashes (`ForegroundServiceStartNotAllowedException`), bounded widget bitmap decoding to prevent OOM, added `POST_NOTIFICATIONS` onboarding on Android 13+, prioritized granular media permissions (`READ_MEDIA_AUDIO`/`READ_MEDIA_VIDEO`) with full sandboxed `MediaStore` export, filtered `IS_PENDING`/`IS_TRASHED` & resolved SD-card `VOLUME_NAME` URIs, and unified Android 15/16 edge-to-edge system bars.

## 🌟 What's New in v1.4.9

### 🛑 Clean Task-Removal Shutdown & Rock-Solid Hardware EQ Persistence
- **Full Shutdown on App Close (`onTaskRemoved`)**: Enabled `android:stopWithTask="true"`, enabled `androidStopForegroundOnPause: true`, and wired `onTaskRemoved()` / `onNotificationDeleted()` to immediately halt ExoPlayer, deactivate audio focus, remove the notification, release wake locks, and stop the background service when Sine is closed from Recents. Minimizing to Home still preserves background playback as expected.
- **Native EQ Control Recovery & Route Re-Arming**: Eliminated Android `AudioEffect` empty-band permanent latching in `just_audio`, added process-level DSP state mirrors across player resets, verified `hasControl()` integrity on playback resume and `STATE_READY`, and registered `AudioDeviceCallback` to automatically re-arm EQ, BassBoost, and Virtualizer across Bluetooth/wired/speaker route switches.
- **Zero-Loss EQ Persistence**: Flushed EQ, Hearth Bass, and Vocal Clarity changes immediately on slider release and app pause/detach, and added `eqRevision` synchronization across EqualizerScreen and SoundShapingSheet.

## 🌟 What's New in v1.4.8

### 🎚️ Studio-Grade Hearth Bass & Crystal Vocal Clarity Engine
- **Hardware Sub-Bass (`BassBoost`) + 3D Stage (`Virtualizer`)**: Wired real Android `android.media.audiofx.BassBoost` (< 110 Hz hardware low-shelf) and `Virtualizer` DSP stages per `audioSessionId` directly inside our vendored `just_audio` `AudioPlayer` bridge.
- **Zero-Mud Frequency Shaping**: Fixed legacy Hearth Bass from bleeding +4.5 dB at 230 Hz into vocals; Hearth Bass now lifts sub/punch (< 140 Hz) while gently carving ~280 Hz vocal mud.
- **Dedicated Vocal Clarity & Presence Slider**: Carves 290 Hz boxiness while lifting 1 kHz vocal body, 2.85 kHz vocal presence, and crisp top-end air.
- **Live Harmonic Exciter & 3D Soundstage**: Both sliders now actively shape multi-band hardware EQ curves alongside native hardware virtualization and persistent settings backup.
- **Prominent Bass & Vocals Studio + Live Curve Overlay**: 1-tap Mastering Profiles (`Hearth + Vocals`, `Deep Hearth`, `Crystal Vocals`, `3D Studio Air`) sit right below the 6-band EQ spline with a real-time composite **Live DSP Output** curve overlay.

## 🌟 What's New in v1.4.7
- **Restored Classic v1.4.5 Sine Song Fetch & Audio Playback Configuration**:
  - Reverted the Metrolist Tier-0 `/player` extraction override and restored Sine's reliable multi-client `YoutubeExplode` cascade (`androidVr` → `ios` → `androidSdkless` → `[android, ios]`) with `YouTubeCipherService.unthrottleUrl` and progressive `itag 18` → `itag 140` → `itag 251` priority plus Piped/Invidious failover.
  - Restored Sine's classic ExoPlayer playback buffer targets (`1200ms` initial playback buffer, `2000ms` rebuffer duration), synchronous hardware EQ/DSP restoration prior to `play()`, and concurrent microtask SponsorBlock lookups.
  - Preserved all unified UI/theme consistency, OLED Black, uniform sheet borders, `Material` tile hierarchy fixes for Flutter `3.47.9`, AppLock flow suppression, Scoped Storage saving, HTML entity decoding, and search/category race-condition guards from `v1.4.6`.

---

## 🌟 What's New in v1.4.6
- **Unified Single-Theme Visual Polish & Spotify-Level Consistency**:
  - Harmonized every screen, modal bottom sheet, AlertDialog, SnackBar, Switch, button contrast (`EmberColors.onAccent`), and custom painter (`SpotifyGraphEqualizer`, `SynchronizedLyricsView`, `VinylDisc`, `SpectrumBars`, `FluidMeshGradientBackground`, `UpiDonationView`) to follow the active accent preset and Pitch Black OLED / Obsidian Dark theme seamlessly while preserving Sine's classic v1.4.3 aesthetic and OG MiniPlayer (`VinylDisc(size: 42)` + 120 FPS swipes).
  - Synced Android system navigation bar color reactively and eliminated `RenderFlex` overflows across compact viewports and enlarged font scales.
- **Metrolist-Inspired Instant Playback Pipeline**:
  - Added a persistent keep-alive `HttpClientPool` with YouTube TLS pre-warming on startup and a fast direct InnerTube `/player` Tier 0 extractor (`ANDROID_VR` -> `IOS`), prioritizing audio-only Opus/AAC streams (`itag 251` / `itag 140`) over muxed 360p video.
  - Lowered ExoPlayer initial `bufferForPlaybackDuration` to `400ms`, made hardware DSP restore non-blocking, and deferred secondary SponsorBlock/iTunes lookups so songs begin playing immediately.
- **Core Reliability, Scoped Storage & Race-Condition Fixes**:
  - Replaced cold-start `MANAGE_EXTERNAL_STORAGE` prompts with compliant Android 10+ MediaStore Scoped Storage publishing in `MainActivity.kt`, prevented transient SAF/Share/permission flows and brief app switches (`< 2s`) from triggering App Lock, deduplicated local audio scans across `/sdcard/` and `/storage/emulated/0/`, decoded HTML entities in Spotify/Apple Music imports, and guarded Home genre & Search pagination against out-of-order responses.

---

## 🌟 What's New in v1.4.5
- **Authentic Sine v1.4.3 UI Restored + Original OG MiniPlayer with 120 FPS Swipes**:
  - Reverted all screens and theme presets (`EmberTheme`) back to the crisp Sine `v1.4.3` Cobalt Blue aesthetic.
  - Restored the original pre-color-coded MiniPlayer (`surfaceContainerLow` dark glass surface, `outlineVariant` border, top `2.5px` hairline progress bar, untinted rotating `VinylDisc(size: 42)` with circular artwork peek, animated favorite heart, solid circular play/pause, and skip button) while preserving 120 FPS `ValueNotifier` horizontal swipe-to-skip, swipe-up to open Now Playing, and swipe-down/long-press to dismiss.
- **Native SAF Export/Import & Universal JSON Playlist Support**:
  - Added Android Storage Access Framework (`ACTION_CREATE_DOCUMENT`, `ACTION_OPEN_DOCUMENT`, and `FileProvider` Share Sheet) in `MainActivity.kt` so playlists, backups, and settings can be saved anywhere and imported reliably on Android 11–15 without intrusive `MANAGE_EXTERNAL_STORAGE` prompts.
  - Universal JSON parser sanitizes UTF-8 BOM and markdown code fences, supporting `SINE_PLAYLIST`, `SINE_BACKUP`, `SINE_SETTINGS`, raw song lists, and **NewPipe JSON playlist exports**.
- **NewPipe-Style Infinite Pagination Across Search, Categories, Playlists & YouTube Mixes**:
  - Removed finite single-page track caps across Search, Home genre pills (`All`, `Top Hits`, `Pop`, `Hip-Hop`, `Electronic`, `Lo-Fi`, `Rock`), Category Detail sheets, and imported YouTube playlists using InnerTube `continuationToken` pagination.
  - Fixed YouTube Mix (`RD...` / `RDCLAK...`) continuation token exhaustion so mixes seamlessly pivot to NewPipe's sliding-window `videoId + playlistId` cursor for truly infinite radio playback.
- **Native MediaStore Local Device Audio Scanner & Playback**:
  - Replaced Scoped-Storage-blocked `Directory.list()` scanning with native Android `MediaStore.Audio.Media` `ContentResolver` queries and full `content://` URI playback in `SineAudioHandler`.

---

## 🌟 What's New in v1.4.3
- **Restoration of the Classic MiniPlayer**: Faithfully brought back Sine's signature mini player layout featuring the iconic rotating `VinylDisc` artwork peek, top 2.5px hairline progress indicator, classic animated heart favorite, circular glowing play/pause, and skip controls. Preserved buttery 120 FPS horizontal skipping and vertical swipe dismissal without unnecessary rebuilds.
- **Legacy Screen & System-Wide UI Polish**:
  - **PulsePipe Home Tab**: Extracted `_HomeTrackTile` with per-tile surgical selectors (`isCurrent`, `isPlaying`, `isFav`), eliminating full-page rebuilds during playback updates and clearing all unused variable warnings.
  - **PulsePipe Library Tab**: Cleaned up unreferenced functions and redundant imports; hardened all modal dismissals with `mounted` context checks.
  - **Category Detail Sheet**: Modernized with dynamic primary theme accent colors (`Theme.of(context).colorScheme.primary`) and native OLED Black mode support (`EmberColors.pitchBlack`).
  - **AppLock Screen**: Upgraded PIN keypad and glowing lock icon with dynamic active theme accents and true OLED pitch-black background.
  - **Track Metadata Sheet**: Migrated artwork rendering to `CachedNetworkImage` for instantaneous offline caching, dynamic theme accent styling, and OLED Black support.
  - **Diagnostics & Telemetry**: Added dynamic theme indicator colors and OLED Black mode styling.
- **General Health & Bug Sweep**: Verified stream resolution, database backup/restore workflows, 100% clean `dart analyze` (0 errors, 0 warnings), and all 310+ automated tests passing.

---

## 🌟 What's New in v1.4.2
- **Studio-Grade Working Hardware Equalizer**: Fixed 7 deep EQ bugs across Dart & Android Java — eliminated knob drag snap-to-zero (`onPointerMove` double-tap collision), replaced blocking `await _player.play()` so EQ restores immediately on every track/resume, implemented log-frequency 6→5 band interpolation so `400 Hz` actively shapes audio, hardened `AudioPlayer.java` with elevated OEM priority (`1000`), eager `audioSessionId` allocation, and live state retention across Bluetooth/route changes.
- **Vivid Cover-Color Fluid Aurora & Zero-Blur GPU Glow**: Restored lush, unmistakably visible cover-matched fluid aurora waves with mathematically seamless `C∞` integer-harmonic 14s motion, and replaced `AmbientGlow`'s 94px per-frame Gaussian `BoxShadow` blurs with zero-blur GPU `RadialGradient` shaders (~40× faster).
- **120 FPS Maximize / Minimize & Classic-Color MiniPlayer**: Added full bottom-up sheet expansion with interactive swipe-down-to-minimize directly on `NowPlayingScreen`, paused background shaders during route slides for locked 60/120 FPS, and kept Sine's clean signature theme color on the MiniPlayer while preserving all swipe gestures.
- **Zero-Lag Settings & App-Wide Smoothness**: Cached `GoogleFonts` `TextTheme` in `EmberTheme`, converted Settings to lazy `ListView.builder` with surgical `context.select` and zero shared `DraggableScrollableSheet` conflicts, and eliminated every remaining `context.watch` / popped-context / sync disk I/O bug across Queue, Lyrics, Track Options, Library, and Car Mode.

---

## 🌟 What's New in v1.4.1

1. **True Perceptual Album Artwork Color Engine (`CoverColorService`)**:
   - Replaced title-hash rainbow approximations and single-pixel outlier picks with a **36-bucket circular hue quantizer** running on center-cropped `32×32` bitmaps directly from `CachedNetworkImageProvider` (zero redundant HTTP downloads, proper `ui.Image.dispose()` GPU memory cleanup).
   - Center-crop automatically ignores YouTube's `hqdefault.jpg` 16:9 black letterbox bars and corner watermarks.
   - Authentic monochrome/B&W cover handling (renders sophisticated graphite/silver instead of artificial neon colors) and real-time shared `paletteRevision` broadcast.

2. **True Cover-Matched Fluid Ambient Canvas & Executive MiniPlayer**:
   - **`FluidMeshGradientBackground`**: Now strictly driven by the real extracted artwork `CoverPalette` (zero title hashing), with unhurried 26-second cinematic drift and 1100ms smooth color cross-fade.
   - **Tactile Swipe-Down MiniPlayer Dismissal**: Swipe **down** on the MiniPlayer to smoothly fade, scale, and stop playback; swipe **up** to expand Now Playing; swipe **left/right** to skip tracks.
   - **Clean, Non-Gimmicky Professional Design**: Crisp 44×44 rounded-square cover art with Hero transition continuity, real cover-matched surface gradient, refined bottom progress hairline, and understated Material 3 navigation bar without toy-like icon bounce.

---

## 🌟 What's New in v1.4.0

1. **Bulletproof Backup, Settings & Playlist JSON Engine (Critical Bug Fixes)**:
   - **Fixed Fatal JSON Export Crash**: Resolved `JsonUnsupportedObjectError` caused by `Map<int, double>` equalizer band gain keys — all EQ band keys are now strictly JSON-safe strings across full backups and settings exports.
   - **Complete 23-Setting Unified Backup & Live Restore**: Full backups now export and immediately apply ALL 23 settings (EQ gains, presets, bass boost, theme, OLED pitch-black, speed, crossfade, gapless, gestures, loudness, skip silence) without needing an app restart.
   - **4-Tier Resilient File Export & Zero-Prompt Discovery**: Exports cascade through `/Sine-Music/Backups`, `/Download/Sine-Backups`, App External Storage, and App Documents. Restore scans all locations cleanly with colored format pills (`BACKUP`, `SETTINGS`, `PLAYLIST`) and 1-tap Clipboard Paste.
   - **Smart Playlist Merging & Android 9-14 Permission Fix**: Merging backups now combines new tracks into existing playlists instead of skipping duplicates, and storage permission checks never loop on legacy Android / MIUI devices.

2. **Flagship Smooth UI/UX Motion & 120 FPS Frame Optimization**:
   - **Animated Tab Transitions (`AnimatedIndexedStack`)**: Silky 220ms GPU-composited fade + micro-scale switching between Home, Search, and Library while preserving scroll state.
   - **Upgraded Floating MiniPlayer**: Smooth slide+fade entrance/exit, interactive horizontal drag-to-skip with spring displacement, cover-matched ambient border glow, and `AnimatedSwitcher` track cross-fades.
   - **Zero-Jank Surgical Selectors**: Eliminated full-tree `context.watch<PlayerProvider>()` rebuilds in `MiniPlayer`, `QueueDiscoveryScreen`, `PlaylistDetailSheet`, `SearchTab`, `SettingsScreen`, and `LyricsSheet`, plus removed `IntrinsicHeight` double-layout pass in `NowPlayingScreen`.
   - **Now Playing Polish**: Swipe left/right directly on the album cover to skip tracks, animated title/artist cross-fade, pull-to-refresh on Home Trending, and full OLED Pitch Black reactivity across every tab.

3. **Systematic Bug Fixes**:
   - Fixed `Liked Songs` playlist sheet not updating live and erroneously displaying Rename/Delete buttons.
   - Fixed loading spinner occasionally getting stuck on Play/Pause buttons when streams finish buffering.
   - Fixed synchronized lyrics lag on seek and widget artwork sync on play/pause.

---

## 🌟 What's New in v1.3.9

1. **Sub-200ms Instant Song Playback Restoration**:
   - Replaced latency-heavy client cascade with `YoutubeApiClient.androidVr` as primary manifest endpoint (~580ms resolution).
   - Candidate Stream #1 restored to **Progressive MP4 (`muxedMp4` itag 18, 360p container with AAC audio)** — immune to YouTube DASH throttling and HTTP 403 Forbidden token gates, decodes instantly in ExoPlayer.
   - Fixed ExoPlayer seek stalls by initializing `setUrl()` with `initialPosition: Duration.zero`.

2. **Standalone Settings & Playlist JSON Extraction System**:
   - **Export Settings JSON**: Dedicated modal in Settings to extract equalizer gains, presets, theme choices, and playback configuration to `.json` files or clipboard.
   - **Export Playlist JSON**: Added export action in Playlist Detail view to save portable single-playlist JSON (`SINE_PLAYLIST`) or copy to clipboard.
   - **Universal Smart JSON Importer**: Directly in Library Add Menu (`Import Playlist / Backup from JSON`) and Settings screen, auto-detecting `SINE_PLAYLIST`, `SINE_SETTINGS`, or `SINE_BACKUP` schemas.
   - **Resilient 3-Tier Storage Fallback**: Backups save to `/Sine-Music/Backups/`, fallback to `Documents/Backups/`, and fallback to documents root, ensuring 0% permission failures across all Android versions.

3. **Ultra-Fast Testing & Zero-Glitch Performance**:
   - Lean test execution with sub-2s execution.
   - Complete verification across audio streams, playlist exports, and backup schemas.

---

## 🌟 What's New in v1.3.8

1. **Instant Sub-300ms Song Playback & InnerTube Latency Elimination**:
   - Reordered InnerTube client cascade to prioritize `androidSdkless` and `ios` profiles, bypassing the failing PO token checks and 3-4s timeout delays introduced by YouTube in 2026.
   - Stream extractor now prioritizes lightweight, standalone AAC MP4 (itag 140, ~128 kbps pure audio, ~3 MB) and WebM Opus (itag 251, ~160 kbps pure audio) over bulky 50-100 MB muxed video streams.
   - Replaced sequential stream cipher unthrottling with high-concurrency parallel unthrottling.
   - Streamlined initial playback position passing directly into ExoPlayer `setUrl()` to eliminate secondary HTTP range request seek overhead.
   - Immediate next-track prefetching on queue updates for instant track switching.

2. **Continuous Dynamic Album Cover Ambient Light Aura**:
   - Real-time dominant, secondary, and accent color extraction from song album artwork using fast native 24x24 bitmap sampling.
   - Player ambient lighting halo dynamically matches the exact color scheme of the currently playing song's artwork.
   - Continuous 24-second orbital halo rotation and smooth 3.6-second breathing pulse that never restarts, stutters, or jumps when tracks change.
   - Smooth 1000ms `Color.lerp` cross-fade between colors during song transitions.

3. **Color-Matched Dynamic Vinyl Disc Label**:
   - Vinyl record center label and radial sheen dynamically rendered using the song artwork's vibrant palette with micro-grooves and metallic spindle rim.
   - Continuous smooth rotation synchronized with playback state without resetting across widget rebuilds.

---

1. **Responsive, Overflow-Free Lyrics Toolbar**:
   - The floating toolbar with `Karaoke`, `Translate`, `Romaji`, and `Story Card` pills is now dynamically width-constrained and horizontally scrollable with bouncing physics.
   - Fits comfortably on compact displays (e.g. Redmi Note 5 Pro 360dp width) and split-screen mode without clipping or pixel overflow errors.

2. **Multi-Line Story Card Selection (Up to 4 Lines)**:
   - Users can now select up to 4 lyric lines for export into visual story cards.
   - Built-in interactive line selector lets you tap to toggle any lines across the song with real-time card preview updates and timestamp sorting.

3. **Public Storage & MediaScanner Gallery Export**:
   - Lyric Story Cards are saved directly to public storage: `/storage/emulated/0/Pictures/Sine/` (or standard public Pictures directory).
   - Automatically registers with Android's system `MediaScannerConnection` so exported cards show up instantly in Google Photos, Gallery, and file managers.
   - Includes a floating SnackBar notification with a 1-tap "OPEN" action to launch the system image viewer.

4. **Pure Equalizer Architecture (Reverted Unwanted EQ Overrides)**:
   - Reverted artificial band additions in the hardware Equalizer; removed intrusive sliders from the Sound Shaping sheet.
   - Clean separation of pure graphic EQ presets and hardware bass boost, guaranteeing untouched acoustic curves.

5. **Distortion-Free Speed & Pitch Processing**:
   - Eliminated audio effect rebinding on playback parameter updates (`setSpeed` / `setPitch`), preventing ExoPlayer buffer stutter and digital pops.
   - Enforced 0.0 dB target gain and automatic disabling of `LoudnessEnhancer` whenever audio tempo or pitch is modified, preventing Sonic SOLA constructive interference clipping.

6. **Continuous Orbital Fluid Mesh Gradient**:
   - Fluid background mesh animation now runs continuously without jarring restarts, phase jumps, or resets on track transitions or pause/play toggles.
   - Smooth 1.4-second palette cross-fading when songs change.
   - Isolated in an independent GPU compositing `RepaintBoundary` to maintain a sustained 120 FPS experience across all screens.

1. **Loudness Normalization (ReplayGain / EBU R128 Leveling)**:
   - Automated target loudness balancing across tracks using Android `LoudnessEnhancer` audio effects session, preventing abrupt volume spikes when transitioning between songs.
2. **Skip Silence / Dead Air Trimming**:
   - Automated trimming of dead air and leading silence at the start of tracks for immediate, punchy transitions.
3. **1-Tap Slowed + Reverb & Nightcore Modes**:
   - Instant acoustic transformation chips in Sound Shaping:
     - 🌙 **Slowed + Reverb**: 0.85x speed with -2 semitone pitch shifting, deep spatial widening, and resonant sub-bass.
     - ⚡ **Nightcore**: 1.25x speed with +3 semitone pitch shifting, crisp vocal air EQ, and fast rhythmic punch.
4. **Dynamic Bass Exciter & 3D Spatializer Dials**:
   - Dedicated hardware sound shaping sliders: dynamic sub-bass harmonic resonance and 3D stereo widening simulation.
5. **Fluid Mesh Gradient / Dynamic Palette Glow**:
   - Ambient, breathing 3-point radial gradient glow dynamically extracted from current track artwork and rendered behind the vinyl player disc in Now Playing.
6. **Shareable Lyric Story Cards**:
   - Select 1–4 favorite lyric lines from the synchronized karaoke view, choose from 4 aesthetic glassmorphic palettes (`OLED Glass`, `Sunset Aura`, `Cyber Neon`, `Minimal Obsidian`), and render/share high-resolution PNG story cards.
7. **Minimalist Car / Driving Mode**:
   - High-contrast, distraction-free driving UI with giant 92dp touch targets, prominent track typography, and horizontal swipe gestures (swipe left/right to skip). Accessible directly from the Now Playing header.
8. **Local Device Music Scanner (Hybrid Player)**:
   - Indexes local offline audio files (`.mp3`, `.m4a`, `.flac`, `.wav`, `.aac`, `.ogg`) stored on `/storage/emulated/0/Music` and `Download`, playing device music side-by-side with online YouTube tracks.
9. **Spotify & Apple Music Playlist Importer**:
   - Paste any public Spotify or Apple Music playlist link to automatically resolve titles and artists to direct YouTube streaming audio equivalents without needing Spotify API keys.
10. **Aesthetic Playlist Covers**:
    - Choose from 6 procedurally rendered geometric gradient themes (`Neon Pulse`, `Midnight Violet`, `Cyber Amber`, `Aurora Wave`, `Hyper Pink`, `Obsidian Minimal`) or device photos for custom playlist artwork.
11. **Native Motion Gestures (Shake to Skip & Flip to Pause)**:
    - Hardware accelerometer integration: physical shake to advance track, and flip phone face down to pause (face up to resume).
12. **Android Auto Support**:
    - Declared automotive media service metadata (`automotive_app_desc.xml`) for seamless integration with Android Auto dashboard head units.
13. **Notification-Style Widget with Real Album Art**:
    - Upgraded home screen widget with asynchronous background artwork loading, rounded corners, and full Redmi Note 5 Pro MIUI whitelist compatibility.
14. **Jitter-Free 120 FPS List Scrolling**:
    - Optimized list rendering with `cacheExtent: 800`, `RepaintBoundary` isolation, and unified `BouncingScrollPhysics` across all tabs.

---

## 🌟 What's New in v1.3.4

1. **Android Media Notification-Panel Style Widget**:
   - Redesigned home screen widget styled directly after modern Android media notification shades: rounded artwork card container, prominent track title, subtitle, horizontal progress bar scrubber line, and circular accent play/pause controls.
   - Purged Android 12 (API 31) metadata attributes (`targetCellWidth`, `targetCellHeight`) that caused parser rejections in older launchers (e.g. Xiaomi Redmi Note 5 Pro MIUI 10/11/12 launcher `com.miui.home`).
   - Retained strict RemoteViews whitelist compliance (no bare `<View>` tags, no dynamic attributes).

2. **Downloaded Videos Section & External Gallery / MP4 Player Support**:
   - Added dedicated "Downloaded Videos" gallery in the Library tab alongside downloaded audio with an intuitive sub-tab switcher (`Audio` / `Videos`).
   - Registered `androidx.core.content.FileProvider` and native Android intent handler (`openVideo`) with `Intent.FLAG_GRANT_READ_URI_PERMISSION`, allowing videos to open seamlessly in your device's default Gallery, Google Photos, VLC, or MX Player.
   - Includes full video metadata (title, artist, formatted size in MB) and dismissible swipe-to-delete with undo.

3. **Playlist Reordering & Dismissible Swipe-to-Delete**:
   - Added drag-and-drop track reordering with haptic feedback to playlist detail screens and downloaded lists.
   - Added dismissible swipe-to-delete with red trash indicators and undo action SnackBars across playlists and library items.

4. **Trending Electric & Dance Section with Anti-Spam Curation**:
   - Refocused the trending category on verified electronic, dance, and chart-topping English tracks.
   - Implemented strict track validation: capped maximum duration to 8 minutes (480s) and blacklisted long mixes, compilations, "Top HITS 2026", and in-video playlists.

5. **App-Wide 120 FPS Butter Smoothness & Rebuild Elimination**:
   - Eliminated broad root `context.watch<PlayerProvider>()` across Home, Search, and Library tabs, replacing them with granular `context.select` hooks.
   - Idle tabs now experience zero rebuild overhead during background audio playback, eliminating micro-stutters and dropped frames.

---

## 🚀 Key Features

| Category | Capability | Technical Details |
| :--- | :--- | :--- |
| **Acoustics** | **Hardware 6-Band Graph Equalizer** | Interactive touch-draggable Bezier spline visualizer across `60 Hz`, `150 Hz`, `400 Hz`, `1 kHz`, `2.4 kHz`, `15 kHz` with 25 studio presets and floating dB tooltips. |
| **Acoustics** | **Native AudioTrack Speed & Pitch** | Native platform hardware playback parameters with direct audio effect retention, zero metallic distortion, and transparent headroom. |
| **Discovery** | **Curated Genre Deep Explorer** | High-precision genre browsing powered by iTunes Search API with instant 'Play All', 'Shuffle', and direct YouTube stream resolution. |
| **Theming** | **Dynamic Accent Themes & Color Studio** | 8 vibrant presets (Electric Blue, Emerald Green, Sunset Orange, Crimson Red, Electric Yellow, Neon Purple, Monochromatic, Custom) with real-time app repaint and custom RGB slider/hex color studio in Settings. |
| **Widgets** | **Instant-Hydration Home Screen Widget** | 4x2 responsive Android widget with immediate state restoration upon placement and direct in-process audio transport controls (Play/Pause, Next, Previous). |
| **Acoustics** | **Native ExoPlayer DSP Engine** | Multi-candidate stream cascade prioritizing Progressive Muxed MP4 (itag 18) for instant hardware decoding, with standalone AAC (128 kbps) and WebM Opus (160 kbps) fallbacks. |
| **Playback** | **Smart Sleep Timer** | Drift-compensated countdown timer resilient to Android Doze mode, with "End of Track" sleep support. |
| **Playback** | **Gapless Crossfade** | Configurable audio crossfade for smooth, continuous transitions between tracks. |
| **Lyrics** | **Synchronized Karaoke Lyrics** | Auto-scrolling LRC lyrics from LRCLIB with millisecond tap-to-seek and tempo-modified guard. |
| **Offline** | **Public Storage Vault** | Direct track downloads to `/storage/emulated/0/Sine-Music` with embedded ID3 metadata and artwork. |
| **Sharing** | **Sine QR Code** | 100% offline, on-device QR generator & scanner for sharing tracks and playlists without internet. |
| **Security** | **App Lock** | Local 4-digit PIN authentication securing your library and downloads. |
| **Discovery** | **Audile Music Detection** | Live microphone acoustic recognition radar with real-time waveform visualization, AudD/Shazam multi-provider matching, and instant 1-tap playback & library save. |

---

## 📐 Architecture & Playback Pipeline

Sine utilizes a robust multi-tier fallback architecture ensuring uninterrupted streaming even when YouTube applies throttling or signature cipher updates:

```mermaid
flowchart TD
    A["Song Selected (UI / Queue / Widget)"] --> B["PlayerProvider.playSong()"]
    B --> C{"Is Song Downloaded Locally?"}
    C -- "Yes" --> D["ExoPlayer plays Local File (0ms latency)"]
    C -- "No" --> E["StreamResolverService"]

    E --> F["Check In-Memory Cache (30 min TTL)"]
    F -- "Hit" --> G["YouTubeImporterService Candidates"]
    F -- "Miss" --> H["InnerTube Multi-Client Manifest Query"]

    H --> I["Priority 1: Standalone AAC (itag 140)"]
    H --> J["Priority 2: Progressive Muxed MP4 (itag 18)"]
    H --> K["Priority 3: WebM Opus (itag 251)"]

    I & J & K --> L["Native ExoPlayer Hardware Pipeline"]
    L --> M["Hardware 6-Band Graph Equalizer"]
    M --> N["Transparent Dynamic Headroom Limiter"]
    N --> O["AudioTrack Output to DAC / Headphones"]
```

---

## 🛡️ FOSS & Privacy Guarantee

- **Zero Telemetry**: No Google Analytics, Firebase Analytics, Crashlytics, or tracking SDKs compiled into the binary.
- **Zero Logins Required**: No Google accounts, OAuth tokens, or credential harvesting.
- **Complete Local Independence**: Offline database stored in on-device SQLite (`sqflite`), completely accessible to the user.
- **GNU GPL-3.0**: 100% Free and Open-Source Software forever.

---

## 📲 Installation Guide

### 1. Direct GitHub Release APK
1. Download the latest release: [**Sine-v1.5.5.apk**](https://github.com/taezeem14/Sine/releases/latest/download/Sine-v1.5.5.apk).
2. Open the `.apk` on your Android device (Android 8.0+ Oreo or newer).
3. If prompted, allow "Install from Unknown Sources" in Android Settings.
4. Launch Sine and start streaming immediately!

### 2. ADB CLI Deployment
If your phone is connected via USB debugging:
```bash
adb install -r Sine-v1.5.5.apk
```

---

## 🎮 Gestures & Quick Controls

| Gesture / Action | Location | Outcome |
| :--- | :--- | :--- |
| **Swipe Down Mini Player** | Bottom of Screen | Dismisses active track |
| **Swipe Right on Track** | Any Song Tile | Adds track to the top of the Up Next Queue |
| **Tap Lyrics Line** | Synchronized Lyrics View | Seeks playback directly to that lyric timecode |
| **Long Press Track** | Any Playlist / Search List | Opens Track Options (Add to playlist, download, share) |
| **Draggable EQ Node** | Graph Equalizer Screen | Adjusts gain on any of the 6 calibrated audio bands |
| **Double-Tap EQ Node** | Graph Equalizer Screen | Resets that individual band to `0.0 dB Unity` |

---

## 🧑‍💻 Building from Source

### Prerequisites
- [Flutter SDK](https://flutter.dev) (v3.24.0 or higher, stable channel)
- [Android SDK](https://developer.android.com/studio) (API 34+ / Platform-tools installed)
- [Java Development Kit (JDK)](https://adoptium.net) (Version 17)

### Build Commands:
```bash
# 1. Clone the repository
git clone https://github.com/taezeem14/Sine.git
cd Sine

# 2. Fetch dependencies
flutter pub get

# 3. Verify static analysis
flutter analyze lib test

# 4. Run automated test suite
flutter test test/v131_eq_and_genre_test.dart

# 5. Build signed production APK
flutter build apk --release --no-tree-shake-icons
```

The compiled release APK will be located at:
```text
build/app/outputs/flutter-apk/app-release.apk
```

---

## 💖 Support the Project (UPI)

Sine is free, ad-free, and independently crafted with immense care. If Sine saves you from monthly subscription costs, consider tipping the creator:

<div align="center">

**UPI ID**: `7006616470@fam`  
**Beneficiary**: *Muhammad Taezeem Tariq*  
*Supported across Google Pay, PhonePe, Paytm, BHIM, and FamPay.*

</div>

---

## 👑 Credits & License

- **Created & Maintained by**: **Muhammad Taezeem Tariq** ([@taezeem14](https://github.com/taezeem14))

---

## 📜 Open Source Credits & Attribution (GPL-3.0)

Sine is proud to be built upon and inspired by the global Free and Open Source Software (FOSS) ecosystem. In strict adherence to the **GNU General Public License v3.0 (GPL-3.0)** and respective permissive licenses, we gratefully acknowledge and attribute the following outstanding open-source projects:

| Project | Authors / Organization | License | Repository | Role & Architectural Contribution |
| :--- | :--- | :--- | :--- | :--- |
| **Audile** | [AudileTeam](https://github.com/AudileTeam) | **GPL-3.0** | [AudileTeam/Audile](https://github.com/AudileTeam/Audile) | Open-source Android music player and recognition client. Inspires Sine's persistent foreground audio playback service and media notification lifecycle. |
| **zemer-cipher** | [ZemerTeam](https://github.com/ZemerTeam) | **GPL-3.0** | [ZemerTeam/zemer-cipher](https://github.com/ZemerTeam/zemer-cipher) | Specialized YouTube signature cipher solver and stream signature de-obfuscation algorithms, providing resilient stream extraction fallback. |
| **BetterLyrics** | [boidushya](https://github.com/boidushya) / [better-lyrics](https://github.com/better-lyrics) | **GPL-3.0** | [boidushya/better-lyrics](https://github.com/boidushya/better-lyrics) | High-fidelity synchronized lyrics engine. Inspires Sine's real-time karaoke LRC lyrics renderer, metadata normalization, and millisecond offset calibration. |
| **Metrolist** | [MetrolistGroup](https://github.com/MetrolistGroup) | **GPL-3.0** | [MetrolistGroup/Metrolist](https://github.com/MetrolistGroup/Metrolist) | Modern Material YouTube Music client for Android. Inspires Sine's queue management, offline track caching pipelines, and playlist storage architecture. |

### Additional Upstream FOSS Acknowledgments
- **[Team NewPipe / NewPipeExtractor](https://github.com/TeamNewPipe/NewPipeExtractor)** (GPL-3.0) — The gold standard for tracker-free, privacy-first YouTube extraction, Mix sliding-window continuation, and `visitorData` handling.
- **[InnerTune](https://github.com/z-huang/InnerTune)** & **[OuterTune](https://github.com/OuterTune/OuterTune)** (GPL-3.0) — InnerTube multi-client negotiation & playback hardening patterns.
- **[Harmony-Music](https://github.com/anandnet/Harmony-Music)** & **[SimpMusic](https://github.com/maxrave-dev/SimpMusic)** (GPL-3.0) — Flutter YouTube audio architecture and metadata/lyrics ecosystem references.
- **[YouTube.js (youtubei.js)](https://github.com/LuanRT/YouTube.js)** & **[pear-desktop](https://github.com/pear-devs/pear-desktop)** (MIT) — InnerTube client contexts and stream negotiation references.
- **[YoutubeExplode](https://github.com/Hexer10/YoutubeExplode)** (LGPL-3.0) — High-performance Dart YouTube metadata parser and stream extraction engine.
- **[just_audio](https://github.com/ryanheise/just_audio) & [audio_service](https://github.com/ryanheise/audio_service)** by Ryan Heise — Professional background audio playback engine for Flutter.
- **[LRCLIB](https://lrclib.net/)** — Open crowd-sourced synchronized lyrics database.
- **[SponsorBlock](https://sponsor.ajay.app/)** — Open-source crowd-sourced database for skipping promotional segments.

### ⚖️ License
Sine is free software released under the **GNU General Public License v3.0 (GPL-3.0)**. You can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation. See [LICENSE](LICENSE) for details.
