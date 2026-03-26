import 'package:flutter/material.dart';

class AppThemeData {
  final bool isDark;
  const AppThemeData(this.isDark);

  // ── Brand / Industrial palette ─────────────────────────────────────────────
  static const primary      = Color(0xFF0057FF);   // electric cobalt blue
  static const primaryLight = Color(0xFF4D8AFF);
  static const primaryGlow  = Color(0x330057FF);
  static const accent       = Color(0xFFFF6B00);   // deep factory orange
  static const accentLight  = Color(0xFFFF9033);
  static const accentGlow   = Color(0x33FF6B00);
  static const success      = Color(0xFF00A550);   // industrial green
  static const successGlow  = Color(0x2200A550);
  static const error        = Color(0xFFD90000);   // danger red
  static const errorGlow    = Color(0x33D90000);
  static const info         = Color(0xFF0057FF);
  static const warning      = Color(0xFFFFB800);
  static const gold         = Color(0xFFFFB800);

  // ── LIGHT (default) ────────────────────────────────────────────────────────
  // Industrial: warm off-white panels, steel-gray structure, bold ink text
  static const _lBg          = Color(0xFFE8EBF0);  // cool factory-floor gray
  static const _lSurface     = Color(0xFFFFFFFF);  // clean white panels
  static const _lCard        = Color(0xFFF4F5F8);  // subtle card bg
  static const _lCardAlt     = Color(0xFFEBEDF2);
  static const _lBorder      = Color(0xFFD0D4DE);  // visible border
  static const _lBorderStrong= Color(0xFF8A929E);
  static const _lTextPrimary = Color(0xFF080C18);  // near-black — max contrast
  static const _lTextSec     = Color(0xFF3A4155);
  static const _lTextMuted   = Color(0xFF737D94);
  static const _lTableHeader = Color(0xFFDDE0E8);

  // ── DARK ──────────────────────────────────────────────────────────────────
  static const _dBg          = Color(0xFF0B0D12);
  static const _dSurface     = Color(0xFF131620);
  static const _dCard        = Color(0xFF1A1D2A);
  static const _dCardAlt     = Color(0xFF22263A);
  static const _dBorder      = Color(0xFF2A2E40);
  static const _dBorderStrong= Color(0xFF484E68);
  static const _dTextPrimary = Color(0xFFF0F2FF);
  static const _dTextSec     = Color(0xFF8A92B8);
  static const _dTextMuted   = Color(0xFF444A66);
  static const _dTableHeader = Color(0xFF131620);

  // ── Accessors ──────────────────────────────────────────────────────────────
  Color get bg           => isDark ? _dBg          : _lBg;
  Color get surface      => isDark ? _dSurface     : _lSurface;
  Color get card         => isDark ? _dCard        : _lCard;
  Color get cardAlt      => isDark ? _dCardAlt     : _lCardAlt;
  Color get border       => isDark ? _dBorder      : _lBorder;
  Color get borderStrong => isDark ? _dBorderStrong: _lBorderStrong;
  Color get textPrimary  => isDark ? _dTextPrimary : _lTextPrimary;
  Color get textSecondary=> isDark ? _dTextSec     : _lTextSec;
  Color get textMuted    => isDark ? _dTextMuted   : _lTextMuted;
  Color get tableHeader  => isDark ? _dTableHeader : _lTableHeader;

  // ── Semantic HMI colours (same in light and dark — they are signal colours)
  static const hmiGreen  = Color(0xFF00A550);
  static const hmiOrange = Color(0xFFFF8C00);
  static const hmiRed    = Color(0xFFD90000);
  static const hmiBlue   = Color(0xFF0057FF);
  static const hmiGold   = Color(0xFFFFB800);
}

class AppTheme extends InheritedWidget {
  final AppThemeData data;
  const AppTheme({super.key, required this.data, required super.child});

  static AppThemeData of(BuildContext context) {
    final result = context.dependOnInheritedWidgetOfExactType<AppTheme>();
    assert(result != null, 'No AppTheme found in context');
    return result!.data;
  }

  @override
  bool updateShouldNotify(AppTheme old) => data.isDark != old.data.isDark;
}