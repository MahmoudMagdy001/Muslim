import 'dart:async';
import 'dart:ui';

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:muslim/core/bootstrap/startup_prompt_coordinator.dart';
import 'package:muslim/core/di/service_locator.dart';
import 'package:muslim/core/main/main_content/app_initializer.dart';
import 'package:muslim/core/service/in_app_rate.dart';
import 'package:muslim/core/service/in_app_update.dart';
import 'package:muslim/core/service/navigation_service.dart';
import 'package:muslim/core/service/periodic_reminder_channel_factory.dart';
import 'package:muslim/core/service/permissions_sevice.dart';
import 'package:muslim/core/utils/app_logger.dart';
import 'package:muslim/features/prayer_times/domain/repositories/prayer_times_repository.dart';
import 'package:muslim/features/prayer_times/domain/services/prayer_scheduler.dart';
import 'package:muslim/features/prayer_times/presentation/bloc/prayer_times_bloc.dart';
import 'package:muslim/features/prayer_times/presentation/helper/notification_channel_factory.dart';
import 'package:muslim/features/prayer_times/presentation/helper/notification_constants.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Output of Phase 0 critical bootstrap required to launch the root widget.
class BootstrapResult {
  const BootstrapResult({
    required this.prefs,
    required this.locationGranted,
  });

  final SharedPreferences prefs;
  final bool locationGranted;
}

/// Centralized 3-Phase App Initialization Orchestrator.
///
/// - **Phase 0 (`runCritical`)**: Minimal work before `runApp` (error handlers,
///   `SharedPreferences`, pre-seeded DI, notification channels).
/// - **Phase 2 (`runPostFrame`)**: Non-blocking services after first frame
///   (edge-to-edge UI, WorkManager, audio background, quiet permissions, azan scheduling).
/// - **Phase 3 (`runIdle`)**: Single-modal-per-session idle prompts via
///   [StartupPromptCoordinator] (Home Tour -> Update -> Silent Review).
abstract final class AppBootstrap {
  static const double defaultFontSize = 18.0;
  static const String defaultReciter = 'ar.alafasy';
  static const String defaultLanguageCode = 'ar';
  static const String _firstLaunchPermsKey = 'first_launch_permissions_requested';

  static bool _errorHandlersInstalled = false;
  static final Completer<void> _phase2Completer = Completer<void>();

  /// Completes once Phase 2 (including startup permission prompts) finishes.
  static Future<void> get phase2Completed => _phase2Completer.future;

  // ── Pure persisted-state readers (used by DI to pre-seed Blocs on Frame 0) ──

  static Locale readLocale(SharedPreferences prefs) {
    final langCode = prefs.getString('appLanguage');
    if (langCode == null || langCode.isEmpty) {
      return const Locale(defaultLanguageCode);
    }
    return Locale(langCode);
  }

  static ThemeMode readThemeMode(SharedPreferences prefs) {
    final themeText = prefs.getString('themeMode');
    if (themeText?.contains('dark') ?? false) {
      return ThemeMode.dark;
    }
    if (themeText?.contains('light') ?? false) {
      return ThemeMode.light;
    }
    return ThemeMode.system;
  }

  static double readFontSize(SharedPreferences prefs) =>
      prefs.getDouble('fontSize') ?? defaultFontSize;

  static String readReciter(SharedPreferences prefs) =>
      prefs.getString('selected_reciter') ?? defaultReciter;

  // ── Phase 0: Critical Bootstrap (before runApp) ───────────────────────────

  static void installGlobalErrorHandlers() {
    if (_errorHandlersInstalled) return;
    _errorHandlersInstalled = true;

    FlutterError.onError = (details) {
      logError('FlutterError', details.exception, details.stack);
      FlutterError.presentError(details);
    };

    PlatformDispatcher.instance.onError = (error, stack) {
      logError('Uncaught platform error', error, stack);
      return true;
    };
  }

  static Future<BootstrapResult> runCritical() async {
    final sw = Stopwatch()..start();
    installGlobalErrorHandlers();

    final (prefs, locationGranted, _) = await (
      SharedPreferences.getInstance(),
      isLocationPermissionGranted(),
      _initializeNotificationChannels(),
    ).wait;

    await setupServiceLocator(prefs);

    sw.stop();
    if (kDebugMode) {
      logInfo('⚡ AppBootstrap Phase 0 (critical) completed in ${sw.elapsedMilliseconds}ms');
    }

    return BootstrapResult(
      prefs: prefs,
      locationGranted: locationGranted,
    );
  }

  static Future<void> _initializeNotificationChannels() async {
    try {
      await AwesomeNotifications().initialize(
        NotificationConstants.notificationIcon,
        [
          NotificationChannel(
            channelKey: NotificationConstants.quranChannelKey,
            channelName: NotificationConstants.quranChannelName,
            channelDescription: NotificationConstants.quranChannelDescription,
            defaultColor: NotificationConstants.quranChannelColor,
            ledColor: NotificationConstants.ledColor,
            importance: NotificationImportance.High,
            channelShowBadge: true,
            icon: NotificationConstants.notificationIcon,
          ),
          ...createPrayerChannels(),
          createPeriodicReminderChannel(),
        ],
      );
      unawaited(removeLegacyPrayerChannel());
    } on Object catch (e) {
      logError('Error initializing notification channels', e);
    }
  }

  // ── Phase 2: Post-Frame Services (non-blocking) ───────────────────────────

  static Future<void> runPostFrame({required BootstrapResult critical}) async {
    final sw = Stopwatch()..start();
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

      // Start background tasks (WorkManager, AudioBackground, InternetStateManager)
      // alongside startup permission requests (all permissions on very first launch).
      final isFirstLaunch = !(critical.prefs.getBool(_firstLaunchPermsKey) ?? false);
      if (isFirstLaunch) {
        await critical.prefs.setBool(_firstLaunchPermsKey, true);
      }

      final initializer = AppInitializer(critical.prefs);
      final (_, perms) = await (
        initializer.initialize(),
        requestStartupPermissions(isFirstLaunch: isFirstLaunch),
      ).wait;

      // Schedule Quran reminders AFTER notification permission has resolved
      if (perms.notificationsGranted) {
        unawaited(initializer.scheduleQuranReminders());
      }

      final prayerBloc = getIt<PrayerTimesBloc>();
      if (perms.locationGranted && !critical.locationGranted) {
        prayerBloc.locationGranted = true;
        final navContext = navigatorKey.currentContext;
        final isArabic = navContext != null && navContext.mounted
            ? Localizations.localeOf(navContext).languageCode == 'ar'
            : readLocale(critical.prefs).languageCode == 'ar';
        unawaited(prayerBloc.refreshPrayerTimes(isArabic: isArabic));
      } else if (perms.notificationsGranted) {
        // Only schedule directly if cached coordinates already exist;
        // otherwise PrayerTimesBloc schedules as soon as GPS resolves.
        final cached = await getIt<PrayerTimesRepository>()
            .getCachedCoordinates();
        if (cached != null) {
          await getIt<PrayerScheduler>().ensureScheduled();
        }
      }
    } on Object catch (e, s) {
      logError('AppBootstrap Phase 2 error', e, s);
    } finally {
      if (!_phase2Completer.isCompleted) {
        _phase2Completer.complete();
      }
      sw.stop();
      if (kDebugMode) {
        logInfo('⚡ AppBootstrap Phase 2 (post-frame) completed in ${sw.elapsedMilliseconds}ms');
      }
    }
  }

  // ── Phase 3: Idle Prompts (at most 1 modal/tour per session) ──────────────

  static Future<void> runIdle(BuildContext context) async {
    if (!context.mounted) return;

    await StartupPromptCoordinator.instance.run(
      onSessionStarted: RateAppHelper.recordLaunchOnly,
      tryShowHomeTour: () async => false,
      tryShowUpdate: () async {
        if (!context.mounted) return false;
        return AppUpdateService.checkForUpdate(context);
      },
      tryShowReview: () async {
        if (!context.mounted) return false;
        return RateAppHelper.tryRequestReviewIfEligible(context);
      },
    );
  }
}
