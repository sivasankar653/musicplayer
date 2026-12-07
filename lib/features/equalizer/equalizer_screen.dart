import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:go_router/go_router.dart';
import '../../audio/audio_effects_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../shared/widgets/apex_switch.dart';

// Real Equalizer State connected to Android hardware DSP
final eqEnabledProvider = StateProvider<bool>((_) => false);
final eqPresetProvider = StateProvider<String>((_) => 'Normal');
final bassBoostProvider = StateProvider<double>((_) => 0.3);
final virtualizerProvider = StateProvider<double>((_) => 0.0);
final volumeBoostProvider = StateProvider<double>((_) => 0.0);
final eqBandsProvider = StateProvider<List<double>>((_) => [0.5, 0.55, 0.5, 0.5, 0.52, 0.5, 0.48]);

const _presets = ['Normal', 'Bass Boost', 'Vocal', 'Treble Boost', 'Rock', 'Pop', 'Jazz', 'Classical', 'Electronic'];
const _presetColors = [
  AppColors.textSecondaryDark,
  AppColors.brandPurple,
  AppColors.brandCyan,
  AppColors.brandPink,
  Color(0xFFEF4444),
  Color(0xFFF59E0B),
  Color(0xFF10B981),
  Color(0xFF6366F1),
  Color(0xFF22D3EE),
];

// Default band levels (0.0 to 1.0) for standard music presets
const Map<String, List<double>> _presetBandValues = {
  'Normal': [0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5],
  'Bass Boost': [0.85, 0.75, 0.6, 0.5, 0.5, 0.5, 0.5],
  'Vocal': [0.4, 0.45, 0.75, 0.8, 0.7, 0.5, 0.45],
  'Treble Boost': [0.5, 0.5, 0.5, 0.6, 0.75, 0.85, 0.9],
  'Rock': [0.75, 0.65, 0.45, 0.55, 0.7, 0.8, 0.85],
  'Pop': [0.65, 0.75, 0.8, 0.65, 0.55, 0.65, 0.7],
  'Jazz': [0.6, 0.55, 0.5, 0.65, 0.7, 0.6, 0.65],
  'Classical': [0.7, 0.65, 0.55, 0.55, 0.65, 0.7, 0.75],
  'Electronic': [0.8, 0.75, 0.5, 0.6, 0.65, 0.75, 0.8],
};

class EqualizerScreen extends ConsumerWidget {
  const EqualizerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eqEnabled = ref.watch(eqEnabledProvider);
    final selectedPreset = ref.watch(eqPresetProvider);
    final bassBoost = ref.watch(bassBoostProvider);
    final virtualizer = ref.watch(virtualizerProvider);
    final volumeBoost = ref.watch(volumeBoostProvider);
    final effects = ref.read(audioEffectsServiceProvider);

    final isLight = Theme.of(context).brightness == Brightness.light;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_rounded,
              color: isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              context.go('/home');
            }
          },
        ),
        title: const Text(
          'Equalizer',
          style: TextStyle(
            color: AppColors.textPrimaryDark,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.base),
            child: Center(
              child: ApexSwitch(
                value: eqEnabled,
                onChanged: (v) {
                  ref.read(eqEnabledProvider.notifier).state = v;
                  effects.setEnabled(v);
                  if (v) {
                    effects.setBassBoost(bassBoost);
                    effects.setVirtualizer(virtualizer);
                    final presetIdx = _presets.indexOf(selectedPreset);
                    if (presetIdx >= 0) {
                      effects.setPreset(presetIdx);
                    }
                  }
                },
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.base),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Presets / Custom header
            const Text(
              'Acoustic Presets',
              style: TextStyle(
                color: AppColors.textPrimaryDark,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // Presets grid
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                childAspectRatio: 2.2,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: _presets.length,
              itemBuilder: (context, index) {
                final preset = _presets[index];
                final isSelected = selectedPreset == preset;
                final color = _presetColors[index % _presetColors.length];

                return GestureDetector(
                  onTap: () {
                    ref.read(eqPresetProvider.notifier).state = preset;
                    if (eqEnabled) {
                      effects.setPreset(index);
                      final defaultBands = _presetBandValues[preset];
                      if (defaultBands != null) {
                        ref.read(eqBandsProvider.notifier).state = List.from(defaultBands);
                        for (int b = 0; b < defaultBands.length; b++) {
                          final millibels = ((defaultBands[b] - 0.5) * 2000).round();
                          effects.setBandLevel(b, millibels);
                        }
                      }
                    }
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    decoration: BoxDecoration(
                      color: isSelected ? color.withAlpha(40) : AppColors.darkCard,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected ? color : AppColors.darkBorder,
                        width: isSelected ? 1.5 : 0.5,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        preset,
                        style: TextStyle(
                          color: isSelected ? color : AppColors.textSecondaryDark,
                          fontSize: 12,
                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                );
              },
            ),

            const SizedBox(height: AppSpacing.xxl),

            // EQ Bands
            _EqBands(enabled: eqEnabled),

            const SizedBox(height: AppSpacing.xxl),

            // Bass Enhancement
            _SliderSection(
              label: 'Bass Enhancement',
              value: bassBoost,
              onChanged: eqEnabled
                  ? (v) {
                      ref.read(bassBoostProvider.notifier).state = v;
                      effects.setBassBoost(v);
                    }
                  : null,
            ),

            const SizedBox(height: AppSpacing.xl),

            // Virtualizer
            _SliderSection(
              label: 'Virtualizer',
              value: virtualizer,
              onChanged: eqEnabled
                  ? (v) {
                      ref.read(virtualizerProvider.notifier).state = v;
                      effects.setVirtualizer(v);
                    }
                  : null,
            ),

            const SizedBox(height: AppSpacing.xl),

            // Volume Boost (LoudnessEnhancer — independent gain stage)
            _SliderSection(
              label: 'Volume Boost (Loudness Enhancer)',
              value: volumeBoost,
              valueLabel: '+${(volumeBoost * 15.0).toStringAsFixed(1)} dB',
              onChanged: (v) {
                ref.read(volumeBoostProvider.notifier).state = v;
                effects.setVolumeBoost(v);
              },
            ),

            const SizedBox(height: AppSpacing.xxl),

            // Hardware DSP Notice
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.darkCard,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.darkBorder, width: 0.5),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.graphic_eq_rounded,
                      size: 18, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Equalizer, Bass Boost, 3D Virtualizer, and Loudness Enhancer are applied directly to Android native hardware DSP.',
                      style: TextStyle(
                        color: AppColors.textSecondaryDark,
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.xl),

            // Reset button
            TextButton.icon(
              onPressed: () {
                ref.read(eqPresetProvider.notifier).state = 'Normal';
                ref.read(bassBoostProvider.notifier).state = 0.0;
                ref.read(virtualizerProvider.notifier).state = 0.0;
                ref.read(volumeBoostProvider.notifier).state = 0.0;
                ref.read(eqBandsProvider.notifier).state = [0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5];
                effects.setVolumeBoost(0.0);
                if (eqEnabled) {
                  effects.setPreset(0);
                  effects.setBassBoost(0.0);
                  effects.setVirtualizer(0.0);
                  for (int b = 0; b < 7; b++) {
                    effects.setBandLevel(b, 0);
                  }
                }
              },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Reset to Default'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textSecondaryDark,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EqBands extends ConsumerWidget {
  const _EqBands({required this.enabled});
  final bool enabled;

  static const _frequencies = ['60Hz', '150Hz', '400Hz', '1kHz', '2.4kHz', '6kHz', '16kHz'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bands = ref.watch(eqBandsProvider);
    final effects = ref.read(audioEffectsServiceProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'EQ Bands',
          style: TextStyle(
            color: enabled ? AppColors.textPrimaryDark : AppColors.textTertiaryDark,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        SizedBox(
          height: 160,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(_frequencies.length, (i) {
              final color = AppColors.eqBandColors[i % AppColors.eqBandColors.length];
              final bandVal = i < bands.length ? bands[i] : 0.5;

              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Expanded(
                        child: RotatedBox(
                          quarterTurns: 3,
                          child: SliderTheme(
                            data: SliderThemeData(
                              activeTrackColor: enabled ? color : AppColors.darkBorder,
                              inactiveTrackColor: AppColors.darkCard,
                              thumbColor: enabled ? Colors.white : AppColors.darkBorder,
                              trackHeight: 4,
                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                              overlayShape: SliderComponentShape.noOverlay,
                            ),
                            child: Slider(
                              value: enabled ? bandVal : 0.5,
                              onChanged: enabled
                                  ? (newVal) {
                                      final updated = List<double>.from(bands);
                                      if (i < updated.length) {
                                        updated[i] = newVal;
                                        ref.read(eqBandsProvider.notifier).state = updated;
                                        final millibels = ((newVal - 0.5) * 2000).round();
                                        effects.setBandLevel(i, millibels);
                                      }
                                    }
                                  : null,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _frequencies[i],
                        style: const TextStyle(
                          color: AppColors.textTertiaryDark,
                          fontSize: 9,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}

class _SliderSection extends StatelessWidget {
  const _SliderSection({
    required this.label,
    required this.value,
    required this.onChanged,
    this.valueLabel,
  });

  final String label;
  final double value;
  final ValueChanged<double>? onChanged;
  final String? valueLabel;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                color: onChanged != null
                    ? AppColors.textPrimaryDark
                    : AppColors.textTertiaryDark,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              valueLabel ?? '${(value * 100).round()}%',
              style: TextStyle(
                color: accent,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderThemeData(
            activeTrackColor: onChanged != null
                ? accent
                : AppColors.darkBorder,
            inactiveTrackColor: AppColors.darkCard,
            thumbColor: onChanged != null ? Colors.white : AppColors.darkBorder,
            trackHeight: 4,
          ),
          child: Slider(
            value: value,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
