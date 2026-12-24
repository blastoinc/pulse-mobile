import 'dart:async';
import 'package:flutter/material.dart';
import 'server.dart';

const themePreferences = ['system', 'light', 'dark'];

String normalizeThemePreference(String? value) =>
    themePreferences.contains(value) ? value! : 'system';

ThemeMode themeModeOf(String preference) => switch (preference) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };

class PulseTokens {
  final Color canvas, sunken, surface, raised, alt, ink, muted, line, lineStrong;
  final Color accent, accentPressed, accentSoft, onAccent;
  final Color success, successBg, successText;
  final Color warning, warningBg, warningText;
  final Color danger, dangerBg, dangerText;
  final Color info, infoBg, infoText;
  final Color queued, queuedBg, queuedText;
  final Color neutral, neutralBg, neutralText;
  final List<Color> brandGradient, primaryFill;
  const PulseTokens({
    required this.canvas,
    required this.sunken,
    required this.surface,
    required this.raised,
    required this.alt,
    required this.ink,
    required this.muted,
    required this.line,
    required this.lineStrong,
    required this.accent,
    required this.accentPressed,
    required this.accentSoft,
    required this.onAccent,
    required this.success,
    required this.successBg,
    required this.successText,
    required this.warning,
    required this.warningBg,
    required this.warningText,
    required this.danger,
    required this.dangerBg,
    required this.dangerText,
    required this.info,
    required this.infoBg,
    required this.infoText,
    required this.queued,
    required this.queuedBg,
    required this.queuedText,
    required this.neutral,
    required this.neutralBg,
    required this.neutralText,
    required this.brandGradient,
    required this.primaryFill,
  });

  static const light = PulseTokens(
    canvas: Color(0xFFF8F7FC),
    sunken: Color(0xFFF0EEF9),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFFFFFFF),
    alt: Color(0xFFF6F5FC),
    ink: Color(0xFF161529),
    muted: Color(0xFF5B587A),
    line: Color(0xFFE3E0F2),
    lineStrong: Color(0xFFCDC8E8),
    accent: Color(0xFF7C3AED),
    accentPressed: Color(0xFF6C23EB),
    accentSoft: Color(0xFFF3ECFF),
    onAccent: Color(0xFFFFFFFF),
    success: Color(0xFF0D9488),
    successBg: Color(0xFFE6FAF8),
    successText: Color(0xFF0B7D72),
    warning: Color(0xFFEA580C),
    warningBg: Color(0xFFFFF1E8),
    warningText: Color(0xFFBE480A),
    danger: Color(0xFFE11D48),
    dangerBg: Color(0xFFFFEBEF),
    dangerText: Color(0xFFD11B43),
    info: Color(0xFF38BDF8),
    infoBg: Color(0xFFEBF9FF),
    infoText: Color(0xFF0676A8),
    queued: Color(0xFF8B5CF6),
    queuedBg: Color(0xFFF3EDFF),
    queuedText: Color(0xFF7A44F5),
    neutral: Color(0xFF8B88A6),
    neutralBg: Color(0xFFEBEAF2),
    neutralText: Color(0xFF5B587A),
    brandGradient: [Color(0xFFF97352), Color(0xFF8B5CF6), Color(0xFF38BDF8)],
    primaryFill: [Color(0xFFD33007), Color(0xFF7D49F5), Color(0xFF0676A8)],
  );

  static const dark = PulseTokens(
    canvas: Color(0xFF141318),
    sunken: Color(0xFF1B1A22),
    surface: Color(0xFF1E1D24),
    raised: Color(0xFF262530),
    alt: Color(0xFF262530),
    ink: Color(0xFFF6F5FA),
    muted: Color(0xFFA4A1B5),
    line: Color(0xFF2E2C3A),
    lineStrong: Color(0xFF3F3C50),
    accent: Color(0xFFFF785A),
    accentPressed: Color(0xFFFF896E),
    accentSoft: Color(0x29FF785A),
    onAccent: Color(0xFF141318),
    success: Color(0xFF34D399),
    successBg: Color(0x2634D399),
    successText: Color(0xFF34D399),
    warning: Color(0xFFFBBF24),
    warningBg: Color(0x26FBBF24),
    warningText: Color(0xFFFBBF24),
    danger: Color(0xFFFB7185),
    dangerBg: Color(0x29FB7185),
    dangerText: Color(0xFFFB7185),
    info: Color(0xFF60A5FA),
    infoBg: Color(0x2960A5FA),
    infoText: Color(0xFF60A5FA),
    queued: Color(0xFFC084FC),
    queuedBg: Color(0x29C084FC),
    queuedText: Color(0xFFC084FC),
    neutral: Color(0xFFA4A1B5),
    neutralBg: Color(0xFF33323B),
    neutralText: Color(0xFFC9C6D8),
    brandGradient: [Color(0xFFFF785A), Color(0xFFFF946E)],
    primaryFill: [Color(0xFFFF785A), Color(0xFFFF946E)],
  );

  static PulseTokens of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;

  ({Color bg, Color text, Color border}) status(String kind) => switch (kind) {
        'success' => (bg: successBg, text: successText, border: success),
        'warning' => (bg: warningBg, text: warningText, border: warning),
        'danger' => (bg: dangerBg, text: dangerText, border: danger),
        'info' => (bg: infoBg, text: infoText, border: info),
        'queued' => (bg: queuedBg, text: queuedText, border: queued),
        _ => (bg: neutralBg, text: neutralText, border: neutral),
      };
}

String statusKind(String value) => switch (value) {
      'complete' || 'active' || 'Saved' || 'saved' || 'Valid license or trial' =>
        'success',
      'offline' || 'attention' => 'warning',
      'expired' || 'unavailable' => 'danger',
      'Validating' || 'demo' || 'trial' => 'info',
      'New' => 'queued',
      _ => 'neutral',
    };

const pulseRadiusButton = 11.0;
const pulseRadiusInput = 10.0;
const pulseRadiusCard = 16.0;
const pulseRadiusSheet = 20.0;
const pulseRadiusPill = 999.0;
const pulseTouchTarget = 44.0;

ThemeData pulseTheme(bool dark) {
  final t = dark ? PulseTokens.dark : PulseTokens.light;
  final scheme = ColorScheme.fromSeed(
          seedColor: t.accent, brightness: dark ? Brightness.dark : Brightness.light)
      .copyWith(
          primary: t.accent,
          onPrimary: t.onAccent,
          primaryContainer: t.accentSoft,
          onPrimaryContainer: t.ink,
          secondary: t.accent,
          onSecondary: t.onAccent,
          surface: t.surface,
          onSurface: t.ink,
          onSurfaceVariant: t.muted,
          outline: t.lineStrong,
          outlineVariant: t.line,
          error: t.danger,
          onError: dark ? t.canvas : t.onAccent,
          surfaceTint: Colors.transparent,
          surfaceContainerHighest: t.sunken,
          surfaceContainerHigh: t.alt,
          surfaceContainer: t.surface,
          surfaceContainerLow: t.canvas);
  final radius = BorderRadius.circular(pulseRadiusButton);
  final inputRadius = BorderRadius.circular(pulseRadiusInput);
  final pill = BorderRadius.circular(pulseRadiusPill);
  ButtonStyle touch([Color? background, Color? foreground]) => ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(pulseTouchTarget, pulseTouchTarget)),
      padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 16, vertical: 10)),
      shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: radius)),
      backgroundColor: background == null
          ? null
          : WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.pressed) ? t.accentPressed : background),
      foregroundColor:
          foreground == null ? null : WidgetStatePropertyAll(foreground));
  return ThemeData(
      colorScheme: scheme,
      brightness: scheme.brightness,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      scaffoldBackgroundColor: t.canvas,
      canvasColor: t.canvas,
      cardColor: t.surface,
      dividerColor: t.line,
      hintColor: t.muted,
      disabledColor: t.muted.withValues(alpha: 0.6),
      splashColor: t.accentSoft,
      highlightColor: t.accentSoft,
      textTheme: ThemeData(brightness: scheme.brightness).textTheme.apply(
          bodyColor: t.ink, displayColor: t.ink),
      appBarTheme: AppBarThemeData(
          backgroundColor: t.canvas,
          foregroundColor: t.ink,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          centerTitle: false),
      cardTheme: CardThemeData(
          color: t.surface,
          elevation: 0,
          margin: const EdgeInsets.symmetric(vertical: 6),
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(pulseRadiusCard),
              side: BorderSide(color: t.line))),
      dialogTheme: DialogThemeData(
          backgroundColor: t.raised,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(pulseRadiusSheet))),
      bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: t.raised,
          surfaceTintColor: Colors.transparent,
          modalBackgroundColor: t.raised,
          shape: const RoundedRectangleBorder(
              borderRadius:
                  BorderRadius.vertical(top: Radius.circular(pulseRadiusSheet)))),
      inputDecorationTheme: InputDecorationThemeData(
          filled: true,
          fillColor: t.surface,
          hintStyle: TextStyle(color: t.muted),
          labelStyle: TextStyle(color: t.muted),
          border: OutlineInputBorder(
              borderRadius: inputRadius,
              borderSide: BorderSide(color: t.lineStrong)),
          enabledBorder: OutlineInputBorder(
              borderRadius: inputRadius,
              borderSide: BorderSide(color: t.lineStrong)),
          focusedBorder: OutlineInputBorder(
              borderRadius: inputRadius,
              borderSide: BorderSide(color: t.accent, width: 2))),
      filledButtonTheme: FilledButtonThemeData(style: touch(t.accent, t.onAccent)),
      outlinedButtonTheme: OutlinedButtonThemeData(
          style: touch().copyWith(
              foregroundColor: WidgetStatePropertyAll(t.ink),
              side: WidgetStatePropertyAll(BorderSide(color: t.lineStrong)))),
      textButtonTheme: TextButtonThemeData(
          style: touch().copyWith(
              foregroundColor: WidgetStatePropertyAll(t.accent))),
      iconButtonTheme: IconButtonThemeData(
          style: ButtonStyle(
              minimumSize: const WidgetStatePropertyAll(
                  Size(pulseTouchTarget, pulseTouchTarget)),
              foregroundColor: WidgetStatePropertyAll(t.ink))),
      chipTheme: ChipThemeData(
          backgroundColor: t.alt,
          selectedColor: t.accentSoft,
          disabledColor: t.sunken,
          labelStyle: TextStyle(color: t.ink),
          secondaryLabelStyle: TextStyle(color: t.ink),
          side: BorderSide(color: t.line),
          shape: RoundedRectangleBorder(borderRadius: pill),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
      navigationBarTheme: NavigationBarThemeData(
          backgroundColor: t.surface,
          indicatorColor: t.accentSoft,
          surfaceTintColor: Colors.transparent,
          height: 64,
          labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
              color: states.contains(WidgetState.selected) ? t.accent : t.muted,
              fontWeight: FontWeight.w600,
              fontSize: 12))),
      snackBarTheme: SnackBarThemeData(
          backgroundColor: t.raised,
          contentTextStyle: TextStyle(color: t.ink),
          actionTextColor: t.accent,
          behavior: SnackBarBehavior.fixed,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(pulseRadiusCard))),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: t.accent),
      dividerTheme: DividerThemeData(color: t.line),
      listTileTheme: ListTileThemeData(
          iconColor: t.muted, textColor: t.ink, minVerticalPadding: 12),
      switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected) ? t.onAccent : t.muted),
          trackColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected) ? t.accent : t.lineStrong)),
      segmentedButtonTheme: SegmentedButtonThemeData(
          style: ButtonStyle(
              minimumSize: const WidgetStatePropertyAll(
                  Size(pulseTouchTarget, pulseTouchTarget)),
              foregroundColor: WidgetStateProperty.resolveWith((states) =>
                  states.contains(WidgetState.selected) ? t.accent : t.ink),
              backgroundColor: WidgetStateProperty.resolveWith((states) =>
                  states.contains(WidgetState.selected) ? t.accentSoft : t.surface),
              side: WidgetStatePropertyAll(BorderSide(color: t.lineStrong)),
              shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(borderRadius: radius)))));
}

class ThemeController extends ChangeNotifier {
  final ServerStore store;
  PulseClient? _client;
  String _preference;
  int _generation = 0;
  String? _pendingRemote;
  Future<void>? _flush;
  ThemeController(this.store)
      : _preference = normalizeThemePreference(store.theme);

  String get preference => _preference;
  ThemeMode get mode => themeModeOf(_preference);

  Future<void> attach(PulseClient? client) async {
    _client = client;
    _pendingRemote = null;
    final generation = ++_generation;
    if (client == null) return;
    try {
      final remote = await client.readThemePreference();
      if (generation != _generation || client != _client) return;
      if (remote != null && remote.synced) {
        await _apply(remote.preference, persist: true);
      }
    } on Exception {
      // Keep the local preference when Pulse or Core cannot sync.
    }
  }

  Future<void> select(String value) async {
    final preference = normalizeThemePreference(value);
    ++_generation;
    await _apply(preference, persist: true);
    if (_client == null) return;
    _pendingRemote = preference;
    await _flushRemote();
  }

  /// One PUT at a time. Later selections replace any value still waiting.
  Future<void> _flushRemote() async {
    while (_flush != null) {
      await _flush;
    }
    if (_client == null || _pendingRemote == null) return;
    final gate = Completer<void>();
    _flush = gate.future;
    try {
      while (_client != null && _pendingRemote != null) {
        final client = _client!;
        final preference = _pendingRemote!;
        _pendingRemote = null;
        final generation = _generation;
        try {
          final remote = await client.saveThemePreference(preference);
          if (client != _client) return;
          if (_pendingRemote != null ||
              generation != _generation ||
              preference != _preference) {
            continue;
          }
          if (remote != null && remote.synced) {
            await _apply(remote.preference, persist: true);
          }
        } on Exception {
          // Local persistence already succeeded. A newer selection still flushes.
        }
      }
    } finally {
      _flush = null;
      gate.complete();
    }
  }

  Future<void> _apply(String preference, {required bool persist}) async {
    _preference = normalizeThemePreference(preference);
    if (persist) await store.saveTheme(_preference);
    notifyListeners();
  }
}

class StatusPill extends StatelessWidget {
  final String label;
  final String kind;
  const StatusPill(this.label, {super.key, this.kind = 'neutral'});
  @override
  Widget build(BuildContext context) {
    final colors = PulseTokens.of(context).status(kind);
    return Container(
        constraints: const BoxConstraints(minHeight: 28),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
            color: colors.bg,
            borderRadius: BorderRadius.circular(pulseRadiusPill),
            border: Border.all(color: colors.border.withValues(alpha: 0.45))),
        child: Text(label,
            style: TextStyle(
                color: colors.text,
                fontWeight: FontWeight.w600,
                fontSize: 12)));
  }
}

class BrandMark extends StatelessWidget {
  final double size;
  const BrandMark({super.key, this.size = 52});
  @override
  Widget build(BuildContext context) {
    final tokens = PulseTokens.of(context);
    return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(size * 0.22),
            gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: tokens.brandGradient)),
        child: Icon(Icons.monitor_heart_outlined,
            size: size * 0.54, color: tokens.onAccent));
  }
}
