import 'package:flutter/material.dart';
import 'package:xterm/xterm.dart';

class AppColors {
  static const bg = Color(0xFF0F1012);
  static const surface = Color(0xFF17181B);
  static const surfaceRaised = Color(0xFF222327);
  static const border = Color(0xFF232428);
  static const textPrimary = Color(0xFFECECEE);
  static const textSecondary = Color(0xFFA9ABB2);
  static const ok = Color(0xFF3FB37F);
  static const warn = Color(0xFFE0A13A);
  static const crit = Color(0xFFE5534B);
  static const idle = Color(0xFF6E7179);
  static const series1 = Color(0xFF3987E5);
  static const series2 = Color(0xFFD95926);
}

class AppText {
  static const _inter = 'Inter';
  static const _mono = 'JetBrainsMono';

  static const pageTitle = TextStyle(
    fontFamily: _inter,
    fontSize: 28,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.6,
    color: AppColors.textPrimary,
  );
  static const barTitle = TextStyle(
    fontFamily: _inter,
    fontSize: 17,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );
  static const heading = TextStyle(
    fontFamily: _inter,
    fontSize: 20,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
    color: AppColors.textPrimary,
  );
  static const body = TextStyle(
    fontFamily: _inter,
    fontSize: 15,
    color: AppColors.textPrimary,
  );
  static const bodyMedium = TextStyle(
    fontFamily: _inter,
    fontSize: 15,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimary,
  );
  static const tab = TextStyle(
    fontFamily: _inter,
    fontSize: 14,
    fontWeight: FontWeight.w500,
  );
  static const detailKey = TextStyle(
    fontFamily: _inter,
    fontSize: 14,
    color: AppColors.textSecondary,
  );
  static const fieldLabel = TextStyle(
    fontFamily: _inter,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );
  static const caption = TextStyle(
    fontFamily: _inter,
    fontSize: 13,
    color: AppColors.textSecondary,
  );
  static const meta = TextStyle(
    fontFamily: _inter,
    fontSize: 13,
    color: AppColors.textSecondary,
  );
  static const section = TextStyle(
    fontFamily: _inter,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );
  static const small = TextStyle(
    fontFamily: _inter,
    fontSize: 12,
    color: AppColors.textSecondary,
  );
  static const navLabel = TextStyle(
    fontFamily: _inter,
    fontSize: 11,
    fontWeight: FontWeight.w500,
  );
  static const statValue = TextStyle(
    fontFamily: _inter,
    fontSize: 26,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.6,
    color: AppColors.textPrimary,
  );
  static const statUnit = TextStyle(
    fontFamily: _inter,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );
  static const netValue = TextStyle(
    fontFamily: _inter,
    fontSize: 22,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.4,
    color: AppColors.textPrimary,
  );
  static const netUnit = TextStyle(
    fontFamily: _inter,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );
  static const mono14 = TextStyle(
    fontFamily: _mono,
    fontSize: 14,
    color: AppColors.textPrimary,
  );
  static const mono13 = TextStyle(
    fontFamily: _mono,
    fontSize: 13,
    color: AppColors.textPrimary,
  );
  static const mono12 = TextStyle(
    fontFamily: _mono,
    fontSize: 12,
    color: AppColors.textSecondary,
  );
  static const mono11 = TextStyle(
    fontFamily: _mono,
    fontSize: 11,
    color: AppColors.textSecondary,
  );
}

const terminalStyle = TerminalStyle(fontFamily: 'JetBrainsMono', fontSize: 13);

const terminalTheme = TerminalTheme(
  cursor: AppColors.textPrimary,
  selection: Color(0x665C5F66),
  foreground: AppColors.textPrimary,
  background: AppColors.bg,
  black: Color(0xFF17181B),
  red: AppColors.crit,
  green: AppColors.ok,
  yellow: AppColors.warn,
  blue: Color(0xFF5B8DEF),
  magenta: Color(0xFFC678DD),
  cyan: Color(0xFF56B6C2),
  white: Color(0xFFC8C9CC),
  brightBlack: Color(0xFF80838B),
  brightRed: Color(0xFFF07067),
  brightGreen: Color(0xFF5FD39A),
  brightYellow: Color(0xFFF2BE5C),
  brightBlue: Color(0xFF7EA6F5),
  brightMagenta: Color(0xFFD99BEA),
  brightCyan: Color(0xFF7FCBD4),
  brightWhite: AppColors.textPrimary,
  searchHitBackground: AppColors.warn,
  searchHitBackgroundCurrent: AppColors.ok,
  searchHitForeground: AppColors.bg,
);

ThemeData buildAppTheme() {
  const radius10 = BorderRadius.all(Radius.circular(10));
  const scheme = ColorScheme.dark(
    primary: AppColors.textPrimary,
    onPrimary: AppColors.bg,
    secondary: AppColors.textSecondary,
    onSecondary: AppColors.bg,
    surface: AppColors.surface,
    onSurface: AppColors.textPrimary,
    onSurfaceVariant: AppColors.textSecondary,
    surfaceContainerHighest: AppColors.surfaceRaised,
    error: AppColors.crit,
    onError: AppColors.textPrimary,
    outline: AppColors.border,
    outlineVariant: AppColors.border,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    canvasColor: AppColors.bg,
    fontFamily: 'Inter',
    dividerTheme: const DividerThemeData(
      color: AppColors.border,
      thickness: 1,
      space: 1,
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: AppColors.textPrimary,
      selectionColor: Color(0x665C5F66),
      selectionHandleColor: AppColors.textPrimary,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      isDense: true,
      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      hintStyle: TextStyle(fontSize: 15, color: AppColors.textSecondary),
      border: OutlineInputBorder(
          borderRadius: radius10, borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(
          borderRadius: radius10, borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius10,
        borderSide: BorderSide(color: AppColors.border),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: radius10,
        borderSide: BorderSide(color: AppColors.crit),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: radius10,
        borderSide: BorderSide(color: AppColors.crit),
      ),
      errorStyle: TextStyle(fontSize: 11, color: AppColors.crit),
      suffixStyle: TextStyle(fontSize: 13, color: AppColors.textSecondary),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected)
              ? AppColors.bg
              : AppColors.textSecondary),
      trackColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected)
              ? AppColors.textPrimary
              : AppColors.surfaceRaised),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 3,
      tickMarkShape: SliderTickMarkShape.noTickMark,
      activeTrackColor: AppColors.textPrimary,
      inactiveTrackColor: AppColors.surfaceRaised,
      thumbColor: AppColors.textPrimary,
      overlayColor: const Color(0x22ECECEE),
      valueIndicatorColor: AppColors.surfaceRaised,
      valueIndicatorTextStyle: const TextStyle(color: AppColors.textPrimary),
    ),
    progressIndicatorTheme:
        const ProgressIndicatorThemeData(color: AppColors.textPrimary),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.textPrimary,
        disabledForegroundColor: AppColors.textSecondary,
        textStyle: AppText.tab,
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(14))),
      titleTextStyle: AppText.barTitle,
      contentTextStyle: AppText.meta,
    ),
    popupMenuTheme: const PopupMenuThemeData(
      color: AppColors.surfaceRaised,
      shape: RoundedRectangleBorder(borderRadius: radius10),
      textStyle: AppText.body,
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: AppColors.surfaceRaised,
      contentTextStyle: AppText.body,
      behavior: SnackBarBehavior.floating,
    ),
    tooltipTheme: const TooltipThemeData(
      decoration: BoxDecoration(
        color: AppColors.surfaceRaised,
        borderRadius: BorderRadius.all(Radius.circular(6)),
      ),
      textStyle: TextStyle(fontSize: 12, color: AppColors.textPrimary),
    ),
  );
}
