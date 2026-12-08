import 'package:muslim/features/prayer_times/domain/entities/prayer_calculation_settings.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_notification_settings.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_type.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Centralized settings service for app-wide and prayer-specific settings.
class SettingsService {
  static const _quranNotificationsKey = 'quran_notifications';
  static const _autoLocationKey = 'auto_location_enabled';
  static const _periodicReminderEnabledKey = 'periodic_reminder_enabled';
  static const _periodicReminderIntervalKey = 'periodic_reminder_interval';

  // Prayer calculation & sound settings keys
  static const _calcMethodKey = 'prayer_calc_method';
  static const _calcMethodUserSetKey = 'prayer_calc_method_user_set';
  static const _calcMadhabKey = 'prayer_calc_madhab';
  static const _calcHighLatKey = 'prayer_calc_high_lat';
  static const _azanSoundModeKey = 'prayer_azan_sound_mode';
  static const _fullScreenIntentKey = 'prayer_full_screen_intent';

  // Schedule state keys
  static const _scheduledUntilKey = 'prayer_scheduled_until_ms';
  static const _scheduleHashKey = 'prayer_schedule_settings_hash';
  static const _scheduledCountKey = 'prayer_scheduled_count';
  static const _seenAzanOnboardingKey = 'seen_azan_health_onboarding';

  static String _prayerEnabledKey(PrayerType type) =>
      'prayer_notification_${type.id}';

  static String _prayerAdjustmentKey(PrayerType type) =>
      'prayer_adjustment_${type.id}';

  // ── Quran notifications ────────────────────────────────────────────

  Future<void> setQuranNotificationsEnabled({required bool enabled}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_quranNotificationsKey, enabled);
  }

  Future<bool> getQuranNotificationsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_quranNotificationsKey) ?? true;
  }

  // ── Auto location ─────────────────────────────────────────────────

  Future<void> setAutoLocationEnabled({required bool enabled}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoLocationKey, enabled);
  }

  Future<bool> getAutoLocationEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoLocationKey) ?? true;
  }

  // ── Per-prayer notification settings ──────────────────────────────

  Future<PrayerNotificationSettings> getPrayerNotificationSettings() async {
    final prefs = await SharedPreferences.getInstance();

    return PrayerNotificationSettings(
      fajrEnabled: prefs.getBool(_prayerEnabledKey(PrayerType.fajr)) ?? true,
      dhuhrEnabled: prefs.getBool(_prayerEnabledKey(PrayerType.dhuhr)) ?? true,
      asrEnabled: prefs.getBool(_prayerEnabledKey(PrayerType.asr)) ?? true,
      maghribEnabled:
          prefs.getBool(_prayerEnabledKey(PrayerType.maghrib)) ?? true,
      ishaEnabled: prefs.getBool(_prayerEnabledKey(PrayerType.isha)) ?? true,
      jumuahEnabled:
          prefs.getBool(_prayerEnabledKey(PrayerType.jumuah)) ?? true,
    );
  }

  Future<void> setPrayerEnabled(
    PrayerType type, {
    required bool enabled,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prayerEnabledKey(type), enabled);
  }

  Future<bool> isPrayerEnabled(PrayerType type) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prayerEnabledKey(type)) ?? true;
  }

  // ── Prayer calculation & azan sound settings ──────────────────────

  Future<PrayerCalculationSettings> getPrayerCalculationSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final adjustments = <PrayerType, int>{};
    for (final prayer in PrayerType.values) {
      final val = prefs.getInt(_prayerAdjustmentKey(prayer));
      if (val != null && val != 0) {
        adjustments[prayer] = val;
      }
    }

    return PrayerCalculationSettings(
      method: CalculationMethodType.fromId(prefs.getString(_calcMethodKey)),
      madhab: MadhabType.fromId(prefs.getString(_calcMadhabKey)),
      highLatitudeRule: HighLatitudeRuleType.fromId(
        prefs.getString(_calcHighLatKey),
      ),
      minuteAdjustments: adjustments,
      soundMode: AzanSoundMode.fromId(prefs.getString(_azanSoundModeKey)),
      fullScreenIntent: prefs.getBool(_fullScreenIntentKey) ?? false,
    );
  }

  Future<void> savePrayerCalculationSettings(
    PrayerCalculationSettings settings, {
    bool markMethodAsUserSet = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_calcMethodKey, settings.method.id);
    if (markMethodAsUserSet) {
      await prefs.setBool(_calcMethodUserSetKey, true);
    }
    await prefs.setString(_calcMadhabKey, settings.madhab.id);
    await prefs.setString(_calcHighLatKey, settings.highLatitudeRule.id);
    await prefs.setString(_azanSoundModeKey, settings.soundMode.id);
    await prefs.setBool(_fullScreenIntentKey, settings.fullScreenIntent);
    for (final prayer in PrayerType.values) {
      await prefs.setInt(
        _prayerAdjustmentKey(prayer),
        settings.adjustmentFor(prayer),
      );
    }
  }

  Future<bool> hasUserSetCalculationMethod() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_calcMethodUserSetKey) ?? false;
  }

  // ── Schedule horizon metadata ─────────────────────────────────────

  Future<DateTime?> getScheduledUntil() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_scheduledUntilKey);
    if (ms == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<String?> getScheduleSettingsHash() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_scheduleHashKey);
  }

  Future<int> getScheduledCount() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_scheduledCountKey) ?? 0;
  }

  Future<void> saveScheduleState({
    required DateTime scheduledUntil,
    required String settingsHash,
    required int count,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      _scheduledUntilKey,
      scheduledUntil.millisecondsSinceEpoch,
    );
    await prefs.setString(_scheduleHashKey, settingsHash);
    await prefs.setInt(_scheduledCountKey, count);
  }

  // ── Azan Health onboarding flag ───────────────────────────────────

  Future<bool> hasSeenAzanHealthOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_seenAzanOnboardingKey) ?? false;
  }

  Future<void> setSeenAzanHealthOnboarding({required bool seen}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_seenAzanOnboardingKey, seen);
  }

  // ── Periodic reminder settings ───────────────────────────────────

  Future<void> setPeriodicReminderEnabled({required bool enabled}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_periodicReminderEnabledKey, enabled);
  }

  Future<bool> getPeriodicReminderEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_periodicReminderEnabledKey) ?? false;
  }

  Future<void> setPeriodicReminderInterval(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_periodicReminderIntervalKey, minutes);
  }

  Future<int> getPeriodicReminderInterval() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_periodicReminderIntervalKey) ?? 15;
  }
}
