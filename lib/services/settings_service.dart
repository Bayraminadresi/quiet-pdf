import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

import '../strings.dart';

/// How PDF pages and reading mode text are colored.
enum PageColor { normal, sepia, night }

/// Page view layout: one long scroll, or one page at a time like a book.
enum PageLayout { scroll, pages }

class SettingsService {
  static const _kLanguage = 'language';
  static const _kOnboardingDone = 'onboarding_done';
  static const _kTheme = 'theme_mode';
  static const _kPageColor = 'page_color';
  static const _kTextSize = 'reader_text_size';
  static const _kReaderTipShown = 'reader_tip_shown';
  static const _kKeepScreenOn = 'keep_screen_on';
  static const _kPageLayout = 'page_layout';

  static const double minTextSize = 14;
  static const double maxTextSize = 30;

  SharedPreferences? _prefs;
  bool _onboardingDone = false;
  ThemeMode _theme = ThemeMode.system;
  PageColor _pageColor = PageColor.normal;
  double _textSize = 18;
  bool _readerTipShown = false;
  bool _keepScreenOn = false;
  PageLayout _pageLayout = PageLayout.scroll;

  bool get onboardingDone => _onboardingDone;
  ThemeMode get themeMode => _theme;
  PageColor get pageColor => _pageColor;
  double get textSize => _textSize;
  bool get readerTipShown => _readerTipShown;
  bool get keepScreenOn => _keepScreenOn;
  PageLayout get pageLayout => _pageLayout;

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
    final layout = prefs.getString(_kPageLayout);
    _pageLayout = PageLayout.values.firstWhere((l) => l.name == layout, orElse: () => PageLayout.scroll);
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

  Future<void> setPageLayout(PageLayout value) async {
    _pageLayout = value;
    await _prefs?.setString(_kPageLayout, value.name);
  }
}
