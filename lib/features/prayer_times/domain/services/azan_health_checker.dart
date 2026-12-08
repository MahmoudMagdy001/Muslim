import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:muslim/core/service/native_battery_service.dart';
import 'package:muslim/features/prayer_times/data/datasources/prayer_notification_local_data_source.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_calculation_settings.dart';
import 'package:muslim/features/prayer_times/domain/services/prayer_scheduler.dart';
import 'package:muslim/features/settings/data/services/settings_service.dart';

enum AzanHealthCheckType {
  notificationsAllowed,
  exactAlarms,
  channelEnabled,
  batteryOptimization,
  oemAutoStart,
  locationSaved,
  scheduleHorizon,
}

enum AzanHealthStatus { ok, warning, critical }

class AzanHealthItem {
  const AzanHealthItem({
    required this.type,
    required this.status,
    required this.titleAr,
    required this.titleEn,
    required this.subtitleAr,
    required this.subtitleEn,
    required this.actionLabelAr,
    required this.actionLabelEn,
    this.isOptional = false,
  });

  final AzanHealthCheckType type;
  final AzanHealthStatus status;
  final String titleAr;
  final String titleEn;
  final String subtitleAr;
  final String subtitleEn;
  final String actionLabelAr;
  final String actionLabelEn;
  final bool isOptional;

  bool get isHealthy => status == AzanHealthStatus.ok;
}

class AzanHealthReport {
  const AzanHealthReport({
    required this.items,
    required this.scheduledUntil,
    required this.scheduledCount,
    required this.manufacturer,
  });

  final List<AzanHealthItem> items;
  final DateTime? scheduledUntil;
  final int scheduledCount;
  final String manufacturer;

  bool get hasCriticalIssues =>
      items.any((i) => i.status == AzanHealthStatus.critical);

  bool get isFullyHealthy =>
      items.where((i) => !i.isOptional).every((i) => i.isHealthy);
}

/// Diagnoses everything required for azan notifications to fire reliably
/// without the user opening the app.
class AzanHealthChecker {
  AzanHealthChecker({
    SettingsService? settingsService,
    PrayerLocationProvider? locationProvider,
  }) : _settingsService = settingsService ?? SettingsService(),
       _locationProvider =
           locationProvider ?? const SharedPrefsPrayerLocationProvider();

  final SettingsService _settingsService;
  final PrayerLocationProvider _locationProvider;

  static const _aggressiveOems = [
    'xiaomi',
    'redmi',
    'poco',
    'oppo',
    'realme',
    'vivo',
    'iqoo',
    'huawei',
    'honor',
    'oneplus',
    'tecno',
    'infinix',
  ];

  Future<AzanHealthReport> check() async {
    final items = <AzanHealthItem>[];
    final calcSettings = await _settingsService.getPrayerCalculationSettings();
    final activeChannelKey = calcSettings.soundMode.channelKey;

    // 1. Notifications allowed
    final notificationsAllowed = await AwesomeNotifications()
        .isNotificationAllowed();
    items.add(
      AzanHealthItem(
        type: AzanHealthCheckType.notificationsAllowed,
        status: notificationsAllowed
            ? AzanHealthStatus.ok
            : AzanHealthStatus.critical,
        titleAr: 'إذن الإشعارات',
        titleEn: 'Notifications Permission',
        subtitleAr: notificationsAllowed
            ? 'الإشعارات مفعّلة للتطبيق'
            : 'يجب تفعيل الإشعارات ليظهر الأذان',
        subtitleEn: notificationsAllowed
            ? 'Notifications are enabled'
            : 'Enable notifications so Azan can fire',
        actionLabelAr: 'تفعيل',
        actionLabelEn: 'Enable',
      ),
    );

    // 2. Exact alarms (Android 12+ / 14+)
    var exactAlarmsAllowed = true;
    try {
      final allowedPerms = await AwesomeNotifications().checkPermissionList(
        permissions: const [NotificationPermission.PreciseAlarms],
      );
      exactAlarmsAllowed = allowedPerms.contains(
        NotificationPermission.PreciseAlarms,
      );
    } on Object catch (_) {}

    items.add(
      AzanHealthItem(
        type: AzanHealthCheckType.exactAlarms,
        status: exactAlarmsAllowed
            ? AzanHealthStatus.ok
            : AzanHealthStatus.critical,
        titleAr: 'المنبّهات الدقيقة',
        titleEn: 'Exact Alarms',
        subtitleAr: exactAlarmsAllowed
            ? 'التطبيق مسموح له بالتنبيه في الدقيقة المحددة'
            : 'بدون هذه الصلاحية قد يتأخر الأذان عدة دقائق',
        subtitleEn: exactAlarmsAllowed
            ? 'Azan will fire at the exact minute'
            : 'Without this, Azan may be delayed by minutes',
        actionLabelAr: 'سماح',
        actionLabelEn: 'Allow',
      ),
    );

    // 3. Active prayer channel enabled
    var channelOk = true;
    try {
      final requiredPerms = calcSettings.soundMode == AzanSoundMode.silent
          ? const [NotificationPermission.Alert]
          : const [NotificationPermission.Alert, NotificationPermission.Sound];
      final allowedChannel = await AwesomeNotifications().checkPermissionList(
        channelKey: activeChannelKey,
        permissions: requiredPerms,
      );
      channelOk = requiredPerms.every(allowedChannel.contains);
    } on Object catch (_) {}

    items.add(
      AzanHealthItem(
        type: AzanHealthCheckType.channelEnabled,
        status: channelOk ? AzanHealthStatus.ok : AzanHealthStatus.critical,
        titleAr: 'قناة صوت الأذان',
        titleEn: 'Azan Sound Channel',
        subtitleAr: channelOk
            ? 'قناة الأذان مفعّلة بالصوت'
            : 'تم كتم أو تعطيل قناة الأذان من إعدادات النظام',
        subtitleEn: channelOk
            ? 'Azan channel is active'
            : 'Azan channel is muted or disabled in system settings',
        actionLabelAr: 'فتح الإعدادات',
        actionLabelEn: 'Open Settings',
      ),
    );

    // 4. Battery optimization ignored
    final batteryIgnored = await NativeBatteryService.isIgnoring();
    items.add(
      AzanHealthItem(
        type: AzanHealthCheckType.batteryOptimization,
        status: batteryIgnored
            ? AzanHealthStatus.ok
            : AzanHealthStatus.warning,
        titleAr: 'استثناء تحسين البطارية',
        titleEn: 'Battery Optimization Exemption',
        subtitleAr: batteryIgnored
            ? 'التطبيق مستثنى من قيود البطارية للعمل في الخلفية'
            : 'مهم جدًا لتجديد مواقيت الأذان تلقائيًا كل يوم',
        subtitleEn: batteryIgnored
            ? 'Exempted from battery restrictions'
            : 'Important for automatic daily schedule renewal',
        actionLabelAr: 'استثناء',
        actionLabelEn: 'Exempt',
      ),
    );

    // 5. Cached location
    final coords = await _locationProvider.getCachedCoordinates();
    final hasLocation = coords != null;
    items.add(
      AzanHealthItem(
        type: AzanHealthCheckType.locationSaved,
        status: hasLocation ? AzanHealthStatus.ok : AzanHealthStatus.critical,
        titleAr: 'الموقع الجغرافي محفوظ',
        titleEn: 'Location Saved',
        subtitleAr: hasLocation
            ? 'تم حفظ إحداثياتك لحساب المواقيت أوفلاين'
            : 'لم يتم حفظ الموقع بعد — حدّد موقعك لجدولة الأذان',
        subtitleEn: hasLocation
            ? 'Coordinates saved for offline calculation'
            : 'Save your location to schedule Azan',
        actionLabelAr: 'تحديث الموقع',
        actionLabelEn: 'Update Location',
      ),
    );

    // 6. Schedule horizon
    final scheduledUntil = await _settingsService.getScheduledUntil();
    final scheduledCount = await _settingsService.getScheduledCount();
    final now = DateTime.now();
    final horizonOk =
        scheduledUntil != null &&
        scheduledCount > 0 &&
        scheduledUntil.isAfter(now.add(const Duration(days: 2)));

    final untilStr = scheduledUntil != null
        ? '${scheduledUntil.year}-${scheduledUntil.month.toString().padLeft(2, '0')}-${scheduledUntil.day.toString().padLeft(2, '0')}'
        : '';
    items.add(
      AzanHealthItem(
        type: AzanHealthCheckType.scheduleHorizon,
        status: horizonOk ? AzanHealthStatus.ok : AzanHealthStatus.critical,
        titleAr: 'جدول الأذان (14 يومًا)',
        titleEn: 'Azan Schedule (14 Days)',
        subtitleAr: horizonOk
            ? 'مجدول $scheduledCount أذان حتى $untilStr'
            : 'جدول الأذان يحتاج إلى تحديث الآن',
        subtitleEn: horizonOk
            ? '$scheduledCount azans scheduled until $untilStr'
            : 'Azan schedule needs renewal now',
        actionLabelAr: 'جدولة الآن',
        actionLabelEn: 'Schedule Now',
      ),
    );

    // 7. OEM Autostart guidance (shown on aggressive OEMs)
    final manufacturer = await NativeBatteryService.getManufacturer();
    final lowerMfg = manufacturer.toLowerCase();
    final isAggressiveOem = _aggressiveOems.any(lowerMfg.contains);
    if (isAggressiveOem) {
      items.add(
        AzanHealthItem(
          type: AzanHealthCheckType.oemAutoStart,
          status: AzanHealthStatus.warning,
          titleAr: 'التشغيل التلقائي ($manufacturer)',
          titleEn: 'Auto-Start ($manufacturer)',
          subtitleAr:
              'أجهزة $manufacturer توقف التطبيقات في الخلفية — فعّل التشغيل التلقائي لضمان استمرار الأذان',
          subtitleEn:
              '$manufacturer devices restrict background apps — enable Auto-Start for reliable Azan',
          actionLabelAr: 'فتح الإعدادات',
          actionLabelEn: 'Open Settings',
          isOptional: true,
        ),
      );
    }

    return AzanHealthReport(
      items: items,
      scheduledUntil: scheduledUntil,
      scheduledCount: scheduledCount,
      manufacturer: manufacturer,
    );
  }
}
