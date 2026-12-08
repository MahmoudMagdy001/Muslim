import 'package:flutter_test/flutter_test.dart';
import 'package:muslim/features/quran/domain/entities/quran_range.dart';
import 'package:muslim/features/surahs_list/data/models/hizb_model.dart';
import 'package:muslim/features/surahs_list/data/models/juz_model.dart';
import 'package:quran/quran.dart' as quran;

List<JuzModel> _buildAllJuzs() => List.generate(JuzModel.starts.length, (i) {
  final start = JuzModel.starts[i];
  final startSurah = start['surah'] as int;
  final startAyah = start['ayah'] as int;
  late final int endSurah;
  late final int endAyah;
  if (i < JuzModel.starts.length - 1) {
    final next = JuzModel.starts[i + 1];
    final nextSurah = next['surah'] as int;
    final nextAyah = next['ayah'] as int;
    if (nextAyah == 1) {
      endSurah = nextSurah - 1;
      endAyah = quran.getVerseCount(endSurah);
    } else {
      endSurah = nextSurah;
      endAyah = nextAyah - 1;
    }
  } else {
    endSurah = 114;
    endAyah = quran.getVerseCount(114);
  }
  return JuzModel(
    number: i + 1,
    startSurah: startSurah,
    startAyah: startAyah,
    endSurah: endSurah,
    endAyah: endAyah,
  );
});

List<HizbModel> _buildAllHizbs() => List.generate(HizbModel.starts.length, (i) {
  final start = HizbModel.starts[i];
  final startSurah = start['surah'] as int;
  final startAyah = start['ayah'] as int;
  late final int endSurah;
  late final int endAyah;
  if (i < HizbModel.starts.length - 1) {
    final next = HizbModel.starts[i + 1];
    final nextSurah = next['surah'] as int;
    final nextAyah = next['ayah'] as int;
    if (nextAyah == 1) {
      endSurah = nextSurah - 1;
      endAyah = quran.getVerseCount(endSurah);
    } else {
      endSurah = nextSurah;
      endAyah = nextAyah - 1;
    }
  } else {
    endSurah = 114;
    endAyah = quran.getVerseCount(114);
  }
  return HizbModel(
    number: i + 1,
    startSurah: startSurah,
    startAyah: startAyah,
    endSurah: endSurah,
    endAyah: endAyah,
  );
});

void main() {
  group('QuranRange', () {
    test('single Surah on shared page 604 (Al-Ikhlas 112) excludes 113 & 114', () {
      final range = QuranRange.surah(112);

      expect(range.type, QuranRangeType.surah);
      expect(range.fromPage, 604);
      expect(range.toPage, 604);

      final ayahs = range.expandAyahs();
      expect(ayahs.length, 4);
      expect(ayahs.first, (surah: 112, ayah: 1));
      expect(ayahs.last, (surah: 112, ayah: 4));

      expect(range.contains(112, 1), isTrue);
      expect(range.contains(112, 4), isTrue);
      expect(range.contains(113, 1), isFalse);
      expect(range.contains(114, 1), isFalse);
    });

    test('Hizb 1 and Hizb 2 share page 11 with zero cutoffs and zero overlap', () {
      final hizbs = _buildAllHizbs();
      final hizb1 = QuranRange.hizb(hizbs[0]); // 1:1 .. 2:74
      final hizb2 = QuranRange.hizb(hizbs[1]); // 2:75 .. 2:141

      expect(hizb1.endSurah, 2);
      expect(hizb1.endAyah, 74);
      expect(hizb2.startSurah, 2);
      expect(hizb2.startAyah, 75);

      // Both include shared page 11
      expect(hizb1.toPage, 11);
      expect(hizb2.fromPage, 11);

      expect(hizb1.contains(2, 74), isTrue);
      expect(hizb1.contains(2, 75), isFalse);
      expect(hizb2.contains(2, 74), isFalse);
      expect(hizb2.contains(2, 75), isTrue);

      expect(hizb1.expandAyahs().last, (surah: 2, ayah: 74));
      expect(hizb2.expandAyahs().first, (surah: 2, ayah: 75));
    });

    test('Juz 3 and Juz 4 share page 62 with zero cutoffs and zero overlap', () {
      final juzs = _buildAllJuzs();
      final juz3 = QuranRange.juz(juzs[2]); // 2:253 .. 3:92
      final juz4 = QuranRange.juz(juzs[3]); // 3:93 .. 4:23

      expect(juz3.endSurah, 3);
      expect(juz3.endAyah, 92);
      expect(juz4.startSurah, 3);
      expect(juz4.startAyah, 93);

      expect(juz3.toPage, juz4.fromPage);
      expect(juz3.contains(3, 92), isTrue);
      expect(juz3.contains(3, 93), isFalse);
      expect(juz4.contains(3, 92), isFalse);
      expect(juz4.contains(3, 93), isTrue);
    });

    test('all 30 Juzs partition the exact 6236 ayahs of the Quran without gaps or duplicates', () {
      final juzs = _buildAllJuzs();
      final seen = <String>{};
      var total = 0;

      for (final juz in juzs) {
        final range = QuranRange.juz(juz);
        final ayahs = range.expandAyahs();
        total += ayahs.length;
        for (final a in ayahs) {
          expect(seen.add('${a.surah}:${a.ayah}'), isTrue);
        }
      }

      expect(total, 6236);
      expect(seen.length, 6236);
    });

    test('all 60 Hizbs partition the exact 6236 ayahs of the Quran without gaps or duplicates', () {
      final hizbs = _buildAllHizbs();
      final seen = <String>{};
      var total = 0;

      for (final hizb in hizbs) {
        final range = QuranRange.hizb(hizb);
        final ayahs = range.expandAyahs();
        total += ayahs.length;
        for (final a in ayahs) {
          expect(seen.add('${a.surah}:${a.ayah}'), isTrue);
        }
      }

      expect(total, 6236);
      expect(seen.length, 6236);
    });
  });
}
