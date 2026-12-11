import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import '../providers/player_provider.dart';
import '../theme/ember_theme.dart';
import '../widgets/dsp_studio_controls.dart';
import '../widgets/spotify_graph_equalizer.dart';

class SoundShapingSheet extends StatefulWidget {
  const SoundShapingSheet({super.key});

  static void show(BuildContext context) {
    final isOled = EmberTheme.isOled(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: isOled ? EmberColors.pitchBlack : EmberColors.obsidianBase,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const SoundShapingSheet(),
    );
  }

  @override
  State<SoundShapingSheet> createState() => _SoundShapingSheetState();
}

class _SoundShapingSheetState extends State<SoundShapingSheet> {
  double? _draggingBassBoost;
  double? _draggingVocalBoost;
  double? _draggingBassExciter;
  double? _draggingSpatializer;
  final DspDragThrottler _dspThrottler = DspDragThrottler();
  bool _isDraggingGraph = false;

  void _clearLocalDrags() {
    if (_draggingBassBoost != null ||
        _draggingVocalBoost != null ||
        _draggingBassExciter != null ||
        _draggingSpatializer != null) {
      setState(() {
        _draggingBassBoost = null;
        _draggingVocalBoost = null;
        _draggingBassExciter = null;
        _draggingSpatializer = null;
      });
    }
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
    final stemStatusBadgeText = context.select<PlayerProvider, String?>((p) => p.stemStatusBadgeText);
    final pitchSemitones = context.select<PlayerProvider, int>((p) => p.pitchSemitones);
    final speed = context.select<PlayerProvider, double>((p) => p.speed);
    final volumeNormEnabled = context.select<PlayerProvider, bool>((p) => p.isLoudnessNormalizationEnabled);
    final activeBass = (_draggingBassBoost ?? bassBoost).clamp(0.0, 1.0);
    final activeVocal = (_draggingVocalBoost ?? vocalBoost).clamp(0.0, 1.0);
    final activeExciter = (_draggingBassExciter ?? bassExciter).clamp(0.0, 1.0);
    final activeSpatial = (_draggingSpatializer ?? spatializer).clamp(0.0, 1.0);
    final accent = Theme.of(context).colorScheme.primary;
    final isOled = EmberTheme.isOled(context);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.90,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: SingleChildScrollView(
            physics: _isDraggingGraph ? const NeverScrollableScrollPhysics() : const ClampingScrollPhysics(),
            child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: EmberColors.textMuted.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: FaIcon(FontAwesomeIcons.sliders, size: 16, color: accent),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Sound Shaping & DSP',
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                      color: EmberColors.textPrimary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                'Acoustic Limiter, Hardware EQ & Pitch',
                                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                      color: EmberColors.textMuted,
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
                  Row(
                    children: [
                      TextButton(
                        onPressed: () {
                          _clearLocalDrags();
                          player.resetEqualizer();
                          player.setPitchSemitones(0);
                        },
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Reset', style: TextStyle(color: EmberColors.textMuted, fontSize: 12)),
                      ),
                      const SizedBox(width: 8),
                      Switch(
                        value: eqEnabled,
                        activeTrackColor: accent,
                        onChanged: (val) => player.setEqualizerEnabled(val),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // AI SOTA & Studio Stem Isolation
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'AI SOTA & STUDIO STEM ISOLATION',
                      style: TextStyle(
                        color: EmberColors.textMuted,
                        fontSize: 11,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (stemStatusBadgeText != null)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: accent.withValues(alpha: 0.5), width: 1.2),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.2),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isLoadingStem) ...[
                            SizedBox(
                              width: 10,
                              height: 10,
                              child: CircularProgressIndicator(strokeWidth: 2, color: accent),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Text(
                            stemStatusBadgeText,
                            style: TextStyle(
                              color: accent,
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _IsolationCard(
                      title: 'Vocals Only',
                      subtitle: 'AI acapella & studio vocals',
                      icon: Icons.mic_rounded,
                      isActive: isolationMode == IsolationMode.vocalsOnly,
                      isLoading: isLoadingStem && isolationMode == IsolationMode.vocalsOnly,
                      onTap: () => player.toggleIsolationMode(IsolationMode.vocalsOnly),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _IsolationCard(
                      title: 'Instruments Only',
                      subtitle: 'AI karaoke & backing tracks',
                      icon: Icons.music_note_rounded,
                      isActive: isolationMode == IsolationMode.instrumentsOnly,
                      isLoading: isLoadingStem && isolationMode == IsolationMode.instrumentsOnly,
                      onTap: () => player.toggleIsolationMode(IsolationMode.instrumentsOnly),
                    ),
                  ),
                ],
              ),
              if (isolationMode != IsolationMode.none) ...[
                const SizedBox(height: 10),
                Center(
                  child: InkWell(
                    onTap: () => player.revertToOriginalTrack(),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                        color: EmberColors.elevatedSurface(isOled),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: EmberColors.outlineVariant),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.restore_rounded, size: 14, color: accent),
                          const SizedBox(width: 6),
                          const Text(
                            'Revert to Original Studio Track',
                            style: TextStyle(
                              color: EmberColors.textPrimary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),

              // Mastering Profiles + Hearth Bass, Vocal Clarity, Exciter & 3D Stage
              MasteringProfileChipBar(onProfileApplied: _clearLocalDrags),
              const SizedBox(height: 12),

              DspEffectSliderRow(
                title: 'Hearth Bass Boost',
                subtitle: 'Hardware sub-bass < 110 Hz + clean low punch',
                icon: Icons.speaker_rounded,
                value: activeBass,
                onChanged: (val) {
                  setState(() => _draggingBassBoost = val);
                  _dspThrottler.send('bass', val, player.setBassBoost);
                },
                onChangeEnd: (val) {
                  setState(() => _draggingBassBoost = null);
                  player.setBassBoost(val, flush: true);
                },
              ),
              DspEffectSliderRow(
                title: 'Vocal Clarity & Presence',
                subtitle: '290 Hz anti-mud carve + 2.8 kHz presence & air',
                icon: Icons.mic_rounded,
                value: activeVocal,
                onChanged: (val) {
                  setState(() => _draggingVocalBoost = val);
                  _dspThrottler.send('vocal', val, player.setVocalBoost);
                },
                onChangeEnd: (val) {
                  setState(() => _draggingVocalBoost = null);
                  player.setVocalBoost(val, flush: true);
                },
              ),
              DspEffectSliderRow(
                title: 'Harmonic Bass Exciter',
                subtitle: '80-220 Hz upper-bass warmth & sub harmonics',
                icon: Icons.bolt_rounded,
                value: activeExciter,
                onChanged: (val) {
                  setState(() => _draggingBassExciter = val);
                  _dspThrottler.send('exciter', val, player.setBassExciterLevel);
                },
                onChangeEnd: (val) {
                  setState(() => _draggingBassExciter = null);
                  player.setBassExciterLevel(val);
                },
              ),
              DspEffectSliderRow(
                title: '3D Soundstage',
                subtitle: 'Hardware Virtualizer + stereo air projection',
                icon: Icons.surround_sound_rounded,
                value: activeSpatial,
                onChanged: (val) {
                  setState(() => _draggingSpatializer = val);
                  _dspThrottler.send('spatial', val, player.setSpatializerLevel);
                },
                onChangeEnd: (val) {
                  setState(() => _draggingSpatializer = null);
                  player.setSpatializerLevel(val);
                },
              ),

              const SizedBox(height: 10),
              const Divider(color: EmberColors.outlineVariant, height: 1),
              const SizedBox(height: 14),

              // Spotify-Style Interactive Graph Equalizer & Presets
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
              ),

              const SizedBox(height: 16),
              const Divider(color: EmberColors.outlineVariant, height: 1),
              const SizedBox(height: 16),

              // Pitch Transpose Section (Metrolist -6 to +6 semitones)
              Builder(
                builder: (context) {
                  final accent = Theme.of(context).colorScheme.primary;
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.15),
                                shape: BoxShape.circle,
                              ),
                              child: FaIcon(FontAwesomeIcons.music, size: 13, color: accent),
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                'Pitch Transpose (${pitchSemitones > 0 ? "+$pitchSemitones" : "$pitchSemitones"} st)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                      color: EmberColors.textPrimary,
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: pitchSemitones == 0 ? null : () => player.setPitchSemitones(0),
                        child: Text(
                          'Original Key',
                          style: TextStyle(
                            color: pitchSemitones == 0 ? EmberColors.textMuted : accent,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: Theme.of(context).colorScheme.primary,
                  inactiveTrackColor: EmberColors.elevatedSurface(EmberTheme.isOled(context)),
                  thumbColor: Theme.of(context).colorScheme.primary,
                  trackHeight: 3.5,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                ),
                child: Slider(
                  value: pitchSemitones.toDouble().clamp(-6.0, 6.0),
                  min: -6.0,
                  max: 6.0,
                  divisions: 12,
                  allowedInteraction: SliderInteraction.slideThumb,
                  label: pitchSemitones == 0 ? 'Original (0 st)' : '${pitchSemitones > 0 ? "+$pitchSemitones" : "$pitchSemitones"} st',
                  onChanged: (val) {
                    player.setPitchSemitones(val.round());
                    HapticFeedback.selectionClick();
                  },
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: [-3, -2, -1, 0, 1, 2, 3].map((st) {
                    final accent = Theme.of(context).colorScheme.primary;
                    final isSelected = pitchSemitones == st;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(st == 0 ? '0 (Key)' : (st > 0 ? '+$st' : '$st')),
                        selected: isSelected,
                        selectedColor: accent.withValues(alpha: 0.25),
                        backgroundColor: EmberColors.cardSurface(EmberTheme.isOled(context)),
                        labelStyle: TextStyle(
                          color: isSelected ? accent : EmberColors.textSecondary,
                          fontSize: 11,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                        ),
                        side: BorderSide(
                          color: isSelected ? accent : EmberColors.outlineVariant.withValues(alpha: 0.5),
                        ),
                        onSelected: (_) {
                          player.setPitchSemitones(st);
                          HapticFeedback.lightImpact();
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),

              const SizedBox(height: 16),
              const Divider(color: EmberColors.outlineVariant, height: 1),
              const SizedBox(height: 16),

              // Playback Speed Section
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: FaIcon(FontAwesomeIcons.gaugeHigh, size: 14, color: accent),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            'Playback Speed (${speed.toStringAsFixed(2)}x)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  color: EmberColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: speed == 1.0 ? null : () => player.setSpeed(1.0),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      'Normal',
                      style: TextStyle(
                        color: speed == 1.0 ? EmberColors.textMuted : accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  const Text('0.25x', style: TextStyle(color: EmberColors.textMuted, fontSize: 11)),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: accent,
                        inactiveTrackColor: EmberColors.outlineVariant.withValues(alpha: 0.4),
                        thumbColor: accent,
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                      ),
                      child: Slider(
                        value: speed.clamp(0.25, 2.0),
                        min: 0.25,
                        max: 2.0,
                        divisions: 35,
                        allowedInteraction: SliderInteraction.slideThumb,
                        onChanged: (val) {
                          final rounded = (val * 100).round() / 100.0;
                          player.setSpeed(rounded);
                        },
                      ),
                    ),
                  ),
                  const Text('2.0x', style: TextStyle(color: EmberColors.textMuted, fontSize: 11)),
                ],
              ),

              const SizedBox(height: 16),
              const Divider(color: EmberColors.outlineVariant, height: 1),
              const SizedBox(height: 16),

              // ReplayGain Volume Normalization Card (Metrolist / Audile EBU R128 standard)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: EmberColors.cardSurface(isOled),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: EmberColors.outlineVariant.withValues(alpha: 0.5)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.equalizer_rounded, color: accent, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'ReplayGain Volume Leveler',
                            style: TextStyle(
                              color: EmberColors.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Target: -14 LUFS (EBU R128) • Seamless volume balance without digital distortion',
                            style: TextStyle(
                              color: EmberColors.textMuted.withValues(alpha: 0.9),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: volumeNormEnabled,
                      activeTrackColor: accent,
                      onChanged: (val) => player.setVolumeNormalizationEnabled(val),
                    ),
                  ],
                ),
              ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _IsolationCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isActive;
  final bool isLoading;
  final VoidCallback onTap;

  const _IsolationCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isActive,
    this.isLoading = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final onAccent = EmberColors.onAccent(accent);
    final isOled = EmberTheme.isOled(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            gradient: isActive
                ? LinearGradient(
                    colors: [
                      accent.withValues(alpha: 0.22),
                      accent.withValues(alpha: 0.08),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            color: isActive ? null : EmberColors.cardSurface(isOled),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isActive
                  ? accent
                  : EmberColors.outlineVariant.withValues(alpha: 0.6),
              width: isActive ? 1.6 : 1.0,
            ),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.22),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: isActive
                          ? accent.withValues(alpha: 0.25)
                          : EmberColors.elevatedSurface(isOled),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon,
                      size: 15,
                      color: isActive ? accent : EmberColors.textSecondary,
                    ),
                  ),
                  if (isLoading)
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: accent),
                    )
                  else if (isActive)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'AI ACTIVE',
                        style: TextStyle(
                          color: onAccent,
                          fontSize: 9.0,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: TextStyle(
                  color: isActive ? accent : EmberColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  color: isActive ? accent.withValues(alpha: 0.85) : EmberColors.textMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
