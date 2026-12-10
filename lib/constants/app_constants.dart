class AppConstants {
  static const String appName = 'Sine';
  static const String appTagline = 'High-Fidelity YouTube Music Client';
  static const String version = '1.5.1';
  static const int buildNumber = 52;
  static const String fullVersion = '$version+$buildNumber';
  static const String releaseTag = 'v$version';
  static const String releaseName = 'v$version (Release Build)';
  static const String githubRepo = 'https://github.com/taezeem14/Sine';

  /// Open Source GPL-3.0 Attribution Registry
  static const List<Map<String, String>> openSourceAttributions = [
    {
      'name': 'Audile',
      'organization': 'AudileTeam',
      'license': 'GPL-3.0',
      'repo': 'https://github.com/AudileTeam/Audile',
      'role': 'Music player & recognition client; foreground audio playback service and media notification architecture.',
    },
    {
      'name': 'zemer-cipher',
      'organization': 'ZemerTeam',
      'license': 'GPL-3.0',
      'repo': 'https://github.com/ZemerTeam/zemer-cipher',
      'role': 'YouTube signature cipher decryption and n-parameter stream deciphering algorithms.',
    },
    {
      'name': 'BetterLyrics',
      'organization': 'better-lyrics / boidushya',
      'license': 'GPL-3.0',
      'repo': 'https://github.com/boidushya/better-lyrics',
      'role': 'Real-time synchronized karaoke lyrics parsing, word-by-word timing, and offset calibration.',
    },
    {
      'name': 'Metrolist',
      'organization': 'MetrolistGroup',
      'license': 'GPL-3.0',
      'repo': 'https://github.com/MetrolistGroup/Metrolist',
      'role': 'Material YouTube Music client architecture, SonicAudioProcessor pre-scaling reference, and 750ms low-latency buffer tuning.',
    },
    {
      'name': 'InnerTune',
      'organization': 'z-huang',
      'license': 'GPL-3.0',
      'repo': 'https://github.com/z-huang/InnerTune',
      'role': 'InnerTube ANDROID / IOS multi-client stream extraction patterns.',
    },
    {
      'name': 'OuterTune',
      'organization': 'OuterTune',
      'license': 'GPL-3.0',
      'repo': 'https://github.com/OuterTune/OuterTune',
      'role': 'Player stream fallback ordering and Android playback hardening reference.',
    },
    {
      'name': 'Harmony-Music',
      'organization': 'anandnet',
      'license': 'GPL-3.0',
      'repo': 'https://github.com/anandnet/Harmony-Music',
      'role': 'Cross-platform Flutter YouTube audio stream caching and handler architecture reference.',
    },
    {
      'name': 'SimpMusic',
      'organization': 'maxrave-dev',
      'license': 'GPL-3.0',
      'repo': 'https://github.com/maxrave-dev/SimpMusic',
      'role': 'YouTube Music metadata & lyric integration patterns.',
    },
    {
      'name': 'NewPipeExtractor',
      'organization': 'TeamNewPipe',
      'license': 'GPL-3.0',
      'repo': 'https://github.com/TeamNewPipe/NewPipeExtractor',
      'role': 'Sliding-window mix continuation, visitorData handling, and pure-stream extraction architecture.',
    },
    {
      'name': 'YouTube.js (youtubei.js)',
      'organization': 'LuanRT',
      'license': 'MIT',
      'repo': 'https://github.com/LuanRT/YouTube.js',
      'role': 'InnerTube client context profiles, visitorData headers, and player endpoint structure.',
    },
    {
      'name': 'pear-desktop',
      'organization': 'pear-devs',
      'license': 'MIT',
      'repo': 'https://github.com/pear-devs/pear-desktop',
      'role': 'YouTube Music stream client negotiation and plugin architecture reference.',
    },
  ];
}
