import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Native battery optimization service via [MethodChannel].
///
/// Replaces the `disable_battery_optimization` package.
/// Works on Android only — no-ops silently on other platforms.
abstract final class NativeBatteryService {
  static const _channel = MethodChannel('com.mahmoud.muslim/battery_optimization');

  /// Returns `true` if the app is already ignoring battery optimizations.
  static Future<bool> isIgnoring() async {
    if (!defaultTargetPlatform.isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('isIgnoringBatteryOptimizations') ?? false;
    } on PlatformException catch (e) {
      debugPrint('⚠️ isIgnoringBatteryOptimizations error: $e');
      return false;
    }
  }

  /// Opens the system dialog asking the user to ignore battery optimizations
  /// for this app. Does nothing if already ignoring.
  static Future<void> requestIfNeeded() async {
    if (!defaultTargetPlatform.isAndroid) return;
    try {
      final alreadyIgnoring = await isIgnoring();
      if (alreadyIgnoring) {
        debugPrint('✅ Battery optimization already disabled');
        return;
      }
      await _channel.invokeMethod<void>('requestIgnoreBatteryOptimizations');
    } on PlatformException catch (e) {
      debugPrint('⚠️ requestIgnoreBatteryOptimizations error: $e');
    }
  }

  /// Returns the Android device manufacturer (e.g. 'Xiaomi', 'samsung'), or ''.
  static Future<String> getManufacturer() async {
    if (!defaultTargetPlatform.isAndroid) return '';
    try {
      return await _channel.invokeMethod<String>('getManufacturer') ?? '';
    } on PlatformException catch (_) {
      return '';
    }
  }

  /// Opens the OEM autostart/background management screen with fallback to App Details.
  static Future<void> openAutoStartSettings() async {
    if (!defaultTargetPlatform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openAutoStartSettings');
    } on PlatformException catch (e) {
      debugPrint('⚠️ openAutoStartSettings error: $e');
    }
  }
}

extension on TargetPlatform {
  bool get isAndroid => this == TargetPlatform.android;
}
