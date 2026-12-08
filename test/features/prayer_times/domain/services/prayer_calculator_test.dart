import 'package:adhan/adhan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_calculation_settings.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_type.dart';
import 'package:muslim/features/prayer_times/domain/services/prayer_calculator.dart';

void main() {
  const calculator = PrayerCalculator();
  final cairo = Coordinates(30.0444, 31.2357);

  group('PrayerCalculator', () {
    test('calculates valid ordered UTC prayer instants for Cairo', () {
      final date = DateTime(2026, 3, 20);
      final instants = calculator.calculate(
        cairo,
        date,
        const PrayerCalculationSettings(),
      );

      expect(instants.fajrUtc.isUtc, isTrue);
      expect(instants.fajrUtc.isBefore(instants.sunriseUtc), isTrue);
      expect(instants.sunriseUtc.isBefore(instants.dhuhrUtc), isTrue);
      expect(instants.dhuhrUtc.isBefore(instants.asrUtc), isTrue);
      expect(instants.asrUtc.isBefore(instants.maghribUtc), isTrue);
      expect(instants.maghribUtc.isBefore(instants.ishaUtc), isTrue);
    });

    test('UTC instants have no 1-hour jump across Egypt DST transition', () {
      // Egypt switches to DST on the last Friday of April (2026-04-24).
      final beforeDst = calculator.calculate(
        cairo,
        DateTime(2026, 4, 23),
        const PrayerCalculationSettings(),
      );
      final onDst = calculator.calculate(
        cairo,
        DateTime(2026, 4, 24),
        const PrayerCalculationSettings(),
      );

      final fajrDiffMinutes =
          (onDst.fajrUtc.difference(beforeDst.fajrUtc).inMinutes - 24 * 60)
              .abs();
      final maghribDiffMinutes =
          (onDst.maghribUtc.difference(beforeDst.maghribUtc).inMinutes -
                  24 * 60)
              .abs();

      expect(fajrDiffMinutes, lessThanOrEqualTo(3));
      expect(maghribDiffMinutes, lessThanOrEqualTo(3));
    });

    test('Hanafi madhab computes a later Asr than Shafi', () {
      final date = DateTime(2026, 6, 15);
      final shafi = calculator.calculate(
        cairo,
        date,
        const PrayerCalculationSettings(),
      );
      final hanafi = calculator.calculate(
        cairo,
        date,
        const PrayerCalculationSettings(madhab: MadhabType.hanafi),
      );

      expect(hanafi.asrUtc.isAfter(shafi.asrUtc), isTrue);
      expect(
        hanafi.asrUtc.difference(shafi.asrUtc).inMinutes,
        greaterThan(30),
      );
    });

    test('applies manual minute adjustments accurately', () {
      final date = DateTime(2026, 5, 10);
      final baseline = calculator.calculate(
        cairo,
        date,
        const PrayerCalculationSettings(),
      );
      final adjusted = calculator.calculate(
        cairo,
        date,
        const PrayerCalculationSettings(
          minuteAdjustments: {
            PrayerType.maghrib: 5,
            PrayerType.fajr: -3,
          },
        ),
      );

      expect(
        adjusted.maghribUtc.difference(baseline.maghribUtc).inMinutes,
        5,
      );
      expect(
        adjusted.fajrUtc.difference(baseline.fajrUtc).inMinutes,
        -3,
      );
    });

    test('distanceKm detects travel > 25 km accurately', () {
      final alexandria = Coordinates(31.2001, 29.9187);
      final nearbyCairo = Coordinates(30.0500, 31.2400);

      expect(PrayerCalculator.distanceKm(cairo, alexandria), greaterThan(150));
      expect(PrayerCalculator.distanceKm(cairo, nearbyCairo), lessThan(2));
    });
  });
}
