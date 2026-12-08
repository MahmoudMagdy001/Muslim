import 'package:adhan/adhan.dart';
import 'package:muslim/core/utils/app_logger.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_calculation_settings.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_notification_settings.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_type.dart';
import 'package:muslim/features/prayer_times/domain/services/prayer_calculator.dart';
import 'package:muslim/features/prayer_times/presentation/helper/notification_constants.dart';

enum ScheduleOutcome { scheduled, upToDate, notAllowed, noLocation }

class ScheduleReport {
  const ScheduleReport({
    required this.outcome,
    this.scheduledCount = 0,
    this.scheduledUntil,
  });

  const ScheduleReport.notAllowed() : this(outcome: ScheduleOutcome.notAllowed);
  const ScheduleReport.noLocation() : this(outcome: ScheduleOutcome.noLocation);
  const ScheduleReport.upToDate(DateTime until, int count)
    : this(
        outcome: ScheduleOutcome.upToDate,
        scheduledUntil: until,
        scheduledCount: count,
      );
  const ScheduleReport.scheduled(int count, DateTime until)
    : this(
        outcome: ScheduleOutcome.scheduled,
        scheduledCount: count,
        scheduledUntil: until,
      );

  final ScheduleOutcome outcome;
  final int scheduledCount;
  final DateTime? scheduledUntil;
}

abstract class AzanNotifier {
  Future<bool> isAllowed();

  Future<void> cancelAllPrayerSchedules();

  Future<void> scheduleAzan({
    required int id,
    required PrayerType prayer,
    required DateTime atUtc,
    required AzanSoundMode soundMode,
    required bool fullScreenIntent,
  });

  Future<void> scheduleRenewalSafetyNet({required DateTime atUtc});

  Future<void> scheduleTestAzan({required AzanSoundMode soundMode});
}

abstract class PrayerScheduleStore {
  Future<DateTime?> getScheduledUntil();
  Future<String?> getSettingsHash();
  Future<int> getScheduledCount();
  Future<void> saveScheduleState({
    required DateTime scheduledUntil,
    required String settingsHash,
    required int count,
  });
}

abstract class PrayerLocationProvider {
  Future<Coordinates?> getCachedCoordinates();
  Future<String?> getCachedCityName();
}

abstract class PrayerScheduleSettingsProvider {
  Future<PrayerCalculationSettings> getCalculationSettings();
  Future<PrayerNotificationSettings> getNotificationSettings();
}

/// Optional callback invoked after scheduling succeeds so widgets can refresh.
typedef OnPrayerScheduleUpdated = Future<void> Function(
  List<DayPrayerInstants> days,
  String cityName,
);

/// Single source of truth for idempotent, 14-day rolling UTC azan scheduling.
class PrayerScheduler {
  PrayerScheduler({
    required AzanNotifier notifier,
    required PrayerScheduleStore store,
    required PrayerLocationProvider locationProvider,
    required PrayerScheduleSettingsProvider settingsProvider,
    PrayerCalculator calculator = const PrayerCalculator(),
    DateTime Function()? clock,
    OnPrayerScheduleUpdated? onScheduleUpdated,
  }) : _notifier = notifier,
       _store = store,
       _locationProvider = locationProvider,
       _settingsProvider = settingsProvider,
       _calculator = calculator,
       _clock = clock ?? DateTime.now,
       _onScheduleUpdated = onScheduleUpdated;

  static const int horizonDays = NotificationConstants.scheduleDaysAhead;
  static const int renewalThresholdDays =
      NotificationConstants.renewalThresholdDays;

  final AzanNotifier _notifier;
  final PrayerScheduleStore _store;
  final PrayerLocationProvider _locationProvider;
  final PrayerScheduleSettingsProvider _settingsProvider;
  final PrayerCalculator _calculator;
  final DateTime Function() _clock;
  final OnPrayerScheduleUpdated? _onScheduleUpdated;

  bool _isRunning = false;

  static const List<PrayerType> azanPrayers = [
    PrayerType.fajr,
    PrayerType.dhuhr,
    PrayerType.asr,
    PrayerType.maghrib,
    PrayerType.isha,
  ];

  /// Computes a deterministic, collision-free notification ID for a prayer on [date].
  static int notificationIdFor(DateTime date, PrayerType prayer) =>
      (date.year * 10000 + date.month * 100 + date.day) * 10 +
      prayer.notificationIndex;

  Future<ScheduleReport> ensureScheduled({bool force = false}) async {
    if (_isRunning) {
      logWarning('⚠️ جدولة الأذان جارية بالفعل، تم تجاهل الطلب المكرر');
      final until = await _store.getScheduledUntil();
      final count = await _store.getScheduledCount();
      if (until != null) return ScheduleReport.upToDate(until, count);
      return const ScheduleReport.notAllowed();
    }

    _isRunning = true;
    try {
      if (!await _notifier.isAllowed()) {
        logInfo('ℹ️ الأذان: التنبيهات غير مفعلة بالنظام، تم تخطي الجدولة.');
        // Still keep the Home Screen Widget synced when coordinates exist.
        final coords = await _locationProvider.getCachedCoordinates();
        if (coords != null && _onScheduleUpdated != null) {
          final calcSettings = await _settingsProvider.getCalculationSettings();
          final nowLocal = _clock();
          final today = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);
          final calculatedDays = List.generate(
            horizonDays,
            (i) => _calculator.calculate(
              coords,
              today.add(Duration(days: i)),
              calcSettings,
            ),
          );
          final city = (await _locationProvider.getCachedCityName()) ?? 'القاهرة';
          try {
            await _onScheduleUpdated(calculatedDays, city);
          } on Object catch (e) {
            logWarning('تعذر تحديث ويدجت الشاشة الرئيسية: $e');
          }
        }
        return const ScheduleReport.notAllowed();
      }

      final coords = await _locationProvider.getCachedCoordinates();
      if (coords == null) {
        logWarning('⚠️ لا توجد إحداثيات محفوظة لجدولة الأذان.');
        return const ScheduleReport.noLocation();
      }

      final calcSettings = await _settingsProvider.getCalculationSettings();
      final notifSettings = await _settingsProvider.getNotificationSettings();
      final currentHash = _computeHash(coords, calcSettings, notifSettings);

      final nowLocal = _clock();
      final nowUtc = nowLocal.toUtc();
      final today = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);

      if (!force) {
        final storedUntil = await _store.getScheduledUntil();
        final storedHash = await _store.getSettingsHash();
        final storedCount = await _store.getScheduledCount();

        if (storedUntil != null &&
            storedHash == currentHash &&
            storedUntil.difference(today).inDays >= renewalThresholdDays) {
          logInfo('✅ الأذان مجدول ومحدث حتى $storedUntil ($storedCount منبّه)');
          return ScheduleReport.upToDate(storedUntil, storedCount);
        }
      }

      await _notifier.cancelAllPrayerSchedules();

      final calculatedDays = <DayPrayerInstants>[];
      var scheduledCount = 0;

      for (var i = 0; i < horizonDays; i++) {
        final day = today.add(Duration(days: i));
        final instants = _calculator.calculate(coords, day, calcSettings);
        calculatedDays.add(instants);

        for (final prayer in azanPrayers) {
          if (!notifSettings.isEnabled(prayer)) continue;
          final atUtc = instants.utcFor(prayer);
          if (atUtc == null || !atUtc.isAfter(nowUtc)) continue;

          final id = notificationIdFor(day, prayer);
          await _notifier.scheduleAzan(
            id: id,
            prayer: prayer,
            atUtc: atUtc,
            soundMode: calcSettings.soundMode,
            fullScreenIntent: calcSettings.fullScreenIntent,
          );
          scheduledCount++;
        }
      }

      final horizonEnd = today.add(const Duration(days: horizonDays - 1));
      final safetyNetLocal = DateTime(
        horizonEnd.year,
        horizonEnd.month,
        horizonEnd.day - 1,
        NotificationConstants.updateHour,
      );
      if (safetyNetLocal.toUtc().isAfter(nowUtc)) {
        await _notifier.scheduleRenewalSafetyNet(atUtc: safetyNetLocal.toUtc());
      }

      await _store.saveScheduleState(
        scheduledUntil: horizonEnd,
        settingsHash: currentHash,
        count: scheduledCount,
      );

      final cityName = await _locationProvider.getCachedCityName() ?? 'القاهرة';
      if (_onScheduleUpdated != null) {
        try {
          await _onScheduleUpdated(calculatedDays, cityName);
        } on Object catch (e) {
          logWarning('تعذر تحديث ويدجت الشاشة الرئيسية: $e');
        }
      }

      logSuccess(
        '✅ تم جدولة $scheduledCount منبّه أذان بنجاح حتى $horizonEnd (أفق $horizonDays يوم)',
      );
      return ScheduleReport.scheduled(scheduledCount, horizonEnd);
    } finally {
      _isRunning = false;
    }
  }

  String _computeHash(
    Coordinates coords,
    PrayerCalculationSettings calc,
    PrayerNotificationSettings notif,
  ) {
    final lat = coords.latitude.toStringAsFixed(3);
    final lng = coords.longitude.toStringAsFixed(3);
    final enabledFlags = azanPrayers
        .map((p) => '${p.id}:${notif.isEnabled(p) ? 1 : 0}')
        .join(',');
    return '$lat,$lng|${calc.signature}|$enabledFlags';
  }
}
