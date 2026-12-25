import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/drawing.dart';
import '../strings.dart';

/// How PDF pages and reading mode text are colored.
enum PageColor { normal, sepia, night }

/// Which way pages move in page view: down (vertical) or to the right (horizontal).
enum ScrollDir { down, right }

class SettingsService {
  static const _kLanguage = 'language';
  static const _kOnboardingDone = 'onboarding_done';
  static const _kTheme = 'theme_mode';
  static const _kPageColor = 'page_color';
  static const _kTextSize = 'reader_text_size';
  static const _kReaderTipShown = 'reader_tip_shown';
  static const _kKeepScreenOn = 'keep_screen_on';
  static const _kPageLayout = 'page_layout'; // 1.1.0 only, read once for migration
  static const _kScrollDir = 'scroll_dir';
  static const _kPaged = 'paged';
  static const _kEdgeTap = 'edge_tap';
  static const _kDrawTipShown = 'draw_tip_shown';
  static const _kPenColor = 'pen_color';
  static const _kPenWidth = 'pen_width';
  static const _kMarkerColor = 'marker_color';
  static const _kMarkerWidth = 'marker_width';

  /// Line widths in page points: thin, medium, thick.
  static const List<double> penWidths = [1.2, 2.5, 5];
  static const List<double> markerWidths = [8, 14, 22];
  static const List<int> penColors = [0xFFE53935, 0xFF1E88E5, 0xFF43A047, 0xFF212121, 0xFFFB8C00, 0xFF8E24AA];
  static const List<int> markerColors = [0xFFFFEB3B, 0xFF76FF03, 0xFF40C4FF, 0xFFFF80AB, 0xFFFFAB40, 0xFFB388FF];

  static const double minTextSize = 14;
  static const double maxTextSize = 30;

  SharedPreferences? _prefs;
  bool _onboardingDone = false;
  ThemeMode _theme = ThemeMode.system;
  PageColor _pageColor = PageColor.normal;
  double _textSize = 18;
  bool _readerTipShown = false;
  bool _keepScreenOn = false;
  ScrollDir _scrollDir = ScrollDir.down;
  bool _paged = false;
  bool _edgeTap = false;
  bool _drawTipShown = false;
  int _penColor = penColors.first;
  double _penWidth = penWidths[1];
  int _markerColor = markerColors.first;
  double _markerWidth = markerWidths[1];

  bool get onboardingDone => _onboardingDone;
  ThemeMode get themeMode => _theme;
  PageColor get pageColor => _pageColor;
  double get textSize => _textSize;
  bool get readerTipShown => _readerTipShown;
  bool get keepScreenOn => _keepScreenOn;

  /// In page by page mode, a tap near the left or right edge turns the page. Off unless asked for.
  bool get edgeTap => _edgeTap;
  bool get drawTipShown => _drawTipShown;

  int drawColor(DrawTool t) => t == DrawTool.pen ? _penColor : _markerColor;
  double drawWidth(DrawTool t) => t == DrawTool.pen ? _penWidth : _markerWidth;
  ScrollDir get scrollDir => _scrollDir;

  /// One page at a time, snapping like a book, instead of free scrolling.
  bool get paged => _paged;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;
    S.lang = prefs.getString(_kLanguage) == AppLang.tr.name ? AppLang.tr : AppLang.en;
    _onboardingDone = prefs.getBool(_kOnboardingDone) ?? false;
    final theme = prefs.getString(_kTheme);
    _theme = ThemeMode.values.firstWhere((m) => m.name == theme, orElse: () => ThemeMode.system);
    final color = prefs.getString(_kPageColor);
    _pageColor = PageColor.values.firstWhere((c) => c.name == color, orElse: () => PageColor.normal);
    _textSize = (prefs.getDouble(_kTextSize) ?? 18).clamp(minTextSize, maxTextSize);
    _readerTipShown = prefs.getBool(_kReaderTipShown) ?? false;
    _keepScreenOn = prefs.getBool(_kKeepScreenOn) ?? false;
    final dir = prefs.getString(_kScrollDir);
    final oldPages = prefs.getString(_kPageLayout) == 'pages';
    _scrollDir = dir == null
        ? (oldPages ? ScrollDir.right : ScrollDir.down)
        : ScrollDir.values.firstWhere((d) => d.name == dir, orElse: () => ScrollDir.down);
    _paged = prefs.getBool(_kPaged) ?? oldPages;
    _edgeTap = prefs.getBool(_kEdgeTap) ?? false;
    _drawTipShown = prefs.getBool(_kDrawTipShown) ?? false;
    T known<T>(List<T> all, T? saved, T other) => all.contains(saved) ? saved as T : other;
    _penColor = known(penColors, prefs.getInt(_kPenColor), penColors.first);
    _penWidth = known(penWidths, prefs.getDouble(_kPenWidth), penWidths[1]);
    _markerColor = known(markerColors, prefs.getInt(_kMarkerColor), markerColors.first);
    _markerWidth = known(markerWidths, prefs.getDouble(_kMarkerWidth), markerWidths[1]);
  }

  /// Also switches [S.lang] so new builds use the chosen language.
  Future<void> setLanguage(AppLang value) async {
    S.lang = value;
    await _prefs?.setString(_kLanguage, value.name);
  }

  Future<void> setOnboardingDone(bool value) async {
    _onboardingDone = value;
    await _prefs?.setBool(_kOnboardingDone, value);
  }

  Future<void> setThemeMode(ThemeMode value) async {
    _theme = value;
    await _prefs?.setString(_kTheme, value.name);
  }

  Future<void> setPageColor(PageColor value) async {
    _pageColor = value;
    await _prefs?.setString(_kPageColor, value.name);
  }

  Future<void> setTextSize(double value) async {
    _textSize = value.clamp(minTextSize, maxTextSize);
    await _prefs?.setDouble(_kTextSize, _textSize);
  }

  Future<void> setReaderTipShown() async {
    _readerTipShown = true;
    await _prefs?.setBool(_kReaderTipShown, true);
  }

  Future<void> setKeepScreenOn(bool value) async {
    _keepScreenOn = value;
    await _prefs?.setBool(_kKeepScreenOn, value);
  }

  Future<void> setScrollDir(ScrollDir value) async {
    _scrollDir = value;
    await _prefs?.setString(_kScrollDir, value.name);
  }

  Future<void> setEdgeTap(bool value) async {
    _edgeTap = value;
    await _prefs?.setBool(_kEdgeTap, value);
  }

  Future<void> setDrawTipShown() async {
    _drawTipShown = true;
    await _prefs?.setBool(_kDrawTipShown, true);
  }

  Future<void> setDrawColor(DrawTool t, int argb) async {
    t == DrawTool.pen ? _penColor = argb : _markerColor = argb;
    await _prefs?.setInt(t == DrawTool.pen ? _kPenColor : _kMarkerColor, argb);
  }

  Future<void> setDrawWidth(DrawTool t, double width) async {
    t == DrawTool.pen ? _penWidth = width : _markerWidth = width;
    await _prefs?.setDouble(t == DrawTool.pen ? _kPenWidth : _kMarkerWidth, width);
  }

  Future<void> setPaged(bool value) async {
    _paged = value;
    await _prefs?.setBool(_kPaged, value);
  }
}
