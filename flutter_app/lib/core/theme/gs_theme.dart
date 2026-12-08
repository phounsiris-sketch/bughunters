import 'package:material_ui/material_ui.dart';

import 'app_palettes.dart';
import 'app_tokens.dart';
import 'gs_extras.dart';
import 'gs_text.dart';
import 'theme_choice.dart';
import 'type_scale.dart';

/// ThemeData built from the web tokens, so plain Material widgets already look like the web app.
/// One theme per palette (10) and per special (8): `GsTheme.build(AppPalettes.navy, dark: true)`.
class GsTheme {
  GsTheme._();

  /// The theme of a user choice (js applyPalette / applySpecial rules live in ThemeChoice).
  static ThemeData fromChoice(ThemeChoice c) => build(c.tokens, dark: c.dark);

  /// Theme of a palette or special id; null for an unknown id.
  static ThemeData? byId(String id) {
    final t = AppPalettes.byId(id) ?? AppPalettes.special(id);
    if (t == null) return null;
    return build(t, dark: !AppPalettes.lightIds.contains(id));
  }

  static TextStyle _s(TextStyle s, Color c) => s.copyWith(color: c, height: 1.219, fontFamily: Gs.fontFamily, fontFamilyFallback: Gs.fontFallback);

  static ThemeData build(AppTokens t, {required bool dark}) {
    final b = dark ? Brightness.dark : Brightness.light;
    final onAccent = const Color(0xFF0A1628);
    final scheme = ColorScheme(
      brightness: b,
      primary: t.primary,
      onPrimary: Colors.white,
      secondary: t.accent,
      onSecondary: onAccent,
      tertiary: t.blue,
      onTertiary: Colors.white,
      error: t.red,
      onError: Colors.white,
      surface: t.card,
      onSurface: t.text,
      onSurfaceVariant: t.textMuted,
      outline: t.border,
      outlineVariant: t.border,
      surfaceTint: Colors.transparent,
      surfaceContainerLowest: t.bg,
      surfaceContainerLow: t.surface,
      surfaceContainer: t.card,
      surfaceContainerHigh: t.card,
      surfaceContainerHighest: t.surface,
      shadow: Colors.black,
      scrim: Colors.black,
    );

    RoundedRectangleBorder shape(double r, {BorderSide side = BorderSide.none}) =>
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(r), side: side);
    final line = BorderSide(color: t.border, width: Gs.bw);
    OutlineInputBorder field(Color c, [double w = Gs.bw]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(Gs.rInput), borderSide: BorderSide(color: c, width: w));

    final text = TextTheme(
      displayLarge: _s(const TextStyle(fontSize: Gs.tXl, fontWeight: FontWeight.w800), t.text),
      displayMedium: _s(const TextStyle(fontSize: Gs.tXl, fontWeight: FontWeight.w800), t.text),
      displaySmall: _s(const TextStyle(fontSize: Gs.tLg, fontWeight: FontWeight.w700), t.text),
      headlineLarge: _s(const TextStyle(fontSize: Gs.tXl, fontWeight: FontWeight.w800), t.text),
      headlineMedium: _s(const TextStyle(fontSize: Gs.tLg, fontWeight: FontWeight.w700), t.text),
      headlineSmall: _s(GsText.header, t.text),
      titleLarge: _s(GsText.modalTitle, t.text),
      titleMedium: _s(GsText.emptyTitle, t.text),
      titleSmall: _s(GsText.amount, t.text),
      bodyLarge: _s(const TextStyle(fontSize: Gs.tMd), t.text),
      bodyMedium: _s(GsText.body, t.text),
      bodySmall: _s(GsText.small, t.textMuted),
      labelLarge: _s(GsText.btnSm, t.text),
      labelMedium: _s(GsText.formLabel, t.textSecondary),
      labelSmall: _s(GsText.small, t.textMuted),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: t.bg,
      canvasColor: t.bg,
      fontFamily: Gs.fontFamily,
      fontFamilyFallback: Gs.fontFallback,
      textTheme: text,
      primaryTextTheme: text,
      extensions: [t],
      dividerColor: t.border,
      splashColor: t.primary.withValues(alpha: 0.12),
      highlightColor: Colors.transparent,
      iconTheme: IconThemeData(color: t.text),
      dividerTheme: DividerThemeData(color: t.border, thickness: Gs.bw, space: Gs.bw),
      appBarTheme: AppBarTheme(
        // css .header: linear-gradient(135deg, primary, blue) + white text; the gradient is painted by GsHeader / GsAppBar
        backgroundColor: t.primary,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: _s(GsText.header, Colors.white),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      cardTheme: CardThemeData(
        color: t.card,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: Gs.s3),
        shape: shape(Gs.rLg, side: line),
        surfaceTintColor: Colors.transparent,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: t.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: t.primary.withValues(alpha: Gs.opDisabled),
          disabledForegroundColor: Colors.white.withValues(alpha: Gs.opDisabled),
          minimumSize: const Size.fromHeight(Gs.btnH),
          shape: shape(Gs.rMd),
          textStyle: _s(GsText.btn, Colors.white),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: t.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size.fromHeight(Gs.btnH),
          shape: shape(Gs.rMd),
          textStyle: _s(GsText.btn, Colors.white),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: t.surface,
          foregroundColor: t.text,
          minimumSize: const Size.fromHeight(Gs.btnH),
          side: line,
          shape: shape(Gs.rMd),
          textStyle: _s(const TextStyle(fontSize: Gs.tSm, fontWeight: FontWeight.w500), t.text),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: t.accentText(b),
          minimumSize: const Size(0, Gs.btnHSm),
          shape: shape(Gs.rMd),
          textStyle: _s(GsText.btnSm, t.accent),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: t.text, minimumSize: const Size(44, 44))),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: t.primary,
        foregroundColor: Colors.white,
        shape: shape(Gs.rLg),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: t.inputBg,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: Gs.s3, vertical: 10),
        hintStyle: _s(GsText.input, t.textMuted),
        labelStyle: _s(GsText.formLabel, t.textSecondary),
        floatingLabelStyle: _s(GsText.formLabel, t.textSecondary),
        helperStyle: _s(GsText.small, t.textMuted),
        errorStyle: _s(GsText.small, t.dangerText(b)),
        border: field(t.controlBorder),
        enabledBorder: field(t.controlBorder),
        focusedBorder: field(t.primary),
        errorBorder: field(t.red),
        focusedErrorBorder: field(t.red),
        disabledBorder: field(t.border),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: t.chipBg,
        selectedColor: t.primary,
        disabledColor: t.chipBg,
        side: line,
        shape: const StadiumBorder(),
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        labelStyle: _s(GsText.chip, WidgetStateColor.resolveWith((st) => st.contains(WidgetState.selected) ? Colors.white : t.textSecondary)),
        secondaryLabelStyle: _s(GsText.chip, Colors.white),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: t.card,
        modalBackgroundColor: t.card,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: const Color(0x80000000), // rgba(0,0,0,.5)
        showDragHandle: true,
        dragHandleColor: t.border,
        dragHandleSize: const Size(40, 4),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Gs.rSheet))),
        clipBehavior: Clip.antiAlias,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.card,
        surfaceTintColor: Colors.transparent,
        barrierColor: const Color(0x99000000), // rgba(0,0,0,.6)
        elevation: 0,
        shape: shape(Gs.rModal, side: line),
        titleTextStyle: _s(GsText.modalTitle, t.text),
        contentTextStyle: _s(GsText.body, t.textSecondary),
        insetPadding: const EdgeInsets.all(20),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: t.accent,
        contentTextStyle: _s(GsText.toast, onAccent),
        actionTextColor: onAccent,
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: shape(Gs.rMd),
      ),
      tabBarTheme: TabBarThemeData(
        // css .dash-tab: transparent, muted; active = primary fill, white text, radius 10
        labelColor: Colors.white,
        unselectedLabelColor: t.textMuted,
        labelStyle: _s(GsText.tab, Colors.white).copyWith(fontWeight: FontWeight.w600),
        unselectedLabelStyle: _s(GsText.tab, t.textMuted),
        indicator: BoxDecoration(color: t.primary, borderRadius: BorderRadius.circular(Gs.rInput)),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.primary : t.border),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.primary : Colors.transparent),
        checkColor: const WidgetStatePropertyAll(Colors.white),
        side: BorderSide(color: t.controlBorder, width: Gs.bwStrong),
        shape: shape(4),
      ),
      radioTheme: RadioThemeData(fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.primary : t.controlBorder)),
      sliderTheme: SliderThemeData(
        activeTrackColor: t.primary,
        inactiveTrackColor: t.border,
        thumbColor: t.accent,
        overlayColor: t.primary.withValues(alpha: 0.16),
        trackHeight: 4,
        thumbShape: const RoundSliderThumbShape(elevation: 0, pressedElevation: 0),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: t.accent, linearTrackColor: t.border, circularTrackColor: t.border),
      listTileTheme: ListTileThemeData(
        tileColor: Colors.transparent,
        iconColor: t.accent,
        textColor: t.text,
        titleTextStyle: _s(GsText.bodyMedium, t.text),
        subtitleTextStyle: _s(GsText.small, t.textMuted),
        contentPadding: const EdgeInsets.symmetric(horizontal: Gs.s4),
        shape: shape(Gs.rMd),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: t.card,
        surfaceTintColor: Colors.transparent,
        shape: shape(Gs.rMenu, side: line),
        textStyle: _s(GsText.bodyMedium, t.text),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: _s(GsText.input, t.text),
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(t.card),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(shape(Gs.rMenu, side: line)),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(Gs.rSm), border: Border.fromBorderSide(line)),
        textStyle: _s(GsText.small, t.text),
      ),
    );
  }
}
