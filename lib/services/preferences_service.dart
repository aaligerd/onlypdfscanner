import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum PdfQuality {
  high('High', 1.0),
  medium('Medium', 0.45),
  small('Small', 0.18);

  const PdfQuality(this.label, this.sizeFactor);

  final String label;
  final double sizeFactor;

  static PdfQuality fromName(String? value) {
    return PdfQuality.values.firstWhere(
      (q) => q.name == value,
      orElse: () => PdfQuality.medium,
    );
  }
}

enum PdfPageSize {
  a4('A4'),
  letter('Letter'),
  legal('Legal');

  const PdfPageSize(this.label);

  final String label;

  static PdfPageSize fromName(String? value) {
    return PdfPageSize.values.firstWhere(
      (s) => s.name == value,
      orElse: () => PdfPageSize.a4,
    );
  }
}

/// Persists user preferences (theme, default PDF quality, page size, auto-crop).
class AppPreferences extends ChangeNotifier {
  AppPreferences._();

  static final AppPreferences instance = AppPreferences._();

  static const _themeKey = 'app_theme_mode';
  static const _qualityKey = 'default_pdf_quality';
  static const _pageSizeKey = 'default_page_size';
  static const _autoCropKey = 'auto_crop_enabled';
  static const _isProKey = 'is_pro_unlocked';

  SharedPreferences? _prefs;

  ThemeMode _themeMode = ThemeMode.system;
  PdfQuality _defaultQuality = PdfQuality.medium;
  PdfPageSize _defaultPageSize = PdfPageSize.a4;
  bool _autoCrop = true;
  bool _isPro = false;

  ThemeMode get themeMode => _themeMode;
  PdfQuality get defaultQuality => _defaultQuality;
  PdfPageSize get defaultPageSize => _defaultPageSize;
  bool get autoCrop => _autoCrop;
  bool get isPro => _isPro;

  String get themeModeLabel {
    switch (_themeMode) {
      case ThemeMode.system:
        return 'System';
      case ThemeMode.light:
        return 'Light';
      case ThemeMode.dark:
        return 'Dark';
    }
  }

  Future<void> load() async {
    _prefs ??= await SharedPreferences.getInstance();
    final savedTheme = _prefs!.getString(_themeKey);
    _themeMode = ThemeMode.values.firstWhere(
      (m) => m.name == savedTheme,
      orElse: () => ThemeMode.system,
    );
    _defaultQuality = PdfQuality.fromName(_prefs!.getString(_qualityKey));
    _defaultPageSize = PdfPageSize.fromName(_prefs!.getString(_pageSizeKey));
    _autoCrop = _prefs!.getBool(_autoCropKey) ?? true;
    _isPro = _prefs!.getBool(_isProKey) ?? false;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString(_themeKey, mode.name);
  }

  Future<void> setDefaultQuality(PdfQuality quality) async {
    if (_defaultQuality == quality) return;
    _defaultQuality = quality;
    notifyListeners();
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString(_qualityKey, quality.name);
  }

  Future<void> setDefaultPageSize(PdfPageSize pageSize) async {
    if (_defaultPageSize == pageSize) return;
    _defaultPageSize = pageSize;
    notifyListeners();
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString(_pageSizeKey, pageSize.name);
  }

  Future<void> setAutoCrop(bool enabled) async {
    if (_autoCrop == enabled) return;
    _autoCrop = enabled;
    notifyListeners();
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setBool(_autoCropKey, enabled);
  }

  Future<void> setProUnlocked(bool unlocked) async {
    if (_isPro == unlocked) return;
    _isPro = unlocked;
    notifyListeners();
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setBool(_isProKey, unlocked);
  }
}
