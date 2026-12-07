import 'package:flutter/material.dart';

/// APEX Design System — Color Tokens
/// Derived from reference design: deep black/graphite + purple/violet accent
class AppColors {
  AppColors._();

  // ─── Brand ───────────────────────────────────────────────────────────────
  static const Color brandPurple = Color(0xFF7B5CF0);
  static const Color brandPurpleLight = Color(0xFFA855F7);
  static const Color brandBlue = Color(0xFF3B82F6);
  static const Color brandCyan = Color(0xFF22D3EE);
  static const Color brandPink = Color(0xFFEC4899);

  // ─── Surface (Dark) ──────────────────────────────────────────────────────
  static const Color darkBg = Color(0xFF09090F);
  static const Color darkSurface = Color(0xFF0F0F1A);
  static const Color darkCard = Color(0xFF141420);
  static const Color darkElevated = Color(0xFF1A1A2E);
  static const Color darkBorder = Color(0xFF252540);

  // ─── Surface (Light) ─────────────────────────────────────────────────────
  static const Color lightBg = Color(0xFFF5F5FA);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightCard = Color(0xFFF0F0F8);
  static const Color lightElevated = Color(0xFFE8E8F5);
  static const Color lightBorder = Color(0xFFDDDDEE);

  // ─── Text ─────────────────────────────────────────────────────────────────
  static const Color textPrimaryDark = Color(0xFFF0F0FF);
  static const Color textSecondaryDark = Color(0xFF9090B0);
  static const Color textTertiaryDark = Color(0xFF505070);

  static const Color textPrimaryLight = Color(0xFF0A0A1A);
  static const Color textSecondaryLight = Color(0xFF505070);
  static const Color textTertiaryLight = Color(0xFF9090B0);

  // ─── Accent Gradient ─────────────────────────────────────────────────────
  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [brandPurple, brandPurpleLight, brandCyan],
    stops: [0.0, 0.5, 1.0],
  );

  static const LinearGradient purpleGlow = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF7B5CF0), Color(0x007B5CF0)],
  );

  static const LinearGradient darkBackground = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF0D0D20), Color(0xFF09090F)],
  );

  // ─── Semantic ─────────────────────────────────────────────────────────────
  static const Color success = Color(0xFF22C55E);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);

  // ─── Transparent overlays ─────────────────────────────────────────────────
  static const Color overlay20 = Color(0x33000000);
  static const Color overlay40 = Color(0x66000000);
  static const Color overlay60 = Color(0x99000000);
  static const Color whiteOverlay10 = Color(0x1AFFFFFF);
  static const Color whiteOverlay20 = Color(0x33FFFFFF);

  // ─── Equalizer Band Colors ────────────────────────────────────────────────
  static const List<Color> eqBandColors = [
    Color(0xFF7B5CF0),
    Color(0xFF8B6CF5),
    Color(0xFF9B7CFA),
    Color(0xFFAB8CFF),
    Color(0xFFBB9CFF),
    Color(0xFF22D3EE),
    Color(0xFF06B6D4),
    Color(0xFF0EA5E9),
    Color(0xFF3B82F6),
    Color(0xFF6366F1),
  ];
}
