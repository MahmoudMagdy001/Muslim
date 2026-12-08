import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:get_it/get_it.dart';
import 'package:muslim/core/utils/navigation_helper.dart';
import 'package:muslim/features/quran/data/services/quran_service.dart';
import 'package:muslim/features/quran/domain/entities/quran_range.dart';
import 'package:muslim/features/quran/presentation/bloc/last_played/last_played_bloc.dart';
import 'package:muslim/features/quran/presentation/views/quran_view.dart';
import 'package:muslim/features/surahs_list/data/models/quran_view_type.dart';
import 'package:muslim/features/surahs_list/presentation/bloc/surahs_list_bloc.dart';
import 'package:muslim/features/surahs_list/presentation/bloc/surahs_list_state.dart';
import 'package:muslim/features/surahs_list/presentation/views/widgets/surahs_list_tab/hizb_list_view.dart';
import 'package:muslim/features/surahs_list/presentation/views/widgets/surahs_list_tab/juz_list_view.dart';
import 'package:muslim/features/surahs_list/presentation/views/widgets/surahs_list_tab/last_played_section.dart';
import 'package:muslim/features/surahs_list/presentation/views/widgets/surahs_list_tab/seach_result_count.dart';
import 'package:muslim/features/surahs_list/presentation/views/widgets/surahs_list_tab/search_result_list.dart';
import 'package:muslim/features/surahs_list/presentation/views/widgets/surahs_list_tab/search_section.dart';
import 'package:muslim/features/surahs_list/presentation/views/widgets/surahs_list_tab/surah_list.dart';
import 'package:muslim/l10n/app_localizations.dart';

class SurahListTab extends StatefulWidget {
  const SurahListTab({
    required this.selectedReciter,
    required this.localizations,
    this.forceViewType,
    super.key,
  });

  final String selectedReciter;
  final AppLocalizations localizations;
  final QuranViewType? forceViewType;

  @override
  State<SurahListTab> createState() => _SurahListTabState();
}

class _SurahListTabState extends State<SurahListTab> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  final ValueNotifier<bool> exactSearchNotifier = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    exactSearchNotifier.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    unawaited(
      context.read<SurahListBloc>().searchInQuran(
            value,
            partial: !exactSearchNotifier.value,
          ),
    );
  }

  void _toggleExactSearch() {
    exactSearchNotifier.value = !exactSearchNotifier.value;
    _onSearchChanged(_searchController.text);
  }

  void _clearSearch() {
    _searchController.clear();
    _onSearchChanged('');
  }

  Future<void> _navigateTo({
    required int surah,
    required int ayah,
    QuranRange? range,
  }) async {
    final effectiveRange = range ?? QuranRange.surah(surah);
    final quranService = GetIt.instance<QuranService>();
    var targetSurah = surah;
    var targetAyah = ayah;

    // Smart Resume: If reopening the exact same range & reciter from its start,
    // resume at the currently playing ayah within that range.
    final isOpeningFromStart =
        surah == effectiveRange.startSurah && ayah == effectiveRange.startAyah;
    if (isOpeningFromStart &&
        quranService.currentRangeKey == effectiveRange.key &&
        quranService.currentReciter == widget.selectedReciter) {
      final activeEntry = quranService.currentAyahEntry;
      if (activeEntry != null &&
          effectiveRange.contains(activeEntry.surah, activeEntry.ayah)) {
        targetSurah = activeEntry.surah;
        targetAyah = activeEntry.ayah;
      }
    }

    await navigateWithTransition<void>(
      type: TransitionType.fade,
      context,
      QuranView(
        surahNumber: targetSurah,
        reciter: widget.selectedReciter,
        currentAyah: targetAyah,
        range: effectiveRange,
      ),
    );
    if (mounted) {
      await context.read<LastPlayedBloc>().initialize();
    }
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: _scrollController,
    child: BlocBuilder<SurahListBloc, SurahsListState>(
      builder: (context, state) {
        final currentViewType = widget.forceViewType ?? state.currentViewType;
        return CustomScrollView(
          controller: _scrollController,
          slivers: [
            if (currentViewType == QuranViewType.surah) ...[
              LastPlayedSection(
                navigateToSurah: ({required surah, required ayah}) =>
                    _navigateTo(
                      surah: surah,
                      ayah: ayah,
                      range: QuranRange.surah(surah),
                    ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: exactSearchNotifier,
                builder: (context, exactSearch, child) => SearchSection(
                  controller: _searchController,
                  exactSearch: exactSearch,
                  onSearchChanged: _onSearchChanged,
                  toggleExactSearch: _toggleExactSearch,
                  clearSearch: _clearSearch,
                ),
              ),
              if (state.searchText.isNotEmpty)
                ResultsCount(
                  searchText: state.searchText,
                  resultsCount: state.searchResults.length,
                ),
              if (state.searchText.isNotEmpty)
                SearchResultsList(
                  searchResults: state.searchResults,
                  navigateToResult: ({required surah, required ayah}) =>
                      _navigateTo(
                        surah: surah,
                        ayah: ayah,
                        range: QuranRange.surah(surah),
                      ),
                )
              else
                SurahList(
                  surahs: state.filteredSurahs,
                  navigateToSurah: ({required surah, required ayah}) =>
                      _navigateTo(
                        surah: surah,
                        ayah: ayah,
                        range: QuranRange.surah(surah),
                      ),
                ),
            ] else if (currentViewType == QuranViewType.juz) ...[
              JuzListView(
                juzs: state.juzs,
                navigateToJuz: (juz) => _navigateTo(
                  surah: juz.startSurah,
                  ayah: juz.startAyah,
                  range: QuranRange.juz(juz),
                ),
              ),
            ] else if (currentViewType == QuranViewType.hizb) ...[
              HizbListView(
                hizbs: state.hizbs,
                navigateToHizb: (hizb) => _navigateTo(
                  surah: hizb.startSurah,
                  ayah: hizb.startAyah,
                  range: QuranRange.hizb(hizb),
                ),
              ),
            ],
          ],
        );
      },
    ),
  );
}
