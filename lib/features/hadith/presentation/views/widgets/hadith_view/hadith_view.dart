import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:internet_state_manager/internet_state_manager.dart';
import 'package:muslim/core/utils/extensions.dart';
import 'package:muslim/core/widgets/lazy_internet_state_scope.dart';
import 'package:muslim/features/hadith/presentation/bloc/hadith_bloc.dart';
import 'package:muslim/features/hadith/presentation/views/widgets/hadith_view/widgets/hadith_body.dart';
import 'package:muslim/l10n/app_localizations.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

class HadithView extends StatefulWidget {
  const HadithView({
    required this.bookSlug,
    required this.chapterNumber,
    required this.chapterName,
    required this.localizations,
    this.scrollToHadithId,
    super.key,
  });

  final String bookSlug;
  final String chapterNumber;
  final String chapterName;
  final AppLocalizations localizations;
  final int? scrollToHadithId;

  @override
  State<HadithView> createState() => _HadithViewState();
}

class _HadithViewState extends State<HadithView> {
  final ItemScrollController _itemScrollController = ItemScrollController();
  final ItemPositionsListener _itemPositionsListener =
      ItemPositionsListener.create();
  bool _initialScrollAttempted = false;
  final ValueNotifier<bool> showScrollToTopNotifier = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    _itemPositionsListener.itemPositions.addListener(_scrollListener);
  }

  @override
  void dispose() {
    _itemPositionsListener.itemPositions.removeListener(_scrollListener);
    showScrollToTopNotifier.dispose();
    super.dispose();
  }

  void _scrollListener() {
    final positions = _itemPositionsListener.itemPositions.value;
    if (positions.isEmpty) return;

    final firstItem = positions.reduce(
      (value, element) => value.index < element.index ? value : element,
    );

    final shouldShow = firstItem.index > 0 || firstItem.itemLeadingEdge < -0.1;

    if (shouldShow != showScrollToTopNotifier.value) {
      showScrollToTopNotifier.value = shouldShow;
    }
  }

  void _showSnackBar(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _showErrorSnackBar(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: context.colorScheme.error,
      ),
    );
  }

  void _handleStateChanges(HadithState state, HadithBloc bloc) {
    if (state.status == HadithStatus.error) {
      _showErrorSnackBar(state.message ?? '');
    } else if (state.status == HadithStatus.success) {
      _scrollToInitialHadith(bloc);
    }
  }

  void _scrollToInitialHadith(HadithBloc bloc) {
    if (!_initialScrollAttempted && widget.scrollToHadithId != null) {
      _initialScrollAttempted = true;
      // Delay slightly to ensure the list is built
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted) {
          _scrollToHadith(widget.scrollToHadithId!, bloc);
        }
      });
    }
  }

  void _scrollToHadith(int hadithId, HadithBloc bloc) {
    final state = bloc.state;
    if (state.status == HadithStatus.success) {
      final index = state.hadiths.indexWhere(
        (h) => int.parse(h.id) == hadithId,
      );

      if (index != -1) {
        unawaited(
          _itemScrollController.scrollTo(
            index: index,
            duration: const Duration(milliseconds: 1000),
            curve: Curves.easeInOut,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => BlocListener<HadithBloc, HadithState>(
        listener: (context, state) =>
            _handleStateChanges(state, context.read<HadithBloc>()),
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              '${widget.localizations.hadithsTitle} ${widget.chapterName}',
            ),
          ),
          body: LazyInternetStateScope(
            child: InternetStateManager(
              onRestoreInternetConnection: () {
                unawaited(context.read<HadithBloc>().reloadData());
              },
              noInternetScreen: const NoInternetScreen(),
              child: RefreshIndicator(
                onRefresh: () => context.read<HadithBloc>().reloadData(),
                child: HadithsBody(
                  itemScrollController: _itemScrollController,
                  itemPositionsListener: _itemPositionsListener,
                  localizations: widget.localizations,
                  scrollToHadithId: widget.scrollToHadithId,
                  onScrollToHadith: _scrollToInitialHadith,
                  onShowSnackBar: _showSnackBar,
                ),
              ),
            ),
          ),
          floatingActionButton: ValueListenableBuilder<bool>(
            valueListenable: showScrollToTopNotifier,
            builder: (context, showScrollToTop, child) => showScrollToTop
                ? FloatingActionButton(
                    mini: true,
                    onPressed: () {
                      unawaited(
                        _itemScrollController.scrollTo(
                          index: 0,
                          duration: const Duration(milliseconds: 500),
                          curve: Curves.easeInOut,
                        ),
                      );
                    },
                    backgroundColor: context.theme.primaryColor,
                    child: const Icon(Icons.arrow_upward, color: Colors.white),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      );
}
