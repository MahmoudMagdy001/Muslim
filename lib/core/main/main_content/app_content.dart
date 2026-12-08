import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:muslim/core/bootstrap/app_bootstrap.dart';
import 'package:muslim/core/di/service_locator.dart';
import 'package:muslim/core/service/navigation_service.dart';
import 'package:muslim/core/theme/app_theme.dart';
import 'package:muslim/core/utils/navigation_helper.dart';
import 'package:muslim/features/layout/presentation/views/layout_view.dart';
import 'package:muslim/features/quran/data/services/quran_service.dart';
import 'package:muslim/features/quran/presentation/views/quran_view.dart';
import 'package:muslim/features/settings/presentation/bloc/font_size/font_size_bloc.dart';
import 'package:muslim/features/settings/presentation/bloc/language/language_bloc.dart';
import 'package:muslim/features/settings/presentation/bloc/language/language_state.dart';
import 'package:muslim/features/settings/presentation/bloc/theme/theme_bloc.dart';

class AppContent extends StatefulWidget {
  const AppContent({
    required this.localizationsDelegates,
    required this.supportedLocales,
    super.key,
  });

  final Iterable<LocalizationsDelegate<dynamic>> localizationsDelegates;
  final Iterable<Locale> supportedLocales;

  @override
  State<AppContent> createState() => _AppContentState();
}

class _AppContentState extends State<AppContent> {
  StreamSubscription<bool>? _notificationClickSubscription;
  Timer? _idleBootstrapTimer;
  double? _cachedFontSize;
  ThemeData? _cachedLightTheme;
  ThemeData? _cachedDarkTheme;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _setupNotificationClickChannel();
      _listenToNotificationClick();
      _checkPendingNotificationClick();
      unawaited(_scheduleIdleBootstrap());
    });
  }

  Future<void> _scheduleIdleBootstrap() async {
    // Wait until Phase 2 (including OS permission dialogs) finishes completely
    // so idle tours/update dialogs never collide with GrantPermissionsActivity.
    await AppBootstrap.phase2Completed;
    if (!mounted) return;

    _idleBootstrapTimer?.cancel();
    _idleBootstrapTimer = Timer(const Duration(seconds: 2), () {
      final navContext = navigatorKey.currentContext;
      final isResumed =
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
      if (mounted && isResumed && navContext != null && navContext.mounted) {
        unawaited(AppBootstrap.runIdle(navContext));
      }
    });
  }

  @override
  void dispose() {
    _idleBootstrapTimer?.cancel();
    // ponytail: cancel subscription to avoid stream leak
    unawaited(_notificationClickSubscription?.cancel());
    super.dispose();
  }

  void _checkPendingNotificationClick() {
    final quranService = getIt<QuranService>();
    if (quranService.hasPendingNotificationClick) {
      quranService.consumePendingNotificationClick();
      _handleDeepLink();
    }
  }

  void _setupNotificationClickChannel() {
    debugPrint('NotificationNav: Setting up notification click channel');
    const channel = MethodChannel('com.mahmoud.muslim/notification_click');
    // ignore: cascade_invocations
    channel.setMethodCallHandler((call) async {
      debugPrint('NotificationNav: Received method call: ${call.method}');
      if (call.method == 'onNotificationClick') {
        getIt<QuranService>().onNotificationClick();
      }
    });
  }

  void _listenToNotificationClick() {
    _notificationClickSubscription =
        getIt<QuranService>().notificationClickStream.listen((clicked) {
      debugPrint('NotificationNav: notificationClickStream received: $clicked');
      if (clicked) {
        _handleDeepLink();
      }
    });
  }

  void _handleDeepLink() {
    debugPrint('NotificationNav: Handling deep link');
    final quranService = getIt<QuranService>();
    final activeEntry = quranService.currentAyahEntry;
    final surah = activeEntry?.surah ?? quranService.currentSurah;
    final reciter = quranService.currentReciter;
    final ayah = activeEntry?.ayah ?? 1;
    final activeRange = quranService.currentRange;

    debugPrint(
      'NotificationNav: Surah: $surah, Reciter: $reciter, Ayah: $ayah',
    );

    final navContext = navigatorKey.currentContext;
    if (surah != null && reciter != null && navContext != null) {
      debugPrint('NotificationNav: Navigating to QuranView');
      unawaited(
        navigateWithTransition<void>(
          navContext,
          QuranView(
            surahNumber: surah,
            reciter: reciter,
            currentAyah: ayah,
            range: activeRange,
          ),
          type: TransitionType.fade,
        ),
      );
    } else {
      debugPrint('NotificationNav: Surah or Reciter is NULL, cannot navigate');
    }
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<ThemeBloc, ThemeState>(
    builder: (context, themeState) => BlocBuilder<FontSizeBloc, FontSizeState>(
      builder: (context, fontSizeState) =>
          BlocBuilder<LanguageBloc, LanguageState>(
            builder: (context, languageState) => ScreenUtilInit(
              minTextAdapt: true,
              splitScreenMode: true,
              builder: (context, child) {
                final fontSize = fontSizeState.fontSize;
                if (_cachedFontSize != fontSize ||
                    _cachedLightTheme == null ||
                    _cachedDarkTheme == null) {
                  final themeFactory = AppThemeFactory(fontSize);
                  _cachedFontSize = fontSize;
                  _cachedLightTheme = themeFactory.lightTheme;
                  _cachedDarkTheme = themeFactory.darkTheme;
                }
                final lightTheme = _cachedLightTheme!;
                final darkTheme = _cachedDarkTheme!;

                return MaterialApp(
                  themeAnimationStyle: const AnimationStyle(
                    curve: Curves.easeIn,
                    duration: Duration(milliseconds: 500),
                    reverseCurve: Curves.easeOut,
                    reverseDuration: Duration(milliseconds: 500),
                  ),
                  debugShowCheckedModeBanner: false,
                  themeMode: themeState.themeMode,
                  theme: lightTheme,
                  darkTheme: darkTheme,
                  locale: languageState.locale,
                  localizationsDelegates: widget.localizationsDelegates,
                  supportedLocales: widget.supportedLocales,
                  navigatorKey: navigatorKey,
                  home: const LayoutView(),
                );
              },
            ),
          ),
    ),
  );
}
