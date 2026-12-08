import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muslim/core/bootstrap/app_bootstrap.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('AppBootstrap persisted state readers', () {
    test('returns sensible defaults when SharedPreferences is empty', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      expect(AppBootstrap.readLocale(prefs), const Locale('ar'));
      expect(AppBootstrap.readThemeMode(prefs), ThemeMode.system);
      expect(AppBootstrap.readFontSize(prefs), 18.0);
      expect(AppBootstrap.readReciter(prefs), 'ar.alafasy');
    });

    test('reads persisted theme, locale, font size, and reciter accurately', () async {
      SharedPreferences.setMockInitialValues({
        'appLanguage': 'en',
        'themeMode': 'ThemeMode.dark',
        'fontSize': 22.5,
        'selected_reciter': 'ar.husary',
      });
      final prefs = await SharedPreferences.getInstance();

      expect(AppBootstrap.readLocale(prefs), const Locale('en'));
      expect(AppBootstrap.readThemeMode(prefs), ThemeMode.dark);
      expect(AppBootstrap.readFontSize(prefs), 22.5);
      expect(AppBootstrap.readReciter(prefs), 'ar.husary');
    });

    test('reads light theme mode accurately', () async {
      SharedPreferences.setMockInitialValues({
        'themeMode': 'ThemeMode.light',
      });
      final prefs = await SharedPreferences.getInstance();

      expect(AppBootstrap.readThemeMode(prefs), ThemeMode.light);
    });
  });
}
