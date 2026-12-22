import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design tokens from the Figma design system (01 — Design System & Assets).
class AppColors {
  AppColors._();

  // Brand
  static const primary = Color(0xFF5267F0);
  static const primaryDark = Color(0xFF3F52DB); // text-brand
  static const brandSoft = Color(0xFFE4E8FD); // bg-brand-soft
  static const brandSofter = Color(0xFFF1F3FE); // status-brand-bg
  static const brandBorder = Color(0xFFCAD1FB); // border-brand-soft

  // Surfaces
  static const canvas = Color(0xFFF8F8FD);
  static const surface = Colors.white;
  static const muted = Color(0xFFEBECF3);

  // Text & icons
  static const ink = Color(0xFF171A39);
  static const textSecondary = Color(0xFF777B91);
  static const textTertiary = Color(0xFF9EA2B5);

  // Borders
  static const border = Color(0xFFDCDEE8);
  static const borderSubtle = Color(0xFFEBECF3);

  // Status (always paired with a label or icon, never color alone)
  static const success = Color(0xFF1FA971);
  static const successFg = Color(0xFF137A50);
  static const successBg = Color(0xFFE8F8F0);
  static const warning = Color(0xFFF59E0B);
  static const warningFg = Color(0xFFB45309);
  static const warningBg = Color(0xFFFFF5E5);
  static const error = Color(0xFFE5484D);
  static const errorFg = Color(0xFFC0343A);
  static const errorBg = Color(0xFFFDECEC);
  static const info = Color(0xFF2E7CF6);
  static const infoFg = Color(0xFF175CD3);
  static const infoBg = Color(0xFFEAF3FF);
  static const neutralFg = Color(0xFF5B5F78);
  static const neutralBg = Color(0xFFEFF0F5);
}

class AppRadius {
  AppRadius._();
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxxl = 28.0;
}

class AppShadows {
  AppShadows._();
  static const xs = [BoxShadow(color: Color(0x0D171A39), offset: Offset(0, 1), blurRadius: 2)];
  static const sm = [BoxShadow(color: Color(0x0A171A39), offset: Offset(0, 2), blurRadius: 8), BoxShadow(color: Color(0x05171A39), offset: Offset(0, 1), blurRadius: 2)];
  static const lg = [BoxShadow(color: Color(0x1A171A39), offset: Offset(0, 16), blurRadius: 40), BoxShadow(color: Color(0x0A171A39), offset: Offset(0, 4), blurRadius: 8)];
  static const nav = [BoxShadow(color: Color(0x0F171A39), offset: Offset(0, -6), blurRadius: 24)];
  static const primaryGlow = [BoxShadow(color: Color(0x405267F0), offset: Offset(0, 8), blurRadius: 20)];
}

/// Text styles named after the Figma text styles.
class AppText {
  AppText._();
  static TextStyle get _base => GoogleFonts.plusJakartaSans(color: AppColors.ink);

  static TextStyle get h1 => _base.copyWith(fontSize: 24, fontWeight: FontWeight.w700, height: 32 / 24, letterSpacing: -0.4);
  static TextStyle get h2 => _base.copyWith(fontSize: 20, fontWeight: FontWeight.w700, height: 28 / 20, letterSpacing: -0.2);
  static TextStyle get h3 => _base.copyWith(fontSize: 18, fontWeight: FontWeight.w600, height: 26 / 18);
  static TextStyle get h4 => _base.copyWith(fontSize: 16, fontWeight: FontWeight.w600, height: 24 / 16);
  static TextStyle get bodyLarge => _base.copyWith(fontSize: 15, fontWeight: FontWeight.w400, height: 22 / 15);
  static TextStyle get body => _base.copyWith(fontSize: 14, fontWeight: FontWeight.w400, height: 20 / 14);
  static TextStyle get bodySmall => _base.copyWith(fontSize: 12, fontWeight: FontWeight.w400, height: 18 / 12);
  static TextStyle get labelLarge => _base.copyWith(fontSize: 14, fontWeight: FontWeight.w600, height: 20 / 14);
  static TextStyle get label => _base.copyWith(fontSize: 13, fontWeight: FontWeight.w600, height: 18 / 13);
  static TextStyle get labelSmall => _base.copyWith(fontSize: 12, fontWeight: FontWeight.w600, height: 16 / 12);
  static TextStyle get caption => _base.copyWith(fontSize: 11, fontWeight: FontWeight.w500, height: 14 / 11);
  static TextStyle get overline => _base.copyWith(fontSize: 11, fontWeight: FontWeight.w700, height: 14 / 11, letterSpacing: 0.9);
  static TextStyle get numXL => _base.copyWith(fontSize: 32, fontWeight: FontWeight.w800, height: 40 / 32, letterSpacing: -0.64);
  static TextStyle get numLarge => _base.copyWith(fontSize: 24, fontWeight: FontWeight.w700, height: 32 / 24, letterSpacing: -0.24);
  static TextStyle get numSmall => _base.copyWith(fontSize: 14, fontWeight: FontWeight.w700, height: 20 / 14);
  static TextStyle get button => _base.copyWith(fontSize: 16, fontWeight: FontWeight.w600, height: 24 / 16);
}

ThemeData buildTheme() {
  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.canvas,
    colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary, primary: AppColors.primary, surface: AppColors.surface, error: AppColors.error),
    fontFamily: GoogleFonts.plusJakartaSans().fontFamily,
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(backgroundColor: AppColors.canvas, surfaceTintColor: Colors.transparent, elevation: 0, centerTitle: true, titleTextStyle: AppText.h4, foregroundColor: AppColors.ink),
    dividerTheme: const DividerThemeData(color: AppColors.borderSubtle, space: 1, thickness: 1),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: AppColors.surface, surfaceTintColor: Colors.transparent, showDragHandle: true),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.xl)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      contentTextStyle: AppText.label.copyWith(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.primary),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      side: const BorderSide(color: AppColors.border, width: 1.5),
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.primary : Colors.white),
    ),
  );
}
