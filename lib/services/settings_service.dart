import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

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

  bool get onboardingDone => _onboardingDone;
  ThemeMode get themeMode => _theme;
  PageColor get pageColor => _pageColor;
  double get textSize => _textSize;
  bool get readerTipShown => _readerTipShown;
  bool get keepScreenOn => _keepScreenOn;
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

  Future<void> setPaged(bool value) async {
    _paged = value;
    await _prefs?.setBool(_kPaged, value);
  }
}
