import 'dart:convert';

import 'package:home_widget/home_widget.dart';
import 'package:muslim/core/utils/app_logger.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_type.dart';
import 'package:muslim/features/prayer_times/domain/services/prayer_calculator.dart';

/// Persists the 14-day prayer schedule (including Sunrise) for the native
/// Android home screen widget so it can compute next prayer, progress arc,
/// and countdown without waking Flutter.
abstract final class PrayerHomeWidgetService {
  static const String androidWidgetName = 'PrayerWidgetProvider';
  static const String scheduleJsonKey = 'prayer_schedule_json';
  static const String cityKey = 'prayer_city';

  /// Ordered daily prayers shown in the home screen widget (matches in-app card).
  static const List<PrayerType> widgetPrayers = [
    PrayerType.fajr,
    PrayerType.sunrise,
    PrayerType.dhuhr,
    PrayerType.asr,
    PrayerType.maghrib,
    PrayerType.isha,
  ];

  static Future<void> updateFromSchedule(
    List<DayPrayerInstants> days,
    String cityName,
  ) async {
    try {
      final entries = <Map<String, Object>>[];
      for (final day in days) {
        for (final prayer in widgetPrayers) {
          final utc = day.utcFor(prayer);
          if (utc == null) continue;
          entries.add({
            'id': prayer.id,
            'name': prayer.arabicName,
            'ms': utc.millisecondsSinceEpoch,
            'azan': prayer.hasAzan,
          });
        }
      }

      await HomeWidget.saveWidgetData<String>(
        scheduleJsonKey,
        jsonEncode(entries),
      );
      await HomeWidget.saveWidgetData<String>(cityKey, cityName);
      await HomeWidget.updateWidget(androidName: androidWidgetName);
    } on Object catch (e) {
      logWarning('تعذر تحديث ويدجت الشاشة الرئيسية: $e');
    }
  }
}
