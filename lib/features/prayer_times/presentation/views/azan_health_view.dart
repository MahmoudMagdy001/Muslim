import 'dart:async';

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:muslim/core/di/service_locator.dart';
import 'package:muslim/core/service/native_battery_service.dart';
import 'package:muslim/core/utils/extensions.dart';
import 'package:muslim/features/prayer_times/domain/services/azan_health_checker.dart';
import 'package:muslim/features/prayer_times/domain/services/prayer_scheduler.dart';
import 'package:muslim/features/prayer_times/presentation/bloc/prayer_times_bloc.dart';
import 'package:muslim/features/settings/data/services/settings_service.dart';

/// Diagnostic & onboarding screen ensuring Azan fires reliably without opening the app.
class AzanHealthView extends StatefulWidget {
  const AzanHealthView({super.key});

  @override
  State<AzanHealthView> createState() => _AzanHealthViewState();
}

class _AzanHealthViewState extends State<AzanHealthView>
    with WidgetsBindingObserver {
  final AzanHealthChecker _checker = AzanHealthChecker();
  AzanHealthReport? _report;
  bool _loading = true;
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refresh());
    unawaited(
      getIt<SettingsService>().setSeenAzanHealthOnboarding(seen: true),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refresh());
    }
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final report = await _checker.check();
    if (!mounted) return;
    setState(() {
      _report = report;
      _loading = false;
    });
  }

  Future<void> _handleAction(AzanHealthItem item) async {
    final settingsService = getIt<SettingsService>();
    final scheduler = getIt<PrayerScheduler>();

    switch (item.type) {
      case AzanHealthCheckType.notificationsAllowed:
        await AwesomeNotifications().requestPermissionToSendNotifications(
          openSettingsWhenDenied: true,
        );
      case AzanHealthCheckType.exactAlarms:
        await AwesomeNotifications().requestPermissionToSendNotifications(
          permissions: const [NotificationPermission.PreciseAlarms],
          openSettingsWhenDenied: true,
        );
      case AzanHealthCheckType.channelEnabled:
        final calc = await settingsService.getPrayerCalculationSettings();
        await AwesomeNotifications().showNotificationConfigPage(
          channelKey: calc.soundMode.channelKey,
        );
      case AzanHealthCheckType.batteryOptimization:
        await NativeBatteryService.requestIfNeeded();
      case AzanHealthCheckType.oemAutoStart:
        await NativeBatteryService.openAutoStartSettings();
      case AzanHealthCheckType.locationSaved:
        if (mounted) {
          final isArabic = Localizations.localeOf(context).languageCode == 'ar';
          await context.read<PrayerTimesBloc>().refreshPrayerTimes(
            isArabic: isArabic,
          );
        }
      case AzanHealthCheckType.scheduleHorizon:
        await scheduler.ensureScheduled(force: true);
    }

    await _refresh();
  }

  Future<void> _testAzan() async {
    if (_testing) return;
    setState(() => _testing = true);
    try {
      final calc = await getIt<SettingsService>()
          .getPrayerCalculationSettings();
      await getIt<AzanNotifier>().scheduleTestAzan(soundMode: calc.soundMode);
      if (mounted) {
        final isArabic = Localizations.localeOf(context).languageCode == 'ar';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isArabic
                  ? 'سيصدر أذان تجريبي خلال 10 ثوانٍ — يمكنك إغلاق التطبيق للتجربة'
                  : 'Test Azan scheduled in 10 seconds — you can close the app to verify',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final colors = context.colors;

    return Scaffold(
      appBar: AppBar(
        title: Text(isArabic ? 'فحص صحة الأذان' : 'Azan Health Check'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _refresh,
          ),
        ],
      ),
      body: _loading && _report == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.all(16.w),
              children: [
                _HeaderCard(report: _report!, isArabic: isArabic),
                SizedBox(height: 16.h),
                for (final item in _report!.items) ...[
                  _HealthItemTile(
                    item: item,
                    isArabic: isArabic,
                    onFix: () => _handleAction(item),
                  ),
                  SizedBox(height: 10.h),
                ],
                SizedBox(height: 12.h),
                ElevatedButton.icon(
                  onPressed: _testing ? null : _testAzan,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.primary,
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(vertical: 14.h),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14.r),
                    ),
                  ),
                  icon: const Icon(Icons.notifications_active_rounded),
                  label: Text(
                    isArabic
                        ? 'اختبر الأذان الآن (بعد 10 ثوانٍ)'
                        : 'Test Azan Now (in 10s)',
                  ),
                ),
              ],
            ),
    );
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.report, required this.isArabic});

  final AzanHealthReport report;
  final bool isArabic;

  @override
  Widget build(BuildContext context) {
    final healthy = report.isFullyHealthy;
    final bgColor = healthy
        ? Colors.green.withValues(alpha: 0.12)
        : Colors.orange.withValues(alpha: 0.14);
    final accent = healthy ? Colors.green.shade700 : Colors.orange.shade800;

    return Container(
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(
            healthy ? Icons.verified_rounded : Icons.warning_amber_rounded,
            color: accent,
            size: 32.r,
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  healthy
                      ? (isArabic
                            ? 'الأذان جاهز للعمل تلقائيًا'
                            : 'Azan is ready to run automatically')
                      : (isArabic
                            ? 'توجد إعدادات تحتاج إلى تفعيل'
                            : 'Some settings need attention'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 4.h),
                Text(
                  isArabic
                      ? 'اضبط العناصر أدناه مرة واحدة ليعمل الأذان يوميًا دون فتح التطبيق.'
                      : 'Configure these once so Azan fires daily without opening the app.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HealthItemTile extends StatelessWidget {
  const _HealthItemTile({
    required this.item,
    required this.isArabic,
    required this.onFix,
  });

  final AzanHealthItem item;
  final bool isArabic;
  final VoidCallback onFix;

  @override
  Widget build(BuildContext context) {
    final iconData = switch (item.status) {
      AzanHealthStatus.ok => Icons.check_circle_rounded,
      AzanHealthStatus.warning => Icons.warning_amber_rounded,
      AzanHealthStatus.critical => Icons.error_rounded,
    };
    final iconColor = switch (item.status) {
      AzanHealthStatus.ok => Colors.green,
      AzanHealthStatus.warning => Colors.orange,
      AzanHealthStatus.critical => Colors.red,
    };

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14.r)),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
        child: Row(
          children: [
            Icon(iconData, color: iconColor, size: 26.r),
            SizedBox(width: 12.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isArabic ? item.titleAr : item.titleEn,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: 2.h),
                  Text(
                    isArabic ? item.subtitleAr : item.subtitleEn,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            if (!item.isHealthy) ...[
              SizedBox(width: 8.w),
              TextButton(
                onPressed: onFix,
                child: Text(isArabic ? item.actionLabelAr : item.actionLabelEn),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
