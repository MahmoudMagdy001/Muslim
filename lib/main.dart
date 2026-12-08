import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:muslim/core/bootstrap/app_bootstrap.dart';
import 'package:muslim/core/di/service_locator.dart';
import 'package:muslim/core/main/main_content/app_content.dart';
import 'package:muslim/features/prayer_times/presentation/bloc/prayer_times_bloc.dart';
import 'package:muslim/features/quran/presentation/bloc/bookmarks/bookmarks_bloc.dart';
import 'package:muslim/features/settings/presentation/bloc/font_size/font_size_bloc.dart';
import 'package:muslim/features/settings/presentation/bloc/language/language_bloc.dart';
import 'package:muslim/features/settings/presentation/bloc/reciter/reciter_bloc.dart';
import 'package:muslim/features/settings/presentation/bloc/theme/theme_bloc.dart';
import 'package:muslim/l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // === Phase 0: Critical only — completes before first frame ===
  final critical = await AppBootstrap.runCritical();

  // === Phase 1: runApp — Blocs already start in their persisted state ===
  runApp(
    MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) =>
              getIt<PrayerTimesBloc>()
                ..locationGranted = critical.locationGranted,
        ),
        BlocProvider(create: (_) => getIt<FontSizeBloc>()),
        BlocProvider(create: (_) => getIt<ThemeBloc>()),
        BlocProvider(create: (_) => getIt<LanguageBloc>()),
        BlocProvider(create: (_) => getIt<ReciterBloc>()),
        BlocProvider(create: (_) => getIt<BookmarksBloc>()),
      ],
      child: const AppContent(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );

  // === Phase 2: Non-blocking services — after first frame renders ===
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(AppBootstrap.runPostFrame(critical: critical));
  });
}
