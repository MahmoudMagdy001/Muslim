import 'package:adhan/adhan.dart' as adhan;
import 'package:flutter/foundation.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_type.dart';
import 'package:muslim/features/prayer_times/presentation/helper/notification_constants.dart';

enum CalculationMethodType {
  egyptian('egyptian', 'الهيئة المصرية العامة للمساحة', 'Egyptian General Authority'),
  ummAlQura('umm_al_qura', 'أم القرى (مكة المكرمة)', 'Umm Al-Qura (Makkah)'),
  muslimWorldLeague('mwl', 'رابطة العالم الإسلامي', 'Muslim World League'),
  karachi('karachi', 'جامعة العلوم الإسلامية بكراتشي', 'University of Islamic Sciences, Karachi'),
  northAmerica('isna', 'أمريكا الشمالية (ISNA)', 'ISNA (North America)'),
  dubai('dubai', 'دبي', 'Dubai'),
  kuwait('kuwait', 'الكويت', 'Kuwait'),
  qatar('qatar', 'قطر', 'Qatar'),
  singapore('singapore', 'سنغافورة', 'Singapore'),
  turkey('turkey', 'تركيا (ديانت)', 'Turkey (Diyanet)'),
  tehran('tehran', 'طهران', 'Tehran');

  const CalculationMethodType(this.id, this.arabicName, this.englishName);

  final String id;
  final String arabicName;
  final String englishName;

  String displayName({required bool isArabic}) => isArabic ? arabicName : englishName;

  adhan.CalculationMethod toAdhan() => switch (this) {
    CalculationMethodType.egyptian => adhan.CalculationMethod.egyptian,
    CalculationMethodType.ummAlQura => adhan.CalculationMethod.umm_al_qura,
    CalculationMethodType.muslimWorldLeague => adhan.CalculationMethod.muslim_world_league,
    CalculationMethodType.karachi => adhan.CalculationMethod.karachi,
    CalculationMethodType.northAmerica => adhan.CalculationMethod.north_america,
    CalculationMethodType.dubai => adhan.CalculationMethod.dubai,
    CalculationMethodType.kuwait => adhan.CalculationMethod.kuwait,
    CalculationMethodType.qatar => adhan.CalculationMethod.qatar,
    CalculationMethodType.singapore => adhan.CalculationMethod.singapore,
    CalculationMethodType.turkey => adhan.CalculationMethod.turkey,
    CalculationMethodType.tehran => adhan.CalculationMethod.tehran,
  };

  static CalculationMethodType fromId(String? id) {
    if (id == null) return CalculationMethodType.egyptian;
    for (final value in values) {
      if (value.id == id) return value;
    }
    return CalculationMethodType.egyptian;
  }

  /// Suggests a sensible default method based on ISO country code.
  static CalculationMethodType suggestForCountryCode(String? isoCountryCode) {
    final code = isoCountryCode?.toUpperCase();
    return switch (code) {
      'EG' || 'SD' || 'LY' || 'SY' || 'LB' || 'PS' || 'JO' || 'IQ' =>
        CalculationMethodType.egyptian,
      'SA' || 'YE' || 'OM' || 'BH' => CalculationMethodType.ummAlQura,
      'AE' => CalculationMethodType.dubai,
      'KW' => CalculationMethodType.kuwait,
      'QA' => CalculationMethodType.qatar,
      'TR' => CalculationMethodType.turkey,
      'PK' || 'IN' || 'BD' || 'AF' => CalculationMethodType.karachi,
      'US' || 'CA' => CalculationMethodType.northAmerica,
      'SG' || 'MY' || 'ID' || 'BN' => CalculationMethodType.singapore,
      'IR' => CalculationMethodType.tehran,
      _ => CalculationMethodType.muslimWorldLeague,
    };
  }
}

enum MadhabType {
  shafi('shafi', 'الشافعي (والجمهور)', 'Shafi / Standard'),
  hanafi('hanafi', 'الحنفي', 'Hanafi');

  const MadhabType(this.id, this.arabicName, this.englishName);

  final String id;
  final String arabicName;
  final String englishName;

  String displayName({required bool isArabic}) => isArabic ? arabicName : englishName;

  adhan.Madhab toAdhan() => switch (this) {
    MadhabType.shafi => adhan.Madhab.shafi,
    MadhabType.hanafi => adhan.Madhab.hanafi,
  };

  static MadhabType fromId(String? id) =>
      id == MadhabType.hanafi.id ? MadhabType.hanafi : MadhabType.shafi;
}

enum HighLatitudeRuleType {
  middleOfTheNight('middle', 'منتصف الليل', 'Middle of the Night'),
  seventhOfTheNight('seventh', 'سُبع الليل', 'Seventh of the Night'),
  twilightAngle('twilight', 'زاوية الشفق', 'Twilight Angle');

  const HighLatitudeRuleType(this.id, this.arabicName, this.englishName);

  final String id;
  final String arabicName;
  final String englishName;

  adhan.HighLatitudeRule toAdhan() => switch (this) {
    HighLatitudeRuleType.middleOfTheNight =>
      adhan.HighLatitudeRule.middle_of_the_night,
    HighLatitudeRuleType.seventhOfTheNight =>
      adhan.HighLatitudeRule.seventh_of_the_night,
    HighLatitudeRuleType.twilightAngle => adhan.HighLatitudeRule.twilight_angle,
  };

  static HighLatitudeRuleType fromId(String? id) {
    for (final value in values) {
      if (value.id == id) return value;
    }
    return HighLatitudeRuleType.middleOfTheNight;
  }
}

enum AzanSoundMode {
  fullAzan('full', 'أذان كامل', 'Full Azan'),
  shortAlert('short', 'تنبيه قصير', 'Short Alert'),
  silent('silent', 'صامت (إشعار فقط)', 'Silent (Notification Only)');

  const AzanSoundMode(this.id, this.arabicName, this.englishName);

  final String id;
  final String arabicName;
  final String englishName;

  String displayName({required bool isArabic}) => isArabic ? arabicName : englishName;

  String get channelKey => switch (this) {
    AzanSoundMode.fullAzan => NotificationConstants.prayerAzanFullChannelKey,
    AzanSoundMode.shortAlert => NotificationConstants.prayerAzanShortChannelKey,
    AzanSoundMode.silent => NotificationConstants.prayerSilentChannelKey,
  };

  static AzanSoundMode fromId(String? id) {
    for (final value in values) {
      if (value.id == id) return value;
    }
    return AzanSoundMode.fullAzan;
  }
}

@immutable
class PrayerCalculationSettings {
  const PrayerCalculationSettings({
    this.method = CalculationMethodType.egyptian,
    this.madhab = MadhabType.shafi,
    this.highLatitudeRule = HighLatitudeRuleType.middleOfTheNight,
    this.minuteAdjustments = const {},
    this.soundMode = AzanSoundMode.fullAzan,
    this.fullScreenIntent = false,
  });

  final CalculationMethodType method;
  final MadhabType madhab;
  final HighLatitudeRuleType highLatitudeRule;
  final Map<PrayerType, int> minuteAdjustments;
  final AzanSoundMode soundMode;
  final bool fullScreenIntent;

  int adjustmentFor(PrayerType prayer) => minuteAdjustments[prayer] ?? 0;

  adhan.PrayerAdjustments toAdhanAdjustments() => adhan.PrayerAdjustments(
    fajr: adjustmentFor(PrayerType.fajr),
    sunrise: adjustmentFor(PrayerType.sunrise),
    dhuhr: adjustmentFor(PrayerType.dhuhr),
    asr: adjustmentFor(PrayerType.asr),
    maghrib: adjustmentFor(PrayerType.maghrib),
    isha: adjustmentFor(PrayerType.isha),
  );

  PrayerCalculationSettings copyWith({
    CalculationMethodType? method,
    MadhabType? madhab,
    HighLatitudeRuleType? highLatitudeRule,
    Map<PrayerType, int>? minuteAdjustments,
    AzanSoundMode? soundMode,
    bool? fullScreenIntent,
  }) => PrayerCalculationSettings(
    method: method ?? this.method,
    madhab: madhab ?? this.madhab,
    highLatitudeRule: highLatitudeRule ?? this.highLatitudeRule,
    minuteAdjustments: minuteAdjustments ?? this.minuteAdjustments,
    soundMode: soundMode ?? this.soundMode,
    fullScreenIntent: fullScreenIntent ?? this.fullScreenIntent,
  );

  String get signature {
    final adjParts = PrayerType.values
        .map((p) => '${p.id}:${adjustmentFor(p)}')
        .join(',');
    return '${method.id}|${madhab.id}|${highLatitudeRule.id}|${soundMode.id}|$fullScreenIntent|$adjParts';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PrayerCalculationSettings &&
          runtimeType == other.runtimeType &&
          signature == other.signature;

  @override
  int get hashCode => signature.hashCode;
}
