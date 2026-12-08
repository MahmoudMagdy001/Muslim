import 'package:adhan/adhan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_calculation_settings.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_notification_settings.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_type.dart';
import 'package:muslim/features/prayer_times/domain/services/prayer_scheduler.dart';

class _ScheduledCall {
  _ScheduledCall({
    required this.id,
    required this.prayer,
    required this.atUtc,
    required this.soundMode,
  });

  final int id;
  final PrayerType prayer;
  final DateTime atUtc;
  final AzanSoundMode soundMode;
}

class _FakeAzanNotifier implements AzanNotifier {
  bool allowed = true;
  int cancelCalls = 0;
  final List<_ScheduledCall> scheduled = [];
  DateTime? safetyNetAtUtc;

  @override
  Future<bool> isAllowed() async => allowed;

  @override
  Future<void> cancelAllPrayerSchedules() async {
    cancelCalls++;
    scheduled.clear();
    safetyNetAtUtc = null;
  }

  @override
  Future<void> scheduleAzan({
    required int id,
    required PrayerType prayer,
    required DateTime atUtc,
    required AzanSoundMode soundMode,
    required bool fullScreenIntent,
  }) async {
    scheduled.add(
      _ScheduledCall(
        id: id,
        prayer: prayer,
        atUtc: atUtc,
        soundMode: soundMode,
      ),
    );
  }

  @override
  Future<void> scheduleRenewalSafetyNet({required DateTime atUtc}) async {
    safetyNetAtUtc = atUtc;
  }

  @override
  Future<void> scheduleTestAzan({required AzanSoundMode soundMode}) async {}
}

class _InMemoryScheduleStore implements PrayerScheduleStore {
  DateTime? until;
  String? hash;
  int count = 0;

  @override
  Future<DateTime?> getScheduledUntil() async => until;

  @override
  Future<String?> getSettingsHash() async => hash;

  @override
  Future<int> getScheduledCount() async => count;

  @override
  Future<void> saveScheduleState({
    required DateTime scheduledUntil,
    required String settingsHash,
    required int count,
  }) async {
    until = scheduledUntil;
    hash = settingsHash;
    this.count = count;
  }
}

class _FakeLocationProvider implements PrayerLocationProvider {
  _FakeLocationProvider(this.coords);

  Coordinates? coords;

  @override
  Future<Coordinates?> getCachedCoordinates() async => coords;

  @override
  Future<String?> getCachedCityName() async => 'القاهرة';
}

class _FakeSettingsProvider implements PrayerScheduleSettingsProvider {
  PrayerCalculationSettings calc = const PrayerCalculationSettings();
  PrayerNotificationSettings notif = const PrayerNotificationSettings();

  @override
  Future<PrayerCalculationSettings> getCalculationSettings() async => calc;

  @override
  Future<PrayerNotificationSettings> getNotificationSettings() async => notif;
}

void main() {
  final cairo = Coordinates(30.0444, 31.2357);

  group('PrayerScheduler', () {
    test('schedules 14 days of enabled prayers in UTC with unique IDs and safety net', () async {
      final notifier = _FakeAzanNotifier();
      final store = _InMemoryScheduleStore();
      final location = _FakeLocationProvider(cairo);
      final settings = _FakeSettingsProvider();
      final fixedNow = DateTime(2026, 3, 20, 1); // 01:00 local, before Fajr

      final scheduler = PrayerScheduler(
        notifier: notifier,
        store: store,
        locationProvider: location,
        settingsProvider: settings,
        clock: () => fixedNow,
      );

      final report = await scheduler.ensureScheduled();

      expect(report.outcome, ScheduleOutcome.scheduled);
      expect(report.scheduledCount, 14 * 5);
      expect(notifier.scheduled.length, 70);
      expect(notifier.scheduled.every((s) => s.atUtc.isUtc), isTrue);

      // Unique IDs across all 14 days
      final uniqueIds = notifier.scheduled.map((s) => s.id).toSet();
      expect(uniqueIds.length, 70);

      // Safety-net notification scheduled at horizonEnd - 1 day
      expect(notifier.safetyNetAtUtc, isNotNull);
      expect(store.until, DateTime(2026, 4, 2));
    });

    test('is idempotent: second call returns upToDate without cancelling', () async {
      final notifier = _FakeAzanNotifier();
      final store = _InMemoryScheduleStore();
      final scheduler = PrayerScheduler(
        notifier: notifier,
        store: store,
        locationProvider: _FakeLocationProvider(cairo),
        settingsProvider: _FakeSettingsProvider(),
        clock: () => DateTime(2026, 3, 20, 1),
      );

      final first = await scheduler.ensureScheduled();
      final second = await scheduler.ensureScheduled();

      expect(first.outcome, ScheduleOutcome.scheduled);
      expect(second.outcome, ScheduleOutcome.upToDate);
      expect(notifier.cancelCalls, 1);
    });

    test('reschedules automatically when calculation settings change', () async {
      final notifier = _FakeAzanNotifier();
      final store = _InMemoryScheduleStore();
      final settings = _FakeSettingsProvider();
      final scheduler = PrayerScheduler(
        notifier: notifier,
        store: store,
        locationProvider: _FakeLocationProvider(cairo),
        settingsProvider: settings,
        clock: () => DateTime(2026, 3, 20, 1),
      );

      await scheduler.ensureScheduled();
      settings.calc = settings.calc.copyWith(soundMode: AzanSoundMode.shortAlert);
      final second = await scheduler.ensureScheduled();

      expect(second.outcome, ScheduleOutcome.scheduled);
      expect(notifier.cancelCalls, 2);
      expect(
        notifier.scheduled.every((s) => s.soundMode == AzanSoundMode.shortAlert),
        isTrue,
      );
    });

    test('respects disabled prayers and skips past prayers', () async {
      final notifier = _FakeAzanNotifier();
      final settings = _FakeSettingsProvider()
        ..notif = const PrayerNotificationSettings(fajrEnabled: false);
      final scheduler = PrayerScheduler(
        notifier: notifier,
        store: _InMemoryScheduleStore(),
        locationProvider: _FakeLocationProvider(cairo),
        settingsProvider: settings,
        clock: () => DateTime(2026, 3, 20, 1),
      );

      final report = await scheduler.ensureScheduled();

      expect(report.scheduledCount, 14 * 4);
      expect(
        notifier.scheduled.any((s) => s.prayer == PrayerType.fajr),
        isFalse,
      );
    });

    test('returns notAllowed or noLocation gracefully without crashing', () async {
      final notifier = _FakeAzanNotifier()..allowed = false;
      final scheduler = PrayerScheduler(
        notifier: notifier,
        store: _InMemoryScheduleStore(),
        locationProvider: _FakeLocationProvider(null),
        settingsProvider: _FakeSettingsProvider(),
      );

      expect(
        (await scheduler.ensureScheduled()).outcome,
        ScheduleOutcome.notAllowed,
      );

      notifier.allowed = true;
      expect(
        (await scheduler.ensureScheduled()).outcome,
        ScheduleOutcome.noLocation,
      );
    });
  });
}
