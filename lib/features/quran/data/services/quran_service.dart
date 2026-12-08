import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:muslim/features/quran/domain/entities/quran_range.dart';
import 'package:muslim/features/settings/data/constants/reciters_name_arabic.dart';
import 'package:quran/quran.dart' as quran;
import 'package:shared_preferences/shared_preferences.dart';

class QuranService {
  QuranService(this._audioPlayer);
  final AudioPlayer _audioPlayer;

  // StreamController لتحديثات آخر آية تم الاستماع إليها
  final StreamController<Map<String, dynamic>?> _lastPlayedController =
      StreamController<Map<String, dynamic>?>.broadcast();

  // StreamController لنقرات الإشعارات
  final StreamController<bool> _notificationClickController =
      StreamController<bool>.broadcast();

  bool _pendingNotificationClick = false;
  bool get hasPendingNotificationClick => _pendingNotificationClick;

  AudioPlayer get audioPlayer => _audioPlayer;

  int? get currentSurah => _currentSurah ?? (_getMetadataFromPlayer('surah') as int?);
  String? get currentReciter =>
      _currentReciter ?? (_getMetadataFromPlayer('reciter') as String?);

  int? _currentSurah;
  String? _currentReciter;
  QuranRange? _currentRange;

  QuranRange? get currentRange => _currentRange;
  String? get currentRangeKey => _currentRange?.key;

  /// Maps playlist index → (surah, ayah) for the active playlist
  List<({int surah, int ayah})> _rangeAyahMap = [];

  /// Returns the (surah, ayah) at a given playlist index
  ({int surah, int ayah})? getAyahAtIndex(int index) {
    if (index >= 0 && index < _rangeAyahMap.length) {
      return _rangeAyahMap[index];
    }
    return null;
  }

  /// Returns the currently active `(surah, ayah)` in the audio player, if any.
  ({int surah, int ayah})? get currentAyahEntry {
    final idx = _audioPlayer.currentIndex;
    if (idx == null) return null;
    return getAyahAtIndex(idx);
  }

  /// Finds the playlist index of `(surah, ayah)` in the active range, or `-1`.
  int indexOfAyah(int surah, int ayah) {
    for (var i = 0; i < _rangeAyahMap.length; i++) {
      final entry = _rangeAyahMap[i];
      if (entry.surah == surah && entry.ayah == ayah) return i;
    }
    return -1;
  }

  bool get isQuranPlaying {
    final service = _getMetadataFromPlayer('service') as String?;
    final surah = _getMetadataFromPlayer('surah') as int?;
    return _audioPlayer.playing && (service == 'quran' || surah != null);
  }

  dynamic _getMetadataFromPlayer(String key) {
    final tag = _audioPlayer.sequenceState.currentSource?.tag;
    if (tag is MediaItem) {
      return tag.extras?[key];
    }
    return null;
  }

  /// يحسب الرقم التسلسلي العام للآية (عبر جميع السور)
  int globalAyahNumber(int surah, int ayah) {
    var offset = 0;
    for (var s = 1; s < surah; s++) {
      offset += quran.getVerseCount(s);
    }
    return offset + ayah;
  }

  /// يبني رابط الصوت لآية معينة
  String ayahAudioUrl(String reciter, int verseNumber, {int bitrate = 64}) =>
      'https://cdn.islamic.network/quran/audio/$bitrate/$reciter/$verseNumber.mp3';

  /// تحضير قائمة تشغيل للسورة المختارة
  StreamSubscription<int?>? _indexSubscription;

  Future<void> prepareSurahPlaylist({
    required int surahNumber,
    required String reciter,
  }) => prepareRangePlaylist(
    range: QuranRange.surah(surahNumber),
    reciter: reciter,
  );

  /// تحضير قائمة تشغيل دقيقة بالآية لأي مدى (سورة، حزب، جزء، أو المصحف)
  Future<void> prepareRangePlaylist({
    required QuranRange range,
    required String reciter,
  }) async {
    if (_isSameRangeAsCurrent(range, reciter) &&
        _audioPlayer.audioSource != null &&
        _rangeAyahMap.isNotEmpty) {
      return;
    }

    _currentRange = range;
    _currentReciter = reciter;

    final ayahMap = range.expandAyahs();
    final audioSources = ayahMap
        .map(
          (entry) => _createAudioSourceForVerse(
            surahNumber: entry.surah,
            verseNumber: entry.ayah,
            reciter: reciter,
          ),
        )
        .toList();

    _rangeAyahMap = ayahMap;
    if (ayahMap.isNotEmpty) {
      _currentSurah = ayahMap.first.surah;
    }

    try {
      await _audioPlayer.stop();
      await _audioPlayer.setAudioSources(audioSources);
    } on Object catch (_) {
      // Safe fallback when offline or host cannot be resolved
    }

    await _indexSubscription?.cancel();
    _indexSubscription = _audioPlayer.currentIndexStream.listen(
      (index) async {
        if (index != null && index < _rangeAyahMap.length) {
          final entry = _rangeAyahMap[index];
          _currentSurah = entry.surah;

          final prefs = await SharedPreferences.getInstance();
          await prefs.setInt('lastSurah', entry.surah);
          await prefs.setInt('lastVerse', entry.ayah);
          await prefs.setString('lastReciter', reciter);

          _lastPlayedController.add({
            'surah': entry.surah,
            'verse': entry.ayah,
            'reciter': reciter,
          });
        }
      },
      onError: (_) {},
    );
  }

  /// تشغيل الصوت
  Future<void> play() async {
    try {
      await _audioPlayer.play();
    } on Object catch (_) {}
  }

  /// إيقاف مؤقت
  Future<void> pause() async {
    try {
      await _audioPlayer.pause();
    } on Object catch (_) {}
  }

  /// الانتقال إلى موضع أو آية معينة
  Future<void> seek(Duration position, {int? index}) async {
    try {
      await _audioPlayer.seek(position, index: index);
    } on Object catch (_) {}
  }

  /// الانتقال إلى الآية التالية
  Future<void> seekToNext() async {
    try {
      await _audioPlayer.seekToNext();
    } on Object catch (_) {}
  }

  /// الانتقال إلى الآية السابقة
  Future<void> seekToPrevious() async {
    try {
      await _audioPlayer.seekToPrevious();
    } on Object catch (_) {}
  }

  /// الحصول على Stream لتحديثات آخر استماع
  Stream<Map<String, dynamic>?> get lastPlayedStream =>
      _lastPlayedController.stream;

  /// الحصول على Stream لنقرات الإشعارات
  Stream<bool> get notificationClickStream =>
      _notificationClickController.stream;

  /// إرسال حدث نقرة الإشعار
  void onNotificationClick() {
    if (_notificationClickController.hasListener) {
      _notificationClickController.add(true);
    } else {
      _pendingNotificationClick = true;
    }
  }

  /// استهلاك النقرة المنتظرة
  void consumePendingNotificationClick() {
    _pendingNotificationClick = false;
  }

  /// تنظيف الموارد
  void dispose() {
    unawaited(_audioPlayer.stop().catchError((_) {}));
    unawaited(_indexSubscription?.cancel());
    _currentSurah = null;
    _currentReciter = null;
    _currentRange = null;
    _rangeAyahMap = [];
  }

  // ------------------ Internal Helpers ------------------ //

  bool _isSameRangeAsCurrent(QuranRange range, String reciter) {
    final hasQuranMetadata = _getMetadataFromPlayer('surah') != null;
    return _currentRange?.key == range.key &&
        _currentReciter == reciter &&
        hasQuranMetadata;
  }

  /// يبني مصدر الصوت لكل آية مع بياناتها
  AudioSource _createAudioSourceForVerse({
    required int surahNumber,
    required int verseNumber,
    required String reciter,
  }) {
    final verseId = globalAyahNumber(surahNumber, verseNumber);
    final surahName = quran.getSurahNameArabic(surahNumber);

    return AudioSource.uri(
      Uri.parse(ayahAudioUrl(reciter, verseId)),
      tag: MediaItem(
        id: '$verseId',
        album: 'سورة $surahName',
        title: 'سورة $surahName - آية رقم: $verseNumber',
        artist: 'القارئ: ${getReciterName(reciter)}',
        extras: {'surah': surahNumber, 'reciter': reciter, 'service': 'quran'},
      ),
    );
  }

  Future<void> saveLastPlayed({
    required int surah,
    required int verse,
    String? reciter,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final activeReciter = reciter ?? prefs.getString('lastReciter') ?? _currentReciter ?? 'ar.alafasy';
    await prefs.setInt('lastSurah', surah);
    await prefs.setInt('lastVerse', verse);
    await prefs.setString('lastReciter', activeReciter);

    _lastPlayedController.add({
      'surah': surah,
      'verse': verse,
      'reciter': activeReciter,
    });
  }

  Future<Map<String, dynamic>?> getLastPlayed() async {
    final prefs = await SharedPreferences.getInstance();
    final surah = prefs.getInt('lastSurah');
    final verse = prefs.getInt('lastVerse');
    final reciter = prefs.getString('lastReciter') ?? _currentReciter ?? 'ar.alafasy';
    if (surah == null || verse == null) return null;

    return {'surah': surah, 'verse': verse, 'reciter': reciter};
  }
}
