import 'dart:async';

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_schedules/awesome_notifications_schedules.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:muslim/core/service/periodic_reminder_constants.dart';
import 'package:muslim/core/utils/app_logger.dart';
import 'package:muslim/core/widgets/lazy_internet_state_scope.dart';
import 'package:muslim/features/prayer_times/data/datasources/prayer_work_manager_data_source.dart';
import 'package:muslim/features/prayer_times/presentation/helper/notification_constants.dart';
import 'package:muslim/features/settings/data/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

/// Handles non-blocking Phase 2 background service registrations.
class AppInitializer {
  AppInitializer(this.prefs);

  final SettingsService _settingsService = SettingsService();
  final SharedPreferences prefs;

  static final Completer<void> _audioReadyCompleter = Completer<void>();
  static bool _audioInitStarted = false;

  /// Completes once `JustAudioBackground.init()` has finished (or safely failed).
  static Future<void> get audioReady => _audioReadyCompleter.future;

  Future<void> initialize() async {
    try {
      await Future.wait([
        workManagerNotify(),
        _initializeAudioBackground(),
        LazyInternetStateScope.ensureInitialized(),
      ]);
    } on Object catch (e) {
      logError('Background initialization error', e);
    }
  }

  Future<void> workManagerNotify() async {
    logInfo('بدأ جدولة الاشعارات ف الخلفيه');

    await Workmanager().initialize(callbackDispatcher);

    // Register prayer times periodic task (daily, offline-capable)
    await Workmanager().registerPeriodicTask(
      NotificationConstants.workManagerUniqueId,
      NotificationConstants.workManagerTaskName,
      frequency: NotificationConstants.workManagerFrequency,
      initialDelay: NotificationConstants.workManagerInitialDelay,
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
    );

    // Only register periodic reminder worker when the user actually enabled it,
    // avoiding a headless FlutterEngine spawn every 15 minutes when disabled.
    final periodicEnabled = await _settingsService.getPeriodicReminderEnabled();
    if (periodicEnabled) {
      await Workmanager().registerPeriodicTask(
        PeriodicReminderConstants.workManagerUniqueId,
        PeriodicReminderConstants.workManagerTaskName,
        frequency: const Duration(minutes: 15),
        initialDelay: const Duration(seconds: 30),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } else {
      await Workmanager().cancelByUniqueName(
        PeriodicReminderConstants.workManagerUniqueId,
      );
    }
  }

  Future<void> _initializeAudioBackground() async {
    if (_audioInitStarted) return _audioReadyCompleter.future;
    _audioInitStarted = true;
    try {
      await JustAudioBackground.init(
        androidNotificationChannelId: 'com.example.muslim.audio',
        androidNotificationChannelName: 'تشغيل التلاوة',
        androidNotificationOngoing: true,
        androidNotificationIcon: 'drawable/ic_muslim_logo',
        androidShowNotificationBadge: true,
      );
    } on Object catch (e) {
      logError('JustAudioBackground init error', e);
    } finally {
      if (!_audioReadyCompleter.isCompleted) {
        _audioReadyCompleter.complete();
      }
    }
  }

  /// Schedules hourly Quran reminders; must be called AFTER startup permissions resolve.
  Future<void> scheduleQuranReminders() async {
    final enabled = await _settingsService.getQuranNotificationsEnabled();
    if (!enabled) {
      logInfo('🚫 الإشعارات معطلة، لن يتم جدولة أي إشعار');
      await AwesomeNotificationsSchedules().cancelSchedulesByChannelKey(
        NotificationConstants.quranChannelKey,
      );
      return;
    }

    try {
      final isAllowed = await AwesomeNotifications().isNotificationAllowed();
      if (!isAllowed) {
        logInfo('ℹ️ إشعارات القرآن: التنبيهات غير مفعلة بالنظام، تخطي الجدولة.');
        return;
      }

      await AwesomeNotificationsSchedules().cancelSchedulesByChannelKey(
        NotificationConstants.quranChannelKey,
      );

      final now = DateTime.now();
      final firstNotification = DateTime(
        now.year,
        now.month,
        now.day,
        now.hour + 1,
      );

      await AwesomeNotifications().createNotification(
        content: NotificationContent(
          id: 1,
          channelKey: NotificationConstants.quranChannelKey,
          title: '📖 تذكير بقراءة القرآن',
          body: 'لا تنس وردك من القرآن الكريم 🌿',
          color: NotificationConstants.quranChannelColor,
        ),
        extensions: [
          NotificationAndroidCrontab.hourly(
            referenceDateTime: firstNotification,
            allowWhileIdle: true,
          ),
        ],
      );
    } on Object catch (e) {
      logError('خطأ أثناء جدولة الإشعارات', e);
    }
  }
}
