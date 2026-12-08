import 'package:adhan/adhan.dart';
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_schedules/awesome_notifications_schedules.dart';
import 'package:muslim/core/utils/app_logger.dart';
import 'package:muslim/features/prayer_times/data/services/prayer_home_widget_service.dart';
import 'package:muslim/features/prayer_times/domain/entities/local_prayer_times.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_calculation_settings.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_notification_settings.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_type.dart';
import 'package:muslim/features/prayer_times/domain/services/prayer_scheduler.dart';
import 'package:muslim/features/prayer_times/presentation/helper/notification_constants.dart';
import 'package:muslim/features/settings/data/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Awesome Notifications adapter implementing [AzanNotifier].
class AwesomeAzanNotifier implements AzanNotifier {
  const AwesomeAzanNotifier();

  @override
  Future<bool> isAllowed() => AwesomeNotifications().isNotificationAllowed();

  @override
  Future<void> cancelAllPrayerSchedules() async {
    for (final key in NotificationConstants.allPrayerChannelKeys) {
      try {
        await AwesomeNotificationsSchedules().cancelSchedulesByChannelKey(key);
      } on Object catch (e) {
        logWarning('تعذر إلغاء جدول القناة $key: $e');
      }
    }
    try {
      await AwesomeNotificationsSchedules().cancelSchedule(
        NotificationConstants.updateNotificationId,
      );
    } on Object catch (_) {}
  }

  @override
  Future<void> scheduleAzan({
    required int id,
    required PrayerType prayer,
    required DateTime atUtc,
    required AzanSoundMode soundMode,
    required bool fullScreenIntent,
  }) async {
    final u = atUtc.toUtc();
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: id,
        channelKey: soundMode.channelKey,
        title: 'أذان ${prayer.arabicName}',
        body: 'حان الآن موعد أذان ${prayer.arabicName}',
        wakeUpScreen: true,
        fullScreenIntent: fullScreenIntent,
        category: NotificationCategory.Alarm,
        color: NotificationConstants.prayerChannelColor,
      ),
      actionButtons: [
        NotificationActionButton(
          key: NotificationConstants.stopAzanActionKey,
          label: 'إيقاف الأذان',
          actionType: ActionType.DismissAction,
        ),
      ],
      extensions: [
        NotificationCalendar(
          year: u.year,
          month: u.month,
          day: u.day,
          hour: u.hour,
          minute: u.minute,
          second: 0,
          timeZone: AwesomeNotifications.utcTimeZoneIdentifier,
          allowWhileIdle: true,
        ),
      ],
    );
  }

  @override
  Future<void> scheduleRenewalSafetyNet({required DateTime atUtc}) async {
    final u = atUtc.toUtc();
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: NotificationConstants.updateNotificationId,
        channelKey: NotificationConstants.prayerSilentChannelKey,
        title: 'تجديد مواقيت الصلاة',
        body: 'افتح التطبيق لتجديد جدول الأذان للأيام القادمة',
        category: NotificationCategory.Reminder,
        color: NotificationConstants.prayerChannelColor,
      ),
      extensions: [
        NotificationCalendar(
          year: u.year,
          month: u.month,
          day: u.day,
          hour: u.hour,
          minute: u.minute,
          second: 0,
          timeZone: AwesomeNotifications.utcTimeZoneIdentifier,
          allowWhileIdle: true,
          preciseAlarm: false,
        ),
      ],
    );
  }

  @override
  Future<void> scheduleTestAzan({required AzanSoundMode soundMode}) async {
    final fireAtUtc = DateTime.now().toUtc().add(const Duration(seconds: 10));
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: NotificationConstants.testAzanNotificationId,
        channelKey: soundMode.channelKey,
        title: 'اختبار الأذان',
        body: 'تم جدولة وتشغيل الأذان بنجاح — كل الإعدادات تعمل بشكل سليم',
        wakeUpScreen: true,
        category: NotificationCategory.Alarm,
        color: NotificationConstants.prayerChannelColor,
      ),
      actionButtons: [
        NotificationActionButton(
          key: NotificationConstants.stopAzanActionKey,
          label: 'إيقاف الأذان',
          actionType: ActionType.DismissAction,
        ),
      ],
      extensions: [
        NotificationCalendar(
          year: fireAtUtc.year,
          month: fireAtUtc.month,
          day: fireAtUtc.day,
          hour: fireAtUtc.hour,
          minute: fireAtUtc.minute,
          second: fireAtUtc.second,
          timeZone: AwesomeNotifications.utcTimeZoneIdentifier,
          allowWhileIdle: true,
        ),
      ],
    );
  }
}

class SharedPrefsPrayerScheduleStore implements PrayerScheduleStore {
  SharedPrefsPrayerScheduleStore(this._settingsService);

  final SettingsService _settingsService;

  @override
  Future<DateTime?> getScheduledUntil() => _settingsService.getScheduledUntil();

  @override
  Future<String?> getSettingsHash() =>
      _settingsService.getScheduleSettingsHash();

  @override
  Future<int> getScheduledCount() => _settingsService.getScheduledCount();

  @override
  Future<void> saveScheduleState({
    required DateTime scheduledUntil,
    required String settingsHash,
    required int count,
  }) => _settingsService.saveScheduleState(
    scheduledUntil: scheduledUntil,
    settingsHash: settingsHash,
    count: count,
  );
}

class SharedPrefsPrayerLocationProvider implements PrayerLocationProvider {
  const SharedPrefsPrayerLocationProvider();

  static const _latKey = 'lat';
  static const _lngKey = 'lng';
  static const _cityKey = 'city_name';

  @override
  Future<Coordinates?> getCachedCoordinates() async {
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble(_latKey);
    final lng = prefs.getDouble(_lngKey);
    if (lat == null || lng == null) return null;
    return Coordinates(lat, lng);
  }

  @override
  Future<String?> getCachedCityName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_cityKey);
  }
}

class SettingsPrayerScheduleProvider implements PrayerScheduleSettingsProvider {
  SettingsPrayerScheduleProvider(this._settingsService);

  final SettingsService _settingsService;

  @override
  Future<PrayerCalculationSettings> getCalculationSettings() =>
      _settingsService.getPrayerCalculationSettings();

  @override
  Future<PrayerNotificationSettings> getNotificationSettings() =>
      _settingsService.getPrayerNotificationSettings();
}

abstract class PrayerNotificationLocalDataSource {
  Future<void> scheduleAll(
    List<LocalPrayerTimes> days,
    PrayerNotificationSettings settings,
  );

  Future<void> cancelAll();
}

/// Delegates to [PrayerScheduler] / [AwesomeAzanNotifier] for backward compatibility.
class PrayerNotificationLocalDataSourceImpl
    implements PrayerNotificationLocalDataSource {
  PrayerNotificationLocalDataSourceImpl({
    AzanNotifier? notifier,
    PrayerScheduler? scheduler,
  }) : _notifier = notifier ?? const AwesomeAzanNotifier(),
       _scheduler = scheduler;

  final AzanNotifier _notifier;
  final PrayerScheduler? _scheduler;

  @override
  Future<void> scheduleAll(
    List<LocalPrayerTimes> days,
    PrayerNotificationSettings settings,
  ) async {
    final scheduler =
        _scheduler ??
        createDefaultPrayerScheduler(notifier: _notifier);
    await scheduler.ensureScheduled(force: true);
  }

  @override
  Future<void> cancelAll() async {
    await _notifier.cancelAllPrayerSchedules();
    logInfo('تم إلغاء جميع إشعارات الصلاة السابقة');
  }
}

/// Factory that builds a ready-to-use [PrayerScheduler] (safe in background isolates).
PrayerScheduler createDefaultPrayerScheduler({
  SettingsService? settingsService,
  AzanNotifier notifier = const AwesomeAzanNotifier(),
  OnPrayerScheduleUpdated? onScheduleUpdated,
}) {
  final settings = settingsService ?? SettingsService();
  return PrayerScheduler(
    notifier: notifier,
    store: SharedPrefsPrayerScheduleStore(settings),
    locationProvider: const SharedPrefsPrayerLocationProvider(),
    settingsProvider: SettingsPrayerScheduleProvider(settings),
    onScheduleUpdated:
        onScheduleUpdated ?? PrayerHomeWidgetService.updateFromSchedule,
  );
}
