import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:muslim/core/service/native_battery_service.dart';
import 'package:permission_handler/permission_handler.dart';

/// Startup permission flow:
/// - Always requests notifications & location quietly if not yet granted.
/// - On the very first launch ([isFirstLaunch] == true), also requests Exact
///   Alarms (`PreciseAlarms`) and Battery Optimization exemption sequentially
///   so Azan notifications work reliably out of the box.
Future<({bool notificationsGranted, bool locationGranted})>
requestStartupPermissions({bool isFirstLaunch = false}) async {
  var notificationsGranted = false;
  try {
    notificationsGranted = await checkNotificationPermission();
  } on Object catch (e) {
    debugPrint('Notification permission error: $e');
  }

  var locationGranted = false;
  try {
    locationGranted = await checkLocationPermission();
  } on Object catch (e) {
    debugPrint('Location permission error: $e');
  }

  if (isFirstLaunch) {
    try {
      await checkExactAlarmPermission();
    } on Object catch (e) {
      debugPrint('Exact alarm permission error: $e');
    }

    try {
      await checkBatteryOptimization();
    } on Object catch (e) {
      debugPrint('Battery optimization permission error: $e');
    }
  }

  return (
    notificationsGranted: notificationsGranted,
    locationGranted: locationGranted,
  );
}

Future<bool> requestAllPermissions({
  bool includeBattery = true,
  bool openSettingsIfPermanentlyDenied = false,
}) async {
  try {
    await checkNotificationPermission();
  } on Object catch (e) {
    debugPrint('Notification permission error: $e');
  }

  var locationGranted = false;
  try {
    locationGranted = await checkLocationPermission(
      openSettingsIfPermanentlyDenied: openSettingsIfPermanentlyDenied,
    );
  } on Object catch (e) {
    debugPrint('Location permission error: $e');
  }

  if (includeBattery) {
    try {
      await checkBatteryOptimization();
    } on Object catch (e) {
      debugPrint('Battery optimization check error: $e');
    }
  }

  return locationGranted;
}

// ponytail: check location permission status without showing a blocking prompt
Future<bool> isLocationPermissionGranted() async =>
    Permission.locationWhenInUse.isGranted;

Future<bool> checkNotificationPermission() async {
  try {
    final isAllowed = await AwesomeNotifications().isNotificationAllowed();
    if (!isAllowed) {
      await AwesomeNotifications().requestPermissionToSendNotifications();
      return await AwesomeNotifications().isNotificationAllowed();
    }
    return true;
  } on Object catch (e) {
    debugPrint('Notification permission request error: $e');
    return false;
  }
}

Future<bool> checkLocationPermission({
  bool openSettingsIfPermanentlyDenied = false,
}) async {
  final status = await Permission.locationWhenInUse.status;
  if (status.isDenied) {
    final result = await Permission.locationWhenInUse.request();
    return result.isGranted;
  }
  if (status.isPermanentlyDenied) {
    if (openSettingsIfPermanentlyDenied) {
      await openAppSettings();
    }
    return false;
  }
  return status.isGranted;
}

Future<bool> checkExactAlarmPermission() async {
  try {
    final allowed = await AwesomeNotifications().checkPermissionList(
      permissions: const [NotificationPermission.PreciseAlarms],
    );
    if (allowed.contains(NotificationPermission.PreciseAlarms)) {
      return true;
    }
    await AwesomeNotifications().requestPermissionToSendNotifications(
      permissions: const [NotificationPermission.PreciseAlarms],
      openSettingsWhenDenied: true,
    );
    final updated = await AwesomeNotifications().checkPermissionList(
      permissions: const [NotificationPermission.PreciseAlarms],
    );
    return updated.contains(NotificationPermission.PreciseAlarms);
  } on Object catch (e) {
    debugPrint('Exact alarm permission request error: $e');
    return false;
  }
}

Future<void> checkBatteryOptimization() async {
  await NativeBatteryService.requestIfNeeded();
}
