import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:on_audio_query/on_audio_query.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/repositories/custom_artwork_store.dart';

class ArtworkWidget extends ConsumerWidget {
  const ArtworkWidget({
    super.key,
    required this.id,
    required this.type,
    this.songId,
    this.size = 56,
    this.borderRadius,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.glow = false,
  });

  final int id;
  final ArtworkType type;
  final int? songId;
  final double size;
  final double? borderRadius;
  final BoxFit fit;
  final Widget? placeholder;
  final bool glow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final radius = borderRadius ?? AppRadius.sm;
    final accent = Theme.of(context).colorScheme.primary;
    ref.watch(customArtworkVersionProvider);

    final customPath = CustomArtworkStore.instance.getPath(
      songId: songId ?? (type == ArtworkType.AUDIO ? id : null),
    );

    final targetArtworkSize = size >= 180
        ? 800
        : size >= 80
            ? 400
            : 160;
    final quality = size >= 180 ? FilterQuality.high : FilterQuality.medium;

    Widget artwork = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: customPath != null
          ? Image.file(
              File(customPath),
              width: size,
              height: size,
              fit: fit,
              errorBuilder: (_, _, _) => _placeholder(radius, accent),
            )
          : QueryArtworkWidget(
              id: id,
              type: type,
              artworkBorder: BorderRadius.circular(radius),
              artworkWidth: size,
              artworkHeight: size,
              artworkFit: fit,
              size: targetArtworkSize,
              artworkQuality: quality,
              keepOldArtwork: true,
              nullArtworkWidget: _placeholder(radius, accent),
            ),
    );

    if (glow) {
      artwork = Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            BoxShadow(
              color: accent.withAlpha(90),
              blurRadius: 28,
              spreadRadius: 4,
            ),
          ],
        ),
        child: artwork,
      );
    }

    return artwork;
  }

  Widget _placeholder(double radius, Color accent) {
    if (placeholder != null) return placeholder!;
    final bgTop = Color.lerp(const Color(0xFF14141C), accent, 0.16)!;
    final bgBottom = Color.lerp(const Color(0xFF0D0D14), accent, 0.08)!;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bgBottom,
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [bgTop, bgBottom],
        ),
      ),
      child: Icon(
        Icons.music_note_rounded,
        size: size * 0.4,
        color: accent.withAlpha(170),
      ),
    );
  }
}
