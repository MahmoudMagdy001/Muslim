import 'package:flutter/material.dart';

/// Centralized notification constants for the prayer_times feature.
abstract final class NotificationConstants {
  // ── Colors ───────────────────────────────────────────────────────────
  static const Color defaultNotificationColor = Color(0xFF33A1E0);
  static const Color ledColor = Color(0xFFFFFFFF);

  // ── Quran Channel ────────────────────────────────────────────────────
  static const String quranChannelKey = 'quran_channel';
  static const String quranChannelName = 'Quran Reminders';
  static const String quranChannelDescription = 'Reminders to read Quran';
  static const Color quranChannelColor = defaultNotificationColor;

  // ── Prayer Channels (v2) ─────────────────────────────────────────────
  static const String legacyPrayerChannelKey = 'prayer_reminder';
  static const String prayerChannelKey = prayerAzanFullChannelKey;

  static const String prayerAzanFullChannelKey = 'prayer_azan_full_v2';
  static const String prayerAzanFullChannelName = 'الأذان الكامل';
  static const String prayerAzanFullChannelDescription =
      'إشعارات مواقيت الصلاة بصوت الأذان الكامل';

  static const String prayerAzanShortChannelKey = 'prayer_azan_short_v2';
  static const String prayerAzanShortChannelName = 'تنبيه الصلاة القصير';
  static const String prayerAzanShortChannelDescription =
      'إشعارات مواقيت الصلاة بتنبيه صوتي قصير';

  static const String prayerSilentChannelKey = 'prayer_silent_v2';
  static const String prayerSilentChannelName = 'إشعار الصلاة الصامت';
  static const String prayerSilentChannelDescription =
      'إشعارات مواقيت الصلاة بدون صوت';

  static const List<String> allPrayerChannelKeys = [
    prayerAzanFullChannelKey,
    prayerAzanShortChannelKey,
    prayerSilentChannelKey,
    legacyPrayerChannelKey,
  ];

  static const Color prayerChannelColor = defaultNotificationColor;
  static const String prayerSoundSource = 'resource://raw/azan';
  static const String prayerShortSoundSource = 'resource://raw/salah';
  static const String notificationIcon = 'resource://drawable/ic_muslim_logo';
  static const String stopAzanActionKey = 'STOP_AZAN';

  // ── Update / Safety-net & Test reminders ─────────────────────────────
  static const int updateNotificationId = 999999;
  static const int testAzanNotificationId = 999998;
  static const int updateDelayDays = 3;
  static const int updateHour = 9;

  // ── WorkManager ──────────────────────────────────────────────────────
  static const String workManagerTaskName = 'update_prayer_times_task';
  static const String workManagerUniqueId = 'updatePrayerTimes';
  static const Duration workManagerFrequency = Duration(hours: 24);
  static const Duration workManagerInitialDelay = Duration(minutes: 15);

  // ── Scheduling Horizon ───────────────────────────────────────────────
  static const int scheduleDaysAhead = 14;
  static const int renewalThresholdDays = 7;

  // ── Travel detection ─────────────────────────────────────────────────
  static const double travelThresholdKm = 25.0;
}
