import 'package:flutter/foundation.dart';
import 'package:muslim/core/utils/format_helper.dart';
import 'package:muslim/features/surahs_list/data/models/hizb_model.dart';
import 'package:muslim/features/surahs_list/data/models/juz_model.dart';
import 'package:quran/quran.dart' as quran;

/// Distinguishes how the user opened the Quran reader & audio player.
enum QuranRangeType { surah, hizb, juz, fullMushaf }

/// Exact ayah-level range for both Mushaf reading and audio playback.
///
/// Guarantees that tapping a Surah, Hizb, or Juz renders and plays strictly
/// from `(startSurah, startAyah)` through `(endSurah, endAyah)` without
/// leaking surrounding verses on shared pages or cutting off boundary pages.
@immutable
class QuranRange {
  const QuranRange({
    required this.type,
    required this.startSurah,
    required this.startAyah,
    required this.endSurah,
    required this.endAyah,
    this.number,
  });

  factory QuranRange.surah(int surahNumber) => QuranRange(
    type: QuranRangeType.surah,
    number: surahNumber,
    startSurah: surahNumber,
    startAyah: 1,
    endSurah: surahNumber,
    endAyah: quran.getVerseCount(surahNumber),
  );

  factory QuranRange.juz(JuzModel juz) => QuranRange(
    type: QuranRangeType.juz,
    number: juz.number,
    startSurah: juz.startSurah,
    startAyah: juz.startAyah,
    endSurah: juz.endSurah,
    endAyah: juz.endAyah,
  );

  factory QuranRange.hizb(HizbModel hizb) => QuranRange(
    type: QuranRangeType.hizb,
    number: hizb.number,
    startSurah: hizb.startSurah,
    startAyah: hizb.startAyah,
    endSurah: hizb.endSurah,
    endAyah: hizb.endAyah,
  );

  factory QuranRange.fullMushaf() => QuranRange(
    type: QuranRangeType.fullMushaf,
    startSurah: 1,
    startAyah: 1,
    endSurah: 114,
    endAyah: quran.getVerseCount(114),
  );

  final QuranRangeType type;

  /// Surah number (1–114), Hizb number (1–60), or Juz number (1–30).
  final int? number;
  final int startSurah;
  final int startAyah;
  final int endSurah;
  final int endAyah;

  /// First Mushaf page containing [startSurah]:[startAyah].
  int get fromPage => quran.getPageNumber(startSurah, startAyah);

  /// Last Mushaf page containing [endSurah]:[endAyah].
  int get toPage => quran.getPageNumber(endSurah, endAyah);

  /// Unique key for playlist deduplication and smart resume.
  String get key => '${type.name}:$startSurah:$startAyah-$endSurah:$endAyah';

  /// Returns true if `(surah, ayah)` falls within `[start, end]` inclusive.
  bool contains(int surah, int ayah) {
    final afterStart =
        surah > startSurah || (surah == startSurah && ayah >= startAyah);
    final beforeEnd =
        surah < endSurah || (surah == endSurah && ayah <= endAyah);
    return afterStart && beforeEnd;
  }

  /// Expands this range into the exact ordered list of `(surah, ayah)` tuples.
  List<({int surah, int ayah})> expandAyahs() {
    final result = <({int surah, int ayah})>[];
    for (var surah = startSurah; surah <= endSurah; surah++) {
      final first = surah == startSurah ? startAyah : 1;
      final last = surah == endSurah ? endAyah : quran.getVerseCount(surah);
      for (var ayah = first; ayah <= last; ayah++) {
        result.add((surah: surah, ayah: ayah));
      }
    }
    return result;
  }

  /// Human-readable range subtitle for Hizb / Juz modes (e.g. `البقرة ٧٥ ← البقرة ١٤١`).
  String rangeSubtitle({required bool isArabic}) {
    final sName = isArabic
        ? quran.getSurahNameArabic(startSurah)
        : quran.getSurahName(startSurah);
    final eName = isArabic
        ? quran.getSurahNameArabic(endSurah)
        : quran.getSurahName(endSurah);
    final sAyah = isArabic
        ? convertToArabicNumbers(startAyah.toString())
        : startAyah.toString();
    final eAyah = isArabic
        ? convertToArabicNumbers(endAyah.toString())
        : endAyah.toString();

    if (isArabic) {
      return '$sName $sAyah ← $eName $eAyah';
    }
    return '$sName $sAyah → $eName $eAyah';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QuranRange &&
          runtimeType == other.runtimeType &&
          key == other.key &&
          number == other.number;

  @override
  int get hashCode => Object.hash(key, number);
}
