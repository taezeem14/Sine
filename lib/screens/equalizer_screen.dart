import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../theme/ember_theme.dart';
import '../providers/player_provider.dart';
import '../widgets/dsp_studio_controls.dart';
import '../widgets/spotify_graph_equalizer.dart';
import 'sound_shaping_sheet.dart';

/// Standalone Spotify 2026-grade Equalizer screen matching the Spotify layout
/// with electric blue Sine theme, interactive 6-band graph EQ, smooth Bezier curves,
/// full preset list with checkmarks, and integrated Hearth Bass Boost & Stem controls.
class EqualizerScreen extends StatefulWidget {
  const EqualizerScreen({super.key});

  static void open(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const EqualizerScreen()),
    );
  }

  @override
  State<EqualizerScreen> createState() => _EqualizerScreenState();
}

class _EqualizerScreenState extends State<EqualizerScreen> {
  bool _showAdvancedShaping = false;
  bool _isDraggingGraph = false;
  double? _draggingBass;
  double? _draggingVocal;
  double? _draggingExciter;
  double? _draggingSpatial;
  final DspDragThrottler _dspThrottler = DspDragThrottler();

  void _clearLocalDrags() {
    if (_draggingBass != null ||
        _draggingVocal != null ||
        _draggingExciter != null ||
        _draggingSpatial != null) {
      setState(() {
        _draggingBass = null;
        _draggingVocal = null;
        _draggingExciter = null;
        _draggingSpatial = null;
      });
    }
  }

  void _showDspCreditsDialog(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final isOled = EmberTheme.isOled(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: EmberColors.dialogSurface(isOled),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: EmberColors.outlineVariant),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent.withValues(alpha: 0.15),
              ),
              child: FaIcon(FontAwesomeIcons.sliders, color: accent, size: 16),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Sine Hardware Equalizer',
                style: TextStyle(color: EmberColors.textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: const SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Sine features an interactive 6-band graphic equalizer with touch-draggable Bezier spline interpolation and hardware DSP acceleration:\n\n'
                  '• 6 Precise Bands: 60 Hz, 150 Hz, 400 Hz, 1 kHz, 2.4 kHz, and 15 kHz.\n'
                  '• Floating dB Tooltips: Real-time visual feedback while dragging frequency knobs.\n'
                  '• Double-Tap Reset: Tap any band twice to instantly zero it out.\n'
                  '• 25 Studio Presets: Categorized into Bass & Beats, Vocal & Clarity, and Acoustic & Mood.\n'
                  '• Zero Audio Artifacts: Pure hardware AudioTrack filtering directly in the Android audio pipeline.',
                  style: TextStyle(color: EmberColors.textSecondary, fontSize: 12, height: 1.5),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Close', style: TextStyle(color: accent, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();
    final eqEnabled = context.select<PlayerProvider, bool>((p) => p.eqEnabled);
    final bassBoost = context.select<PlayerProvider, double>((p) => p.bassBoost);
    final vocalBoost = context.select<PlayerProvider, double>((p) => p.vocalBoost);
    final bassExciter =
        context.select<PlayerProvider, double>((p) => p.bassExciterLevel);
    final spatializer =
        context.select<PlayerProvider, double>((p) => p.spatializerLevel);
    final isolationMode = context.select<PlayerProvider, IsolationMode>((p) => p.isolationMode);
    final isLoadingStem = context.select<PlayerProvider, bool>((p) => p.isLoadingStem);
    final activeBass = (_draggingBass ?? bassBoost).clamp(0.0, 1.0);
    final activeVocal = (_draggingVocal ?? vocalBoost).clamp(0.0, 1.0);
    final activeExciter = (_draggingExciter ?? bassExciter).clamp(0.0, 1.0);
    final activeSpatial = (_draggingSpatial ?? spatializer).clamp(0.0, 1.0);
    final accent = Theme.of(context).colorScheme.primary;
    final isOled = EmberTheme.isOled(context);
    final bgColor = isOled ? EmberColors.pitchBlack : EmberColors.obsidianBase;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const FaIcon(FontAwesomeIcons.chevronLeft, color: EmberColors.textPrimary, size: 18),
          onPressed: () => Navigator.of(context).pop(),
          tooltip: 'Back',
        ),
        title: const Text(
          'Equalizer',
          style: TextStyle(
            color: EmberColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline_rounded, color: EmberColors.textSecondary, size: 20),
            tooltip: 'Open-Source DSP Attribution',
            onPressed: () => _showDspCreditsDialog(context),
          ),
          Transform.scale(
            scale: 0.85,
            child: Switch(
              value: eqEnabled,
              activeThumbColor: EmberColors.onAccent(accent),
              activeTrackColor: accent,
              inactiveThumbColor: EmberColors.textSecondary,
              inactiveTrackColor: EmberColors.elevatedSurface(isOled),
              onChanged: (val) {
                HapticFeedback.selectionClick();
                player.setEqualizerEnabled(val);
              },
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          physics: _isDraggingGraph ? const NeverScrollableScrollPhysics() : const BouncingScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),

              // Status indicator if EQ is disabled
              if (!eqEnabled)
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: EmberColors.cardSurface(isOled),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: EmberColors.outlineVariant.withValues(alpha: 0.5)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline_rounded, color: EmberColors.textSecondary, size: 16),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Equalizer is currently off. Toggle top switch or select a preset to activate.',
                          style: TextStyle(color: EmberColors.textSecondary, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),

              // Interactive 6-Band Graph Equalizer + Live Composite DSP Curve
              SpotifyGraphEqualizer(
                liveBassBoost: activeBass,
                liveVocalBoost: activeVocal,
                liveBassExciter: activeExciter,
                liveSpatializer: activeSpatial,
                onDragStateChanged: (dragging) {
                  if (_isDraggingGraph != dragging) {
                    setState(() => _isDraggingGraph = dragging);
                  }
                },
                belowGraphChild: _buildBassAndVocalsStudioCard(
                  player: player,
                  isOled: isOled,
                  accent: accent,
                  activeBass: activeBass,
                  activeVocal: activeVocal,
                ),
              ),

              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Divider(color: EmberColors.outlineVariant.withValues(alpha: 0.4), height: 1),
              ),
              const SizedBox(height: 14),

              // Quick Access Sound Shaping Accordion (Exciter, 3D Stage & Stem Isolation)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Material(
                  color: EmberColors.cardSurface(isOled),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: EmberColors.outlineVariant.withValues(alpha: 0.45)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      initiallyExpanded: _showAdvancedShaping,
                      onExpansionChanged: (exp) => setState(() => _showAdvancedShaping = exp),
                      tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      leading: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: FaIcon(FontAwesomeIcons.sliders, size: 13, color: accent),
                      ),
                      title: const Text(
                        '3D Stage, Exciter & AI Stems',
                        style: TextStyle(
                          color: EmberColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        'Exciter: ${(activeExciter * 100).round()}% • 3D: ${(activeSpatial * 100).round()}% • Mode: ${isolationMode == IsolationMode.vocalsOnly ? "Acapella" : (isolationMode == IsolationMode.instrumentsOnly ? "Karaoke" : "Full Track")}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: EmberColors.textMuted,
                          fontSize: 11.5,
                        ),
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Divider(color: EmberColors.outlineVariant.withValues(alpha: 0.35)),
                              const SizedBox(height: 8),

                              DspEffectSliderRow(
                                title: 'Harmonic Bass Exciter',
                                subtitle: '80-220 Hz upper-bass warmth & sub harmonics',
                                icon: Icons.bolt_rounded,
                                value: activeExciter,
                                onChanged: (val) {
                                  setState(() => _draggingExciter = val);
                                  _dspThrottler.send(
                                      'exciter', val, player.setBassExciterLevel);
                                },
                                onChangeEnd: (val) {
                                  setState(() => _draggingExciter = null);
                                  player.setBassExciterLevel(val);
                                },
                              ),
                              DspEffectSliderRow(
                                title: '3D Soundstage',
                                subtitle: 'Hardware Virtualizer + stereo air projection',
                                icon: Icons.surround_sound_rounded,
                                value: activeSpatial,
                                onChanged: (val) {
                                  setState(() => _draggingSpatial = val);
                                  _dspThrottler.send(
                                      'spatial', val, player.setSpatializerLevel);
                                },
                                onChangeEnd: (val) {
                                  setState(() => _draggingSpatial = null);
                                  player.setSpatializerLevel(val);
                                },
                              ),

                              const SizedBox(height: 6),
                              // Stem Isolation quick toggles
                              const Text(
                                'AI STEM ISOLATION',
                                style: TextStyle(
                                  color: EmberColors.textMuted,
                                  fontSize: 11,
                                  letterSpacing: 1.0,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: _StemQuickCard(
                                      title: 'Vocals',
                                      subtitle: 'Acapella',
                                      icon: Icons.mic_rounded,
                                      isActive: isolationMode == IsolationMode.vocalsOnly,
                                      isLoading: isLoadingStem && isolationMode == IsolationMode.vocalsOnly,
                                      onTap: () => player.toggleIsolationMode(IsolationMode.vocalsOnly),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _StemQuickCard(
                                      title: 'Karaoke',
                                      subtitle: 'Instrumental',
                                      icon: Icons.music_note_rounded,
                                      isActive: isolationMode == IsolationMode.instrumentsOnly,
                                      isLoading: isLoadingStem && isolationMode == IsolationMode.instrumentsOnly,
                                      onTap: () => player.toggleIsolationMode(IsolationMode.instrumentsOnly),
                                    ),
                                  ),
                                ],
                              ),
                              if (isolationMode != IsolationMode.none) ...[
                                const SizedBox(height: 8),
                                Center(
                                  child: TextButton.icon(
                                    icon: Icon(Icons.restore_rounded, size: 14, color: accent),
                                    label: Text(
                                      'Revert to Original Audio',
                                      style: TextStyle(color: accent, fontSize: 12, fontWeight: FontWeight.w600),
                                    ),
                                    onPressed: () => player.revertToOriginalTrack(),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 4),
                              Center(
                                child: TextButton(
                                  onPressed: () {
                                    SoundShapingSheet.show(context);
                                  },
                                  child: const Text(
                                    'Open Full Sound Shaping Studio →',
                                    style: TextStyle(color: EmberColors.textMuted, fontSize: 11.5),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBassAndVocalsStudioCard({
    required PlayerProvider player,
    required bool isOled,
    required Color accent,
    required double activeBass,
    required double activeVocal,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      child: Material(
        color: EmberColors.cardSurface(isOled),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: EmberColors.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.tune_rounded, size: 14, color: accent),
                  const SizedBox(width: 7),
                  const Expanded(
                    child: Text(
                      'BASS & VOCALS STUDIO',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: EmberColors.textSecondary,
                        fontSize: 11,
                        letterSpacing: 1.0,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              MasteringProfileChipBar(onProfileApplied: _clearLocalDrags),
              const SizedBox(height: 10),
              DspEffectSliderRow(
                title: 'Hearth Bass Boost',
                subtitle: 'Hardware sub-bass < 110 Hz + clean low punch',
                icon: Icons.speaker_rounded,
                value: activeBass,
                onChanged: (val) {
                  setState(() => _draggingBass = val);
                  _dspThrottler.send('bass', val, player.setBassBoost);
                },
                onChangeEnd: (val) {
                  setState(() => _draggingBass = null);
                  player.setBassBoost(val, flush: true);
                },
              ),
              DspEffectSliderRow(
                title: 'Vocal Clarity & Presence',
                subtitle: '290 Hz anti-mud carve + 2.8 kHz presence & air',
                icon: Icons.mic_rounded,
                value: activeVocal,
                onChanged: (val) {
                  setState(() => _draggingVocal = val);
                  _dspThrottler.send('vocal', val, player.setVocalBoost);
                },
                onChangeEnd: (val) {
                  setState(() => _draggingVocal = null);
                  player.setVocalBoost(val, flush: true);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StemQuickCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isActive;
  final bool isLoading;
  final VoidCallback onTap;

  const _StemQuickCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isActive,
    required this.isLoading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final isOled = EmberTheme.isOled(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isActive
              ? accent.withValues(alpha: 0.15)
              : EmberColors.elevatedSurface(isOled),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isActive
                ? accent.withValues(alpha: 0.5)
                : EmberColors.outlineVariant.withValues(alpha: 0.5),
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            if (isLoading)
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: accent),
              )
            else
              Icon(
                icon,
                size: 16,
                color: isActive ? accent : EmberColors.textSecondary,
              ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: isActive ? EmberColors.textPrimary : EmberColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: isActive ? accent : EmberColors.textMuted,
                      fontSize: 10,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
