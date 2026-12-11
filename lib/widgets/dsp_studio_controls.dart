import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/player_provider.dart';
import '../theme/ember_theme.dart';

class _MasteringProfileSpec {
  final String id;
  final String label;
  final String tag;
  final IconData icon;
  final double targetBass;
  final double targetVocal;
  final double targetSpatial;

  const _MasteringProfileSpec({
    required this.id,
    required this.label,
    required this.tag,
    required this.icon,
    required this.targetBass,
    required this.targetVocal,
    required this.targetSpatial,
  });
}

/// Curated 1-tap studio mastering profiles balancing sub-bass punch and vocal clarity.
class MasteringProfileChipBar extends StatelessWidget {
  final VoidCallback? onProfileApplied;

  const MasteringProfileChipBar({
    super.key,
    this.onProfileApplied,
  });

  static const List<_MasteringProfileSpec> profiles = [
    _MasteringProfileSpec(
      id: 'hearth_vocals',
      label: 'Hearth + Vocals',
      tag: 'Balanced Punch',
      icon: Icons.graphic_eq_rounded,
      targetBass: 0.55,
      targetVocal: 0.65,
      targetSpatial: 0.20,
    ),
    _MasteringProfileSpec(
      id: 'deep_hearth',
      label: 'Deep Hearth',
      tag: 'Sub Slam',
      icon: Icons.speaker_rounded,
      targetBass: 0.80,
      targetVocal: 0.35,
      targetSpatial: 0.15,
    ),
    _MasteringProfileSpec(
      id: 'crystal_vocals',
      label: 'Crystal Vocals',
      tag: 'Forward Voice',
      icon: Icons.mic_rounded,
      targetBass: 0.20,
      targetVocal: 0.85,
      targetSpatial: 0.25,
    ),
    _MasteringProfileSpec(
      id: 'wide_hifi',
      label: '3D Studio Air',
      tag: 'Wide Stage',
      icon: Icons.surround_sound_rounded,
      targetBass: 0.35,
      targetVocal: 0.50,
      targetSpatial: 0.70,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final eqEnabled = context.select<PlayerProvider, bool>((p) => p.eqEnabled);
    final bass = context.select<PlayerProvider, double>((p) => p.bassBoost);
    final vocal = context.select<PlayerProvider, double>((p) => p.vocalBoost);
    final spatial = context.select<PlayerProvider, double>((p) => p.spatializerLevel);
    final player = context.read<PlayerProvider>();
    final accent = Theme.of(context).colorScheme.primary;
    final onAccent = EmberColors.onAccent(accent);
    final isOled = EmberTheme.isOled(context);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: profiles.map((p) {
          final bool isSelected = eqEnabled &&
              (bass - p.targetBass).abs() < 0.03 &&
              (vocal - p.targetVocal).abs() < 0.03 &&
              (spatial - p.targetSpatial).abs() < 0.03;

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                onProfileApplied?.call();
                player.applyMasteringProfile(p.id);
              },
              borderRadius: BorderRadius.circular(14),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected ? accent : EmberColors.elevatedSurface(isOled),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isSelected ? accent : EmberColors.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      p.icon,
                      size: 15,
                      color: isSelected ? onAccent : accent,
                    ),
                    const SizedBox(width: 7),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          p.label,
                          style: TextStyle(
                            color: isSelected ? onAccent : EmberColors.textPrimary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          p.tag,
                          style: TextStyle(
                            color: isSelected
                                ? onAccent.withValues(alpha: 0.85)
                                : EmberColors.textMuted,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Reusable acoustic slider row for Hearth Bass, Vocal Clarity, Exciter, and 3D Stage.
class DspEffectSliderRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;

  const DspEffectSliderRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.value,
    required this.onChanged,
    this.onChangeEnd,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final clamped = value.clamp(0.0, 1.0);
    final pct = (clamped * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: clamped > 0.01 ? 0.18 : 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                icon,
                size: 14,
                color: clamped > 0.01 ? accent : EmberColors.textSecondary,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: EmberColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: EmberColors.textMuted,
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: clamped > 0.01
                    ? accent.withValues(alpha: 0.14)
                    : EmberColors.surfaceContainerLow.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$pct%',
                style: TextStyle(
                  color: clamped > 0.01 ? accent : EmberColors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3.5,
            activeTrackColor: accent,
            thumbColor: EmberColors.textPrimary,
            overlayColor: accent.withValues(alpha: 0.16),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
            inactiveTrackColor: EmberColors.outlineVariant.withValues(alpha: 0.45),
          ),
          child: Slider(
            value: clamped,
            min: 0.0,
            max: 1.0,
            allowedInteraction: SliderInteraction.slideThumb,
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
        ),
      ],
    );
  }
}

/// Coalesces high-frequency slider drag updates (~45ms) before calling DSP channels.
class DspDragThrottler {
  final Map<String, DateTime> _lastSent = <String, DateTime>{};
  final int minIntervalMs;

  DspDragThrottler({this.minIntervalMs = 45});

  void send(String key, double value, void Function(double) apply) {
    final now = DateTime.now();
    final last = _lastSent[key];
    if (last == null || now.difference(last).inMilliseconds >= minIntervalMs) {
      _lastSent[key] = now;
      apply(value);
    }
  }
}
