import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_colors.dart';
import 'app_typography.dart';

class AppTheme {
  AppTheme._();

  static ThemeData dark({Color accent = AppColors.brandPurple}) => _buildDark(accent);
  static ThemeData light({Color accent = AppColors.brandPurple}) => _buildLight(accent);

  static ThemeData _buildDark(Color accent) {
    final tt = AppTypography.buildTextTheme(isDark: true);

    return ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      colorScheme: ColorScheme.dark(
        primary: accent,
        onPrimary: Colors.white,
        primaryContainer: const Color(0xFF1E1340),
        onPrimaryContainer: AppColors.brandPurpleLight,
        secondary: AppColors.brandCyan,
        onSecondary: Colors.black,
        secondaryContainer: const Color(0xFF0D2A33),
        onSecondaryContainer: AppColors.brandCyan,
        surface: AppColors.darkSurface,
        onSurface: AppColors.textPrimaryDark,
        surfaceContainerHighest: AppColors.darkElevated,
        outline: AppColors.darkBorder,
        error: AppColors.error,
      ),
      scaffoldBackgroundColor: AppColors.darkBg,
      textTheme: tt,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: tt.titleLarge,
        iconTheme: const IconThemeData(color: AppColors.textPrimaryDark),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: AppColors.darkSurface,
        selectedItemColor: accent,
        unselectedItemColor: AppColors.textTertiaryDark,
        type: BottomNavigationBarType.fixed,
        selectedLabelStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: AppColors.darkCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        margin: EdgeInsets.zero,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: accent,
        inactiveTrackColor: AppColors.darkBorder,
        thumbColor: Colors.white,
        overlayColor: accent.withAlpha(30),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
        trackHeight: 3,
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
      ),
      iconTheme: const IconThemeData(
        color: AppColors.textSecondaryDark,
        size: 24,
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.darkBorder,
        thickness: 0.5,
        space: 0,
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textColor: AppColors.textPrimaryDark,
        iconColor: AppColors.textSecondaryDark,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.textTertiaryDark,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? accent : AppColors.darkBorder,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.darkCard,
        selectedColor: accent.withAlpha(40),
        side: const BorderSide(color: AppColors.darkBorder),
        shape: const StadiumBorder(),
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkCard,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.darkBorder, width: 0.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
        hintStyle: const TextStyle(color: AppColors.textTertiaryDark),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      extensions: const [ApexColors.dark],
    );
  }

  static ThemeData _buildLight(Color accent) {
    final tt = AppTypography.buildTextTheme(isDark: false);

    return ThemeData(
      brightness: Brightness.light,
      useMaterial3: true,
      colorScheme: ColorScheme.light(
        primary: accent,
        onPrimary: Colors.white,
        primaryContainer: const Color(0xFFEDE8FF),
        onPrimaryContainer: const Color(0xFF3B1FA0),
        secondary: AppColors.brandCyan,
        onSecondary: Colors.white,
        secondaryContainer: const Color(0xFFCCF7FF),
        onSecondaryContainer: const Color(0xFF003344),
        surface: AppColors.lightSurface,
        onSurface: AppColors.textPrimaryLight,
        surfaceContainerHighest: AppColors.lightElevated,
        outline: AppColors.lightBorder,
        error: AppColors.error,
      ),
      scaffoldBackgroundColor: AppColors.lightBg,
      textTheme: tt,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        titleTextStyle: tt.titleLarge?.copyWith(color: AppColors.textPrimaryLight),
        iconTheme: const IconThemeData(color: AppColors.textPrimaryLight),
      ),
      cardTheme: CardThemeData(
        color: AppColors.lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.lightBorder, width: 0.5),
        ),
        margin: EdgeInsets.zero,
      ),
      extensions: const [ApexColors.light],
    );
  }
}

/// ThemeExtension for custom APEX-specific colors
@immutable
class ApexColors extends ThemeExtension<ApexColors> {
  const ApexColors({
    required this.miniPlayerBg,
    required this.bottomNavBg,
    required this.artworkGlow,
    required this.neonPurple,
    required this.neonCyan,
  });

  final Color miniPlayerBg;
  final Color bottomNavBg;
  final Color artworkGlow;
  final Color neonPurple;
  final Color neonCyan;

  static const dark = ApexColors(
    miniPlayerBg: Color(0xFF141420),
    bottomNavBg: Color(0xFF0F0F1A),
    artworkGlow: Color(0x667B5CF0),
    neonPurple: Color(0xFF7B5CF0),
    neonCyan: Color(0xFF22D3EE),
  );

  static const light = ApexColors(
    miniPlayerBg: Color(0xFFFFFFFF),
    bottomNavBg: Color(0xFFF5F5FA),
    artworkGlow: Color(0x337B5CF0),
    neonPurple: Color(0xFF7B5CF0),
    neonCyan: Color(0xFF0891B2),
  );

  @override
  ApexColors copyWith({
    Color? miniPlayerBg,
    Color? bottomNavBg,
    Color? artworkGlow,
    Color? neonPurple,
    Color? neonCyan,
  }) {
    return ApexColors(
      miniPlayerBg: miniPlayerBg ?? this.miniPlayerBg,
      bottomNavBg: bottomNavBg ?? this.bottomNavBg,
      artworkGlow: artworkGlow ?? this.artworkGlow,
      neonPurple: neonPurple ?? this.neonPurple,
      neonCyan: neonCyan ?? this.neonCyan,
    );
  }

  @override
  ApexColors lerp(ApexColors? other, double t) {
    if (other is! ApexColors) return this;
    return ApexColors(
      miniPlayerBg: Color.lerp(miniPlayerBg, other.miniPlayerBg, t)!,
      bottomNavBg: Color.lerp(bottomNavBg, other.bottomNavBg, t)!,
      artworkGlow: Color.lerp(artworkGlow, other.artworkGlow, t)!,
      neonPurple: Color.lerp(neonPurple, other.neonPurple, t)!,
      neonCyan: Color.lerp(neonCyan, other.neonCyan, t)!,
    );
  }
}
