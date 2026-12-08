import 'dart:math' as math;

import 'package:adhan/adhan.dart';
import 'package:intl/intl.dart';
import 'package:muslim/features/prayer_times/domain/entities/local_prayer_times.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_calculation_settings.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_type.dart';

/// Immutable UTC instants for all prayers on a single calendar day.
class DayPrayerInstants {
  const DayPrayerInstants({
    required this.date,
    required this.fajrUtc,
    required this.sunriseUtc,
    required this.dhuhrUtc,
    required this.asrUtc,
    required this.maghribUtc,
    required this.ishaUtc,
  });

  final DateTime date;
  final DateTime fajrUtc;
  final DateTime sunriseUtc;
  final DateTime dhuhrUtc;
  final DateTime asrUtc;
  final DateTime maghribUtc;
  final DateTime ishaUtc;

  DateTime? utcFor(PrayerType prayer) => switch (prayer) {
    PrayerType.fajr => fajrUtc,
    PrayerType.sunrise => sunriseUtc,
    PrayerType.dhuhr => dhuhrUtc,
    PrayerType.asr => asrUtc,
    PrayerType.maghrib => maghribUtc,
    PrayerType.isha => ishaUtc,
    PrayerType.jumuah => null,
  };

  LocalPrayerTimes toLocalPrayerTimes({required String cityName}) {
    final formatter = DateFormat.Hm();
    final fajrLocal = fajrUtc.toLocal();
    final sunriseLocal = sunriseUtc.toLocal();
    final dhuhrLocal = dhuhrUtc.toLocal();
    final asrLocal = asrUtc.toLocal();
    final maghribLocal = maghribUtc.toLocal();
    final ishaLocal = ishaUtc.toLocal();

    return LocalPrayerTimes(
      fajr: formatter.format(fajrLocal),
      sunrise: formatter.format(sunriseLocal),
      dhuhr: formatter.format(dhuhrLocal),
      asr: formatter.format(asrLocal),
      maghrib: formatter.format(maghribLocal),
      isha: formatter.format(ishaLocal),
      city: cityName,
      date: date,
      fajrDateTime: fajrLocal,
      sunriseDateTime: sunriseLocal,
      dhuhrDateTime: dhuhrLocal,
      asrDateTime: asrLocal,
      maghribDateTime: maghribLocal,
      ishaDateTime: ishaLocal,
    );
  }
}

/// Pure offline prayer time calculator powered by `adhan`.
class PrayerCalculator {
  const PrayerCalculator();

  DayPrayerInstants calculate(
    Coordinates coordinates,
    DateTime date,
    PrayerCalculationSettings settings,
  ) {
    final params = settings.method.toAdhan().getParameters()
      ..madhab = settings.madhab.toAdhan()
      ..highLatitudeRule = settings.highLatitudeRule.toAdhan()
      ..adjustments = settings.toAdhanAdjustments();

    final prayerTimes = PrayerTimes(
      coordinates,
      DateComponents.from(date),
      params,
    );

    return DayPrayerInstants(
      date: DateTime(date.year, date.month, date.day),
      fajrUtc: prayerTimes.fajr.toUtc(),
      sunriseUtc: prayerTimes.sunrise.toUtc(),
      dhuhrUtc: prayerTimes.dhuhr.toUtc(),
      asrUtc: prayerTimes.asr.toUtc(),
      maghribUtc: prayerTimes.maghrib.toUtc(),
      ishaUtc: prayerTimes.isha.toUtc(),
    );
  }

  /// Calculates great-circle distance in kilometers between two coordinates.
  static double distanceKm(Coordinates a, Coordinates b) {
    const earthRadiusKm = 6371.0;
    final dLat = _degToRad(b.latitude - a.latitude);
    final dLon = _degToRad(b.longitude - a.longitude);
    final lat1 = _degToRad(a.latitude);
    final lat2 = _degToRad(b.latitude);

    final h =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1) *
            math.cos(lat2) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
    return earthRadiusKm * c;
  }

  static double _degToRad(double degrees) => degrees * math.pi / 180.0;
}
