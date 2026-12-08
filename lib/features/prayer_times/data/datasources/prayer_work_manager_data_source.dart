import 'dart:math';

import 'package:adhan/adhan.dart';
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_schedules/awesome_notifications_schedules.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:muslim/core/service/periodic_reminder_channel_factory.dart';
import 'package:muslim/core/service/periodic_reminder_constants.dart';
import 'package:muslim/core/utils/app_logger.dart';
import 'package:muslim/features/prayer_times/data/datasources/prayer_notification_local_data_source.dart';
import 'package:muslim/features/prayer_times/domain/services/prayer_calculator.dart';
import 'package:muslim/features/prayer_times/presentation/helper/notification_channel_factory.dart';
import 'package:muslim/features/prayer_times/presentation/helper/notification_constants.dart';
import 'package:muslim/features/settings/data/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

/// WorkManager callback dispatcher for background prayer time & reminder updates.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();

    final now = DateTime.now();
    logInfo('🎯 WorkManager task started! Task: $task - Time: $now');

    if (task == PeriodicReminderConstants.workManagerTaskName) {
      return _handlePeriodicReminderTask();
    }
    return _handlePrayerTimesTask();
  });
}

Future<bool> _handlePrayerTimesTask() async {
  try {
    // Initialize v2 prayer channels in the background isolate
    await AwesomeNotifications().initialize(
      NotificationConstants.notificationIcon,
      createPrayerChannels(),
    );
    await removeLegacyPrayerChannel();

    final settingsService = SettingsService();

    // Best-effort cached/last-known position check (no background location permission needed)
    var movedSignificantly = false;
    if (await settingsService.getAutoLocationEnabled()) {
      movedSignificantly = await _tryRefreshLastKnownCoordinates();
    }

    final scheduler = createDefaultPrayerScheduler(
      settingsService: settingsService,
    );
    final report = await scheduler.ensureScheduled(force: movedSignificantly);
    logSuccess(
      '✅ WorkManager prayer task finished: ${report.outcome.name} '
      '(count=${report.scheduledCount}, until=${report.scheduledUntil})',
    );
    return true;
  } on Object catch (e, s) {
    logError('خطأ في WorkManager prayer task', e, s);
    return false;
  }
}

Future<bool> _tryRefreshLastKnownCoordinates() async {
  try {
    final lastKnown = await Geolocator.getLastKnownPosition();
    if (lastKnown == null) return false;

    final prefs = await SharedPreferences.getInstance();
    final oldLat = prefs.getDouble('lat');
    final oldLng = prefs.getDouble('lng');
    final newCoords = Coordinates(lastKnown.latitude, lastKnown.longitude);

    if (oldLat == null || oldLng == null) {
      await prefs.setDouble('lat', newCoords.latitude);
      await prefs.setDouble('lng', newCoords.longitude);
      return true;
    }

    final distanceKm = PrayerCalculator.distanceKm(
      Coordinates(oldLat, oldLng),
      newCoords,
    );
    if (distanceKm >= NotificationConstants.travelThresholdKm) {
      await prefs.setDouble('lat', newCoords.latitude);
      await prefs.setDouble('lng', newCoords.longitude);
      logInfo('✈️ تم رصد انتقال مسافة ${distanceKm.toStringAsFixed(1)} كم في الخلفية');
      return true;
    }
  } on Object catch (_) {}
  return false;
}

Future<bool> _handlePeriodicReminderTask() async {
  final now = DateTime.now();
  logInfo('🔄 Periodic Reminder WorkManager started! Time: $now');

  try {
    await AwesomeNotifications().initialize(
      PeriodicReminderConstants.notificationIcon,
      [createPeriodicReminderChannel()],
    );

    final settingsService = SettingsService();
    final isEnabled = await settingsService.getPeriodicReminderEnabled();
    final intervalMinutes = await settingsService.getPeriodicReminderInterval();

    if (!isEnabled) {
      logInfo('🚫 Periodic reminders disabled, cancelling any existing');
      await AwesomeNotificationsSchedules().cancelSchedule(
        PeriodicReminderConstants.periodicReminderNotificationId,
      );
      return true;
    }

    // Only reschedule if not already scheduled — avoids resetting timers > 15 min
    final existing = await AwesomeNotificationsSchedules()
        .listScheduledNotifications();
    final alreadyScheduled = existing.any(
      (s) =>
          s.content?.id ==
          PeriodicReminderConstants.periodicReminderNotificationId,
    );
    if (alreadyScheduled) {
      logInfo('✅ Periodic reminder already scheduled, skipping reset');
      return true;
    }

    final random = Random();
    const messages = PeriodicReminderConstants.reminderMessages;
    final message = messages[random.nextInt(messages.length)];

    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: PeriodicReminderConstants.periodicReminderNotificationId,
        channelKey: PeriodicReminderConstants.reminderChannelKey,
        title: message['title'],
        body: message['body'],
        category: NotificationCategory.Reminder,
        color: PeriodicReminderConstants.reminderChannelColor,
      ),
      extensions: [
        NotificationInterval(
          interval: Duration(minutes: intervalMinutes),
          repeats: true,
          allowWhileIdle: true,
          timeZone: await AwesomeNotifications().getLocalTimeZoneIdentifier(),
        ),
      ],
    );

    logSuccess(
      '✅ Periodic reminder scheduled: every $intervalMinutes minutes',
    );
    return true;
  } on Object catch (e, s) {
    logError('❌ Error in Periodic Reminder WorkManager', e, s);
    return false;
  }
}
