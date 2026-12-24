<div align="center">

<a href="https://taezeem.is-a.dev/Sine/">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme-banner-dark.jpg" />
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/readme-banner-light.jpg" />
    <img alt="Sine — Open-Source Hi-Fi Music Client for Android" src="docs/assets/readme-banner-dark.jpg" width="100%" />
  </picture>
</a>

<br />

**Open-source Android music client combining Lossless FLAC/ALAC streaming, fast YouTube Opus extraction, a 6-band hardware DSP equalizer, and local-first privacy.**

<br />

[![Version](https://img.shields.io/badge/Version-v1.5.5%20(Build%2056)-ff4d88?style=flat-square&logo=android&logoColor=white)](https://github.com/taezeem14/Sine/releases/latest)
[![Release Build](https://img.shields.io/github/actions/workflow/status/taezeem14/Sine/release.yml?style=flat-square&logo=githubactions&logoColor=white&label=CI%20Build&color=1f2328)](https://github.com/taezeem14/Sine/actions)
[![Downloads](https://img.shields.io/github/downloads/taezeem14/Sine/total?style=flat-square&logo=github&logoColor=white&label=Downloads&color=ff4d88)](https://github.com/taezeem14/Sine/releases)
[![Android](https://img.shields.io/badge/Android-8.0%2B-3ddc84?style=flat-square&logo=android&logoColor=white)](https://github.com/taezeem14/Sine/releases/latest)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-2f81f7?style=flat-square)](LICENSE)
[![Stars](https://img.shields.io/github/stars/taezeem14/Sine?style=flat-square&logo=github&logoColor=white&color=1f2328)](https://github.com/taezeem14/Sine/stargazers)

<br />

**[Download Sine-v1.5.5.apk](https://github.com/taezeem14/Sine/releases/latest/download/Sine-v1.5.5.apk)** &nbsp;·&nbsp; [Website](https://taezeem.is-a.dev/Sine/) &nbsp;·&nbsp; [Features](#features) &nbsp;·&nbsp; [Install](#installation) &nbsp;·&nbsp; [Architecture](#architecture) &nbsp;·&nbsp; [Build](#building-from-source) &nbsp;·&nbsp; [Changelog](#changelog) &nbsp;·&nbsp; [Issues](https://github.com/taezeem14/Sine/issues)

</div>

---

## Why Sine?

Most streaming apps lock basic audio controls behind monthly subscriptions, inject ads and algorithmic clutter, and phone home with listening telemetry. Sine keeps everything local, fast, and under your control.

| | Sine (GPL-3.0) | Typical Streaming Apps |
| :--- | :--- | :--- |
| **Ads & Subscriptions** | Zero ads, completely free | Paid tiers or ad interruptions |
| **Account & Tracking** | No login, no analytics, zero telemetry | Mandatory account & profiling |
| **Lossless Streaming** | Internet Archive FLAC/ALAC, FLAC radio, Navidrome / OpenSubsonic | Locked to premium tiers or unavailable |
| **YouTube Audio** | Concurrent `VISIONOS` Opus 48 kHz / AAC + 512 KiB chunking | Browser/webview wrappers or throttled streams |
| **Equalizer & DSP** | 6-band hardware EQ, 25 presets, `BassBoost`, `Virtualizer`, `-1.5 dB` cap | Basic 5-band sliders or none |
| **Local Library** | Real embedded FLAC/MP3/M4A cover art + MediaStore playback | Online-only or missing covers |
| **Library Ownership** | Local JSON backups, playlists & `Music/Sine-Music` downloads | Locked inside cloud servers |

---

## Features

### Lossless & Fast Streaming
- **Lossless FLAC & ALAC** — Search and stream DRM-free 16-bit/24-bit FLAC and ALAC directly from Internet Archive, tune into live 16-bit FLAC radio (**Radio Paradise** Main/Mellow/Rock/Global with live album art via `api.radioparadise.com/api/now_playing`, plus **JB Radio-2**), paste any direct `.flac`/`.alac`/`.wav`/`.aiff` HTTP(S) URL, or connect your self-hosted **Navidrome / Gonic / OpenSubsonic** server (`format=raw&maxBitRate=0`).
- **Fast YouTube Extraction** — TLS keep-alive prewarming (`HttpClientPool`) paired with concurrent `VISIONOS 0.1` / `1.04` InnerTube resolution, `ANDROID_KIDS` / `YoutubeExplode` / Piped failover, and `512 KiB` HTTP `Range` anti-throttle chunking (`GoogleVideoChunkedDataSource`).
- **Clean Discovery** — Verified English YouTube Music charts and strict compilation filtering blocking `Top 10`/`Top 20`/`Top 50`/`Top 100`, spelled-out countdowns, playlists, mixtapes, full albums, and 1-hour mixes.
- **Playlist vs. Infinite Mix Separation** — Clearly distinguishes finite curated playlists (`PL...`, `OLAK5uy_...`) from endless YouTube Mixes (`RD...`, `UL...`) with NewPipe-style continuation tokens across Home, Search, and Playlists.

### Hardware DSP & Audio Shaping
- **6-Band Hardware Graph Equalizer** — Draggable Bezier curve across `60 Hz`, `150 Hz`, `400 Hz`, `1 kHz`, `2.4 kHz`, and `15 kHz` with **25 studio presets**, live DSP curve overlay, and double-tap reset to `0.0 dB`.
- **Hearth Bass & Vocal Clarity** — Native Android `BassBoost` low-shelf and `Virtualizer` 3D stage bound per `audioSessionId`, with zero-mud frequency shaping and true per-band peak headroom capped at **-1.5 dB max (`0.84x`)** so EQ stays loud on strict OEM Android HALs.
- **Studio-Clean Speed & Pitch** — Media3 `SonicAudioProcessor` paired with `PreSonicHeadroomAudioProcessor` (`-3.1 dB` pre-Sonic cushion) for artifact-free Slowed + Reverb, Nightcore, and semitone pitch shifts.
- **Playback Extras** — Loudness normalization (EBU R128), skip silence, gapless playback, configurable crossfade, Doze-resilient sleep timer, and SponsorBlock segment skipping.

### Lyrics, Stems & Recognition
- **Synchronized Karaoke Lyrics** — Auto-scrolling LRC & word-synced lyrics via **LRCLIB** and **BetterLyrics**, tap-to-seek timestamps, Romaji transliteration, translation support, and shareable 1–4 line **Lyric Story Cards** exported to `Pictures/Sine/`.
- **Vocal / Instrumental Isolation** — Optional **Vocals Only** and **Instruments Only** modes with BS-RoFormer, Demucs v4, YouTube studio match, and instant offline parametric DSP notch fallback.
- **Acoustic Track Recognition** — Built-in **Audile** music detector using live microphone capture with waveform radar and 1-tap play/save.

### Local Library, Artwork & Portability
- **Real Local Artwork Everywhere** — Native Android (`MediaMetadataRetriever`, `ContentResolver.loadThumbnail`, MediaStore `albumart`, folder `cover.jpg`/`folder.jpg`) plus pure-Dart header-only extraction for FLAC (`METADATA_BLOCK_PICTURE`), MP3 (ID3v2 `APIC`/`PIC`), and M4A/ALAC (`covr`). Unified across Device Library, Downloads, History, Playlists, Queue, Mini Player, Now Playing (+ dynamic cover color palette), Car Mode, Notifications, and the 4x2 Home Widget.
- **Offline Downloads Vault** — Saves audio & video cleanly via Android Scoped Storage MediaStore to `Music/Sine-Music` (with chunked `.googlevideo.com` Range downloads and automatic disk resync).
- **Universal JSON Backups & Sharing** — Export/import `SINE_BACKUP`, `SINE_SETTINGS` (OpenSubsonic passwords are never exported), `SINE_PLAYLIST`, and NewPipe JSON playlists via native SAF, plus **100% offline QR codes** for track/playlist sharing.
- **Background Recents Survival** — Active playback continues when swiping Sine away from Android Recents by default (while paused/idle sessions and dismissed notifications shut down cleanly), toggleable in **Settings → Keep Playing When Closed from Recents**.

### Interface & Experience
- **OLED Pure Black (`#000000`) & Accent Studio** — 8 accent presets plus custom RGB/hex picker, consistent cross-device typography scaling (`textScaler` clamped `0.90–1.15`), classic `v1.4.3` Mini Player with 120 FPS swipe gestures, **Driving / Car Mode**, **Shake to Skip / Flip to Pause**, **4-digit App Lock PIN**, and a live **Diagnostics & Log Extractor**.

---

## Installation

> [!IMPORTANT]
> **Requirements:** Android **8.0 (Oreo)** or newer. Universal APK (~82.5 MB), built and signed in GitHub Actions CI.

### Direct APK Download
1. Download [**Sine-v1.5.5.apk**](https://github.com/taezeem14/Sine/releases/latest/download/Sine-v1.5.5.apk) from GitHub Releases.
2. Open the `.apk` on your Android device and allow **Install from Unknown Sources** if prompted.
3. Launch Sine — no sign-in or setup required.

### Update via ADB (preserves library & EQ)
```bash
adb install -r Sine-v1.5.5.apk
```

> [!TIP]
> **Optional self-hosted lossless setup:** Public Internet Archive FLAC/ALAC and FLAC radio stations work out of the box under **Search → Lossless**. To connect your own **Navidrome**, **Gonic**, or **OpenSubsonic** server, open **Settings → Lossless Streaming (FLAC / ALAC)**, enter your server URL/username/password, tap **Test**, and save.

---

## Gestures & Quick Controls

| Gesture | Where | Action |
| :--- | :--- | :--- |
| **Swipe Left / Right** | Mini Player or Now Playing art | Skip to next / previous track |
| **Swipe Up / Tap** | Mini Player | Expand Now Playing screen |
| **Swipe Down / Long Press** | Mini Player | Dismiss & stop playback |
| **Swipe Right** | Song tile | Insert track at top of Up Next queue |
| **Tap Lyric Line** | Synchronized Lyrics | Seek playback to exact timestamp |
| **Drag EQ Node** | Equalizer Studio | Adjust gain across any of the 6 bands |
| **Double-Tap EQ Node** | Equalizer Studio | Reset that band to `0.0 dB` |
| **Shake Phone / Flip Down** | Anywhere (optional in Settings) | Skip track / pause & resume playback |

---

## Architecture

Sine routes every track through a resilient multi-source audio pipeline before binding directly to Android's native audio effects stack:

```mermaid
flowchart TD
    A["Track Selected (UI / Queue / Widget)"] --> B["PlayerProvider"]
    B --> C{"Local or Downloaded?"}
    C -- "Yes" --> D["Media3 ExoPlayer (0ms Local File / MediaStore)"]
    C -- "No" --> E{"Direct Lossless Stream?"}
    E -- "FLAC / ALAC / Subsonic" --> F["LosslessStreamService (Archive / Radio / OpenSubsonic Raw)"]
    E -- "YouTube / Search" --> G["StreamResolverService (30m Cache + Pooled TLS)"]
    G --> H["VISIONOS 0.1 / 1.04 Race + 512 KiB Range Chunks"]
    H -- "Fallback" --> I["ANDROID_KIDS -> YoutubeExplode -> Piped"]
    F & H & I --> J["Media3 ExoPlayer + GoogleVideoChunkedDataSource"]
    D & J --> K["PreSonicHeadroom (-3.1 dB on Speed/Pitch) -> SonicAudioProcessor"]
    K --> L["Hardware 6-Band EQ + BassBoost + Virtualizer"]
    L --> M["True Per-Band Peak Headroom (max -1.5 dB)"]
    M --> N["AudioTrack -> DAC / Bluetooth / Speakers"]
```

<details>
<summary><b>Repository Layout</b></summary>

```text
Sine/
├── android/                  # Kotlin MainActivity (MediaStore, SAF, artwork extractor), 4x2 Widget, Manifest
├── assets/icon/              # App icons & launcher assets
├── docs/assets/              # Adaptive dark/light README hero banners
├── lib/
│   ├── constants/            # AppConstants (version, build, links)
│   ├── models/               # Song, Playlist, SavedPlaybackSession
│   ├── providers/            # PlayerProvider (playback, queue, search, DSP, settings state)
│   ├── screens/              # Home, Search, Library, NowPlaying, EQ, Settings, Car Mode, Diagnostics
│   ├── services/             # 27 focused services (InnerTube, Lossless, Artwork, Lyrics, Stems, Storage...)
│   ├── theme/                # EmberTheme (OLED Black, accent presets, GoogleFonts)
│   └── widgets/              # MiniPlayer, SongArtwork, SpotifyGraphEqualizer, Lyrics, SineToast, QR
├── packages/just_audio/      # Vendored just_audio with AIDL-safe EQ, BassBoost, Virtualizer & 512 KiB chunking
├── site/                     # Brutalist hot-pink & black landing page (styles.css, app.js, WebP assets)
├── test/                     # 26 automated unit & widget regression suites
└── .github/workflows/        # Automated tag-triggered APK build & GitHub Release pipeline (release.yml)
```

</details>

---

## Building from Source

### Prerequisites
Matching `.github/workflows/release.yml`:
- **Flutter SDK** `3.47.9` (stable channel, Dart `^3.11.1`)
- **JDK 17** (Eclipse Temurin recommended)
- **Android SDK** with Platform-Tools

### Commands
```bash
# 1. Clone the repository
git clone https://github.com/taezeem14/Sine.git
cd Sine

# 2. Install packages
flutter pub get

# 3. Run static analysis
flutter analyze --no-fatal-infos lib test packages/just_audio/lib

# 4. Run the full automated test suite
flutter test

# 5. Build release APK
flutter build apk --release --no-tree-shake-icons --android-skip-build-dependency-validation
```

Output binary: `build/app/outputs/flutter-apk/app-release.apk`

<details>
<summary><b>Troubleshooting & FAQ</b></summary>

- **EQ sounds quieter on a specific phone?** Sine caps software preamp attenuation at **-1.5 dB (`0.84x`)** using true per-band peaks, but some OEM HALs apply their own internal limiter when `AudioEffect` attaches. Disable **Settings → Audio Clipping Protection** if you want unattenuated `1.0x` output.
- **Older local audio files don't show album art?** Pull down or tap **Rescan** inside **Library → Device** to clear the negative artwork cache and re-extract embedded FLAC/MP3/M4A tags and sibling `cover.jpg`/`folder.jpg` files.
- **Updating without losing playlists?** Always install the new APK directly over the existing one (or run `adb install -r Sine-v1.5.5.apk`). Alternatively, export a JSON backup first via **Settings → Backup & Restore**.
- **Want playback to stop when swiped from Recents?** Turn off **Settings → Keep Playing When Closed from Recents**.

</details>

---

## Changelog

### Latest — v1.5.5 (Build 56)
- **No Compilation Spam in Categories:** Expanded filtering to block `Top 10`, `Top 20`, `Top 50`, `Top 100`, spelled-out countdowns, `Best of`, `Greatest Hits`, playlists, 30-min mixes, and mixtapes; renamed `Global Top 50` → `Popular Hits`.
- **Live FLAC & ALAC Thumbnails:** Replaced dead Mother Earth Radio stream with global **JB Radio-2 (FLAC)**, hydrated live Radio Paradise album covers via `api.radioparadise.com/api/now_playing`, added iTunes cover fallback for Internet Archive items, and added HTTP `User-Agent` headers in `SongArtwork`.
- **Full-Volume EQ Headroom:** Measured true per-band peaks instead of summing separate bass & vocal boosts, capping attenuation at **-1.5 dB max (`0.84x`)**.
- **Cross-Device UI Consistency:** Clamped global `MediaQuery.textScaler` (`0.90–1.15`), standardized Material 3 `VisualDensity.standard`, and constrained docked `MiniPlayer` width on tablets/foldables.

<details>
<summary><b>Previous Releases (v1.5.4 – v1.3.4)</b></summary>

#### v1.5.4 (Build 55) — Background Recents Playback, Local Artwork, Lossless FLAC/ALAC & Editorial Polish
- Switched `AudioService` `stopWithTask` to `false` with smart `onTaskRemoved()` handling and a Settings toggle so active playback survives Recents swipes while paused/idle sessions close cleanly.
- Added native Android & pure-Dart embedded cover extraction (FLAC, MP3 ID3v2, M4A/ALAC, MediaStore & folder covers) unified in `SongArtwork`.
- Introduced Lossless FLAC & ALAC streaming (Internet Archive catalog, FLAC radio, OpenSubsonic/Navidrome `format=raw`, direct stream URLs) with honest live codec readouts.
- Removed decorative fake codec badges, neon session banners, and AI-buzzword copy while preserving Pure Black `#000000`, accent themes, lyrics, and DSP controls.

#### v1.5.3 (Build 54) — Touch Isolation, Nested Scroll Hardening & Safe Lifecycles
- Migrated `SpotifyGraphEqualizer` to GestureArena-aware `GestureDetector`, locked sliders to `SliderInteraction.slideThumb`, unified `PlaylistDetailSheet` inside a single `CustomScrollView` + `SliverReorderableList`, added `TextControllerBuilder` safe dialog disposal, and fixed scanner/app-lock/landscape overflows.

#### v1.5.2 (Build 53) — Playlist vs. Infinite Mix Separation, Top-Layer Toasts & Real Trending English
- Separated finite YouTube playlists (`PL...`, `OLAK5uy_...`) from endless `RD*` Mixes, lifted notifications above open sheets via root-Overlay `SineToast`, and curated Home strictly to verified trending English tracks.

#### v1.5.1 (Build 52) — VISIONOS Audio Engine, 512 KiB Anti-Throttle Chunking & Restored Typography
- Adopted concurrent `VISIONOS 0.1` / `1.04` InnerTube extraction with `ANDROID_KIDS` fallback, wrapped Media3 in `GoogleVideoChunkedDataSource` (512 KiB Range chunks), and restored `v1.4.10` `GoogleFonts` (`Sora`, `PlusJakartaSans`, `SpaceGrotesk`).

#### v1.5.0 (Build 51) — Zero-Clip Slowed/Pitch DSP & Mix Differentiation
- Added TLS prewarming, `PreSonicHeadroomAudioProcessor` (`-3.1 dB`) before Media3 `SonicAudioProcessor`, explicit `INFINITE MIX` vs `PLAYLIST` badges, BS-RoFormer Gradio 6 SSE fixes, and offline parametric DSP isolation fallback.

#### v1.4.10 (Build 50) — Android 13–16 EQ & Scoped Storage Fixes
- Guarded `AudioEffect` AIDL binder calls with automatic `TYPE_RENDERER` DSP fallback recovery, non-blocking DSP sync, `POST_NOTIFICATIONS` onboarding, SD-card MediaStore handling, and Android 15/16 edge-to-edge system bars.

#### v1.4.9 (Build 49) — Task-Removal Lifecycle & EQ Route Persistence
- Fixed empty-band latching in vendored `just_audio`, added `AudioDeviceCallback` EQ re-arming across Bluetooth/wired/speaker switches, and flushed EQ persistence immediately on slider release.

#### v1.4.8 (Build 48) — Hearth Bass & Crystal Vocal Clarity Engine
- Wired native Android `BassBoost` (< 110 Hz) and `Virtualizer` DSP stages in `AudioPlayer.java`, removed mid-bass vocal mud, added Vocal Clarity & Presence controls, and added 4 one-tap mastering profiles.

#### v1.4.7 – v1.4.5 — Classic MiniPlayer, Native SAF & Infinite Pagination
- Restored the classic `v1.4.3` rotating `VinylDisc` Mini Player with 120 FPS swipe gestures, added native Android SAF JSON export/import (including NewPipe exports), implemented InnerTube `continuationToken` infinite pagination, and introduced native `MediaStore` scanning.

#### v1.4.3 – v1.3.4 — Foundations & Core Milestones
- Perceptual 36-bucket circular hue artwork palette (`CoverColorService`), continuous `FluidMeshGradientBackground`, universal 23-setting JSON backup/restore, shareable Lyric Story Cards (1–4 lines to `Pictures/Sine/`), Car Mode, Shake-to-Skip & Flip-to-Pause, Audile track detection, downloaded Videos sub-tab, and MIUI-compatible 4x2 Home Screen widget.

</details>

---

## Privacy & FOSS Guarantee

- **Zero Telemetry** — No Google Analytics, Firebase, Crashlytics, or ad SDKs compiled into the APK.
- **Zero Logins** — No Google/Spotify OAuth tokens, cookies, or account walls.
- **Local-First Storage** — Preferences, playlists, history, and EQ curves stay on your device via `shared_preferences` and local JSON files; downloads publish to `Music/Sine-Music` via Android Scoped Storage `MediaStore`. OpenSubsonic server passwords are never included in exported JSON backups.
- **Open License** — Released under the **GNU General Public License v3.0 ([GPL-3.0](LICENSE))**.

---

## Contributing & Support

Contributions, bug reports, and feature ideas are welcome on [GitHub Issues](https://github.com/taezeem14/Sine/issues) and Pull Requests:
1. Fork the repository and create a branch from `main`.
2. Make focused changes and verify `flutter analyze --no-fatal-infos lib test packages/just_audio/lib` and `flutter test` pass.
3. Open a PR summarizing what changed and how it was tested.

> [!NOTE]
> Sine is built and maintained independently by **Muhammad Taezeem Tariq** ([@taezeem14](https://github.com/taezeem14)). If it saves you a monthly subscription, you can optionally tip via UPI:
>
> **UPI ID:** `7006616470@fam` · **Beneficiary:** *Muhammad Taezeem Tariq* *(GPay, PhonePe, Paytm, BHIM, FamPay)*

---

## Open Source Credits & Attribution (GPL-3.0)

Sine is built on and inspired by the global Free and Open Source Software ecosystem:

| Project | Authors | License | Role |
| :--- | :--- | :--- | :--- |
| **[Audile](https://github.com/AudileTeam/Audile)** | [AudileTeam](https://github.com/AudileTeam) | GPL-3.0 | Foreground playback lifecycle, media notifications, and acoustic track recognition |
| **[zemer-cipher](https://github.com/ZemerTeam/zemer-cipher)** | [ZemerTeam](https://github.com/ZemerTeam) | GPL-3.0 | YouTube signature cipher solver and resilient stream de-obfuscation |
| **[BetterLyrics](https://github.com/boidushya/better-lyrics)** | [boidushya](https://github.com/boidushya) | GPL-3.0 | Synchronized karaoke LRC lyrics rendering and millisecond timing |
| **[Metrolist](https://github.com/MetrolistGroup/Metrolist)** | [MetrolistGroup](https://github.com/MetrolistGroup) | GPL-3.0 | InnerTube `VISIONOS` negotiation, 512 KiB chunking, queue & caching patterns |

### Additional Upstream Acknowledgments
- **[Team NewPipe / NewPipeExtractor](https://github.com/TeamNewPipe/NewPipeExtractor)** *(GPL-3.0)* — Privacy-first extraction, Mix sliding-window continuation, and `visitorData` handling.
- **[InnerTune](https://github.com/z-huang/InnerTune)** & **[OuterTune](https://github.com/OuterTune/OuterTune)** *(GPL-3.0)* — InnerTube client negotiation and playback hardening.
- **[Harmony-Music](https://github.com/anandnet/Harmony-Music)** & **[SimpMusic](https://github.com/maxrave-dev/SimpMusic)** *(GPL-3.0)* — Flutter audio architecture and lyrics ecosystem references.
- **[YouTube.js](https://github.com/LuanRT/YouTube.js)** & **[pear-desktop](https://github.com/pear-devs/pear-desktop)** *(MIT)* — InnerTube client context references.
- **[YoutubeExplode](https://github.com/Hexer10/YoutubeExplode)** *(LGPL-3.0)* — Dart YouTube metadata and fallback stream extraction.
- **[just_audio](https://github.com/ryanheise/just_audio) & [audio_service](https://github.com/ryanheise/audio_service)** — Background audio playback foundation for Flutter.
- **[LRCLIB](https://lrclib.net/)** · **[SponsorBlock](https://sponsor.ajay.app/)** · **[Internet Archive](https://archive.org/)** · **[Radio Paradise](https://radioparadise.com/)** · **[OpenSubsonic](https://opensubsonic.netlify.app/)** — Open lyrics, sponsor-skip, and public lossless streaming ecosystems.

---

<div align="center">

Licensed under **[GNU GPL-3.0](LICENSE)** · Crafted by **[Muhammad Taezeem Tariq](https://taezeem.is-a.dev/)**

</div>
