import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:palette_generator/palette_generator.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/repositories/custom_artwork_store.dart';

class ArtworkPalette {
  const ArtworkPalette({
    required this.primary,
    required this.secondary,
    required this.darkTone,
    this.isDefault = false,
  });

  final Color primary;
  final Color secondary;
  final Color darkTone;
  final bool isDefault;

  static const defaultPalette = ArtworkPalette(
    primary: AppColors.brandPurple,
    secondary: Color(0xFF1A0F2E),
    darkTone: Color(0xFF09090F),
    isDefault: true,
  );

  factory ArtworkPalette.fromAccent(Color accent) {
    final hsl = HSLColor.fromColor(accent);
    final secondary = hsl
        .withLightness((hsl.lightness * 0.35).clamp(0.08, 0.28))
        .withSaturation((hsl.saturation * 0.85).clamp(0.2, 0.9))
        .toColor();
    final darkTone = hsl
        .withLightness((hsl.lightness * 0.14).clamp(0.03, 0.10))
        .withSaturation((hsl.saturation * 0.6).clamp(0.1, 0.6))
        .toColor();
    return ArtworkPalette(
      primary: accent,
      secondary: secondary,
      darkTone: darkTone,
      isDefault: true,
    );
  }
}

final _paletteCache = <int, ArtworkPalette>{};

final artworkPaletteProvider =
    FutureProvider.family<ArtworkPalette, int>((ref, songOrAlbumId) async {
  ref.watch(customArtworkVersionProvider);
  if (songOrAlbumId <= 0) return ArtworkPalette.defaultPalette;

  final customPath = CustomArtworkStore.instance.getPath(
    songId: songOrAlbumId,
    albumId: songOrAlbumId,
  );
  if (customPath != null) {
    try {
      final bytes = await File(customPath).readAsBytes();
      if (bytes.isNotEmpty) {
        final palette = await PaletteGenerator.fromImageProvider(
          MemoryImage(bytes),
          maximumColorCount: 16,
        );
        return ArtworkPalette(
          primary: palette.vibrantColor?.color ??
              palette.dominantColor?.color ??
              palette.lightVibrantColor?.color ??
              AppColors.brandPurple,
          secondary: palette.darkVibrantColor?.color ??
              palette.mutedColor?.color ??
              palette.darkMutedColor?.color ??
              const Color(0xFF1A0F2E),
          darkTone: palette.darkMutedColor?.color ?? const Color(0xFF09090F),
        );
      }
    } catch (_) {}
  }

  if (_paletteCache.containsKey(songOrAlbumId)) {
    return _paletteCache[songOrAlbumId]!;
  }

  try {
    final audioQuery = OnAudioQuery();
    // Query artwork bytes (album first, then song audio)
    Uint8List? bytes = await audioQuery.queryArtwork(
      songOrAlbumId,
      ArtworkType.ALBUM,
      size: 200,
      format: ArtworkFormat.JPEG,
    );
    bytes ??= await audioQuery.queryArtwork(
      songOrAlbumId,
      ArtworkType.AUDIO,
      size: 200,
      format: ArtworkFormat.JPEG,
    );

    if (bytes == null || bytes.isEmpty) {
      return ArtworkPalette.defaultPalette;
    }

    final palette = await PaletteGenerator.fromImageProvider(
      MemoryImage(bytes),
      maximumColorCount: 16,
    );

    final primary = palette.vibrantColor?.color ??
        palette.dominantColor?.color ??
        palette.lightVibrantColor?.color ??
        AppColors.brandPurple;

    final secondary = palette.darkVibrantColor?.color ??
        palette.mutedColor?.color ??
        palette.darkMutedColor?.color ??
        const Color(0xFF1A0F2E);

    final darkTone = palette.darkMutedColor?.color ??
        const Color(0xFF09090F);

    final result = ArtworkPalette(
      primary: primary,
      secondary: secondary,
      darkTone: darkTone,
    );
    _paletteCache[songOrAlbumId] = result;
    return result;
  } catch (e) {
    return ArtworkPalette.defaultPalette;
  }
});

