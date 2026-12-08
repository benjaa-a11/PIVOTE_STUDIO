import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/theme/app_theme.dart';

class ThemeProvider extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.dark;
  bool _oledBlack = false;
  String _accentKey = ''; // '' = Automático (Pivote), '#FF4DA6', '#C6F432', '#4DD8FF'
  int _textScaleStep = 3; // 1..5 (default 3 = 1.0x)
  bool _reduceAnimations = false;

  ThemeProvider({SharedPreferences? initialPrefs}) {
    if (initialPrefs != null) {
      _applyPrefs(initialPrefs);
    } else {
      _loadPreferences();
    }
  }

  ThemeMode get themeMode => _themeMode;
  bool get oledBlack => _oledBlack;
  String get accentKey => _accentKey;
  int get textScaleStep => _textScaleStep;
  bool get reduceAnimations => _reduceAnimations;

  ThemeData get lightTheme => AppTheme.buildLightTheme(accentKey: _accentKey);
  ThemeData get darkTheme => AppTheme.buildDarkTheme(
        oledBlack: _oledBlack,
        accentKey: _accentKey,
      );

  double get textScaleFactor {
    switch (_textScaleStep) {
      case 1:
        return 0.90;
      case 2:
        return 0.95;
      case 3:
        return 1.00;
      case 4:
        return 1.06;
      case 5:
        return 1.12;
      default:
        return 1.00;
    }
  }

  bool get isDarkMode {
    if (_themeMode == ThemeMode.system) {
      final platformBrightness =
          SchedulerBinding.instance.platformDispatcher.platformBrightness;
      return platformBrightness == Brightness.dark;
    }
    return _themeMode == ThemeMode.dark;
  }

  String get themeModeLabel {
    if (_themeMode == ThemeMode.dark && _oledBlack) {
      return 'Negro total';
    }
    switch (_themeMode) {
      case ThemeMode.light:
        return 'Claro';
      case ThemeMode.dark:
        return 'Oscuro';
      case ThemeMode.system:
        return 'Sistema';
    }
  }

  Future<void> toggleTheme() async {
    _themeMode = isDarkMode ? ThemeMode.light : ThemeMode.dark;
    await _savePreferences();
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    await _savePreferences();
    notifyListeners();
  }

  Future<void> applyThemePreset({
    required ThemeMode mode,
    required bool oledBlack,
  }) async {
    if (_themeMode == mode && _oledBlack == oledBlack) return;
    _themeMode = mode;
    _oledBlack = oledBlack;
    await _savePreferences();
    notifyListeners();
  }

  Future<void> setAccentKey(String key) async {
    if (_accentKey == key) return;
    _accentKey = key;
    await _savePreferences();
    notifyListeners();
  }

  Future<void> setTextScaleStep(int step) async {
    final clamped = step.clamp(1, 5);
    if (_textScaleStep == clamped) return;
    _textScaleStep = clamped;
    await _savePreferences();
    notifyListeners();
  }

  Future<void> setReduceAnimations(bool value) async {
    if (_reduceAnimations == value) return;
    _reduceAnimations = value;
    await _savePreferences();
    notifyListeners();
  }

  void _applyPrefs(SharedPreferences prefs) {
    final modeStr = prefs.getString('theme_mode');
    if (modeStr == 'light') {
      _themeMode = ThemeMode.light;
    } else if (modeStr == 'system') {
      _themeMode = ThemeMode.system;
    } else if (modeStr == 'dark') {
      _themeMode = ThemeMode.dark;
    } else {
      final legacyDark = prefs.getBool('isDarkMode') ?? true;
      _themeMode = legacyDark ? ThemeMode.dark : ThemeMode.light;
    }

    _oledBlack = prefs.getBool('theme_oled_black') ?? false;
    _accentKey = prefs.getString('theme_accent_key') ?? '';
    _textScaleStep = (prefs.getInt('text_scale_step') ?? 3).clamp(1, 5);
    _reduceAnimations = prefs.getBool('reduce_animations') ?? false;
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _applyPrefs(prefs);
      notifyListeners();
    } catch (e) {
      _themeMode = ThemeMode.dark;
      debugPrint('Error loading theme preferences: $e');
    }
  }

  Future<void> _savePreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final modeStr = _themeMode == ThemeMode.light
          ? 'light'
          : _themeMode == ThemeMode.system
              ? 'system'
              : 'dark';
      await prefs.setString('theme_mode', modeStr);
      await prefs.setBool('isDarkMode', isDarkMode);
      await prefs.setBool('theme_oled_black', _oledBlack);
      await prefs.setString('theme_accent_key', _accentKey);
      await prefs.setInt('text_scale_step', _textScaleStep);
      await prefs.setBool('reduce_animations', _reduceAnimations);
    } catch (e) {
      debugPrint('Error saving theme preferences: $e');
    }
  }
}
