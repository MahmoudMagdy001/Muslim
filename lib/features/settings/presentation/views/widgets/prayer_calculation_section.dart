import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:muslim/core/di/service_locator.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_calculation_settings.dart';
import 'package:muslim/features/prayer_times/domain/entities/prayer_type.dart';
import 'package:muslim/features/prayer_times/domain/services/prayer_scheduler.dart';
import 'package:muslim/features/prayer_times/presentation/bloc/prayer_times_bloc.dart';
import 'package:muslim/features/prayer_times/presentation/views/azan_health_view.dart';
import 'package:muslim/features/settings/data/services/settings_service.dart';

/// Settings section for Azan sound mode, calculation method, madhab,
/// manual minute adjustments, and Azan Health diagnostics.
class PrayerCalculationSection extends StatefulWidget {
  const PrayerCalculationSection({
    required this.theme,
    this.showAdvancedOptions = false,
    super.key,
  });

  final ThemeData theme;
  final bool showAdvancedOptions;

  @override
  State<PrayerCalculationSection> createState() =>
      _PrayerCalculationSectionState();
}

class _PrayerCalculationSectionState extends State<PrayerCalculationSection> {
  final SettingsService _settingsService = getIt<SettingsService>();
  PrayerCalculationSettings _settings = const PrayerCalculationSettings();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final loaded = await _settingsService.getPrayerCalculationSettings();
    if (mounted) {
      setState(() => _settings = loaded);
    }
  }

  Future<void> _saveAndReschedule(PrayerCalculationSettings updated) async {
    setState(() => _settings = updated);
    await _settingsService.savePrayerCalculationSettings(updated);
    await getIt<PrayerScheduler>().ensureScheduled(force: true);
    if (mounted) {
      final isArabic = Localizations.localeOf(context).languageCode == 'ar';
      await context.read<PrayerTimesBloc>().fetchPrayerTimes(
        isArabic: isArabic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';

    return Column(
      children: [
        // Azan Health Check shortcut
        ListTile(
          leading: const Icon(Icons.verified_user_rounded),
          title: Text(isArabic ? 'فحص صحة الأذان' : 'Azan Health Check'),
          subtitle: Text(
            isArabic
                ? 'التأكد من الصلاحيات وجدول الـ 14 يومًا'
                : 'Verify permissions & 14-day schedule',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(builder: (_) => const AzanHealthView()),
          ),
        ),
        if (widget.showAdvancedOptions) ...[
          const Divider(height: 1),

          // Azan Sound Mode
          ListTile(
            leading: const Icon(Icons.volume_up_rounded),
            title: Text(isArabic ? 'صوت الأذان' : 'Azan Sound'),
            subtitle: Text(_settings.soundMode.displayName(isArabic: isArabic)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _showSoundModeDialog(context, isArabic),
          ),
          const Divider(height: 1),

          // Calculation Method
          ListTile(
            leading: const Icon(Icons.calculate_rounded),
            title: Text(isArabic ? 'طريقة الحساب' : 'Calculation Method'),
            subtitle: Text(_settings.method.displayName(isArabic: isArabic)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _showMethodDialog(context, isArabic),
          ),
          const Divider(height: 1),

          // Madhab (Asr)
          ListTile(
            leading: const Icon(Icons.mosque_rounded),
            title: Text(isArabic ? 'المذهب (لحساب العصر)' : 'Madhab (Asr)'),
            subtitle: Text(_settings.madhab.displayName(isArabic: isArabic)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _showMadhabDialog(context, isArabic),
          ),
          const Divider(height: 1),

          // Manual minute adjustments
          ListTile(
            leading: const Icon(Icons.tune_rounded),
            title: Text(
              isArabic ? 'تعديل المواقيت بالدقائق' : 'Manual Time Adjustments',
            ),
            subtitle: Text(
              isArabic ? 'تقديم أو تأخير كل صلاة (±30 دقيقة)' : 'Adjust each prayer (±30 min)',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _showAdjustmentsSheet(context, isArabic),
          ),
        ],
      ],
    );
  }

  Future<void> _showSoundModeDialog(BuildContext context, bool isArabic) async {
    final picked = await showDialog<AzanSoundMode>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(isArabic ? 'اختر صوت الأذان' : 'Choose Azan Sound'),
        children: [
          for (final mode in AzanSoundMode.values)
            ListTile(
              leading: Icon(
                mode == _settings.soundMode
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
              ),
              title: Text(mode.displayName(isArabic: isArabic)),
              onTap: () => Navigator.of(ctx).pop(mode),
            ),
        ],
      ),
    );
    if (picked != null && picked != _settings.soundMode) {
      await _saveAndReschedule(_settings.copyWith(soundMode: picked));
    }
  }

  Future<void> _showMethodDialog(BuildContext context, bool isArabic) async {
    final picked = await showDialog<CalculationMethodType>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(isArabic ? 'طريقة حساب المواقيت' : 'Calculation Method'),
        children: [
          for (final method in CalculationMethodType.values)
            ListTile(
              leading: Icon(
                method == _settings.method
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
              ),
              title: Text(method.displayName(isArabic: isArabic)),
              onTap: () => Navigator.of(ctx).pop(method),
            ),
        ],
      ),
    );
    if (picked != null && picked != _settings.method) {
      await _saveAndReschedule(_settings.copyWith(method: picked));
    }
  }

  Future<void> _showMadhabDialog(BuildContext context, bool isArabic) async {
    final picked = await showDialog<MadhabType>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(isArabic ? 'المذهب الفقهي للعصر' : 'Asr Juristic Method'),
        children: [
          for (final madhab in MadhabType.values)
            ListTile(
              leading: Icon(
                madhab == _settings.madhab
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
              ),
              title: Text(madhab.displayName(isArabic: isArabic)),
              onTap: () => Navigator.of(ctx).pop(madhab),
            ),
        ],
      ),
    );
    if (picked != null && picked != _settings.madhab) {
      await _saveAndReschedule(_settings.copyWith(madhab: picked));
    }
  }

  Future<void> _showAdjustmentsSheet(
    BuildContext context,
    bool isArabic,
  ) async {
    final draft = Map<PrayerType, int>.from(_settings.minuteAdjustments);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isArabic
                      ? 'تعديل المواقيت بالدقائق'
                      : 'Manual Minute Adjustments',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                for (final prayer in PrayerScheduler.azanPrayers)
                  Row(
                    children: [
                      Expanded(
                        child: Text(prayer.displayName(isArabic: isArabic)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () {
                          final v = (draft[prayer] ?? 0) - 1;
                          if (v >= -30) {
                            setSheetState(() => draft[prayer] = v);
                          }
                        },
                      ),
                      SizedBox(
                        width: 48,
                        child: Text(
                          '${(draft[prayer] ?? 0) > 0 ? '+' : ''}${draft[prayer] ?? 0}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed: () {
                          final v = (draft[prayer] ?? 0) + 1;
                          if (v <= 30) {
                            setSheetState(() => draft[prayer] = v);
                          }
                        },
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: Text(isArabic ? 'حفظ وإعادة الجدولة' : 'Save & Reschedule'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (saved ?? false) {
      await _saveAndReschedule(_settings.copyWith(minuteAdjustments: draft));
    }
  }
}
