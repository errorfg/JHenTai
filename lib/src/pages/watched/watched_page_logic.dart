import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/extension/get_logic_extension.dart';
import 'package:jhentai/src/pages/watched/watched_page_state.dart';

import '../../enum/config_enum.dart';
import '../../model/gallery.dart';
import '../../model/search_config.dart';
import '../../model/tag_set.dart';
import '../../routes/routes.dart';
import '../../service/local_config_service.dart';
import '../../service/sync_service.dart';
import '../../service/watched_progress_service.dart';
import '../../setting/my_tags_setting.dart';
import '../../setting/user_setting.dart';
import '../../utils/route_util.dart';
import '../../utils/toast_util.dart';
import '../../widget/eh_context_menu.dart';
import '../../widget/loading_state_indicator.dart';
import '../base/base_page_logic.dart';
import 'watched_card.dart';

class WatchedPageLogic extends BasePageLogic {
  static const String filterBarId = 'watchedFilterBarId';

  /// Minimum visible items desired under a local filter before stopping auto-fetch.
  static const int minVisibleItemsForFilter = 12;

  /// Hard upper bound on consecutive automatic page fetches per user action.
  static const int maxAutoFetchPages = 3;

  @override
  bool get useSearchConfig => true;

  @override
  bool get autoLoadNeedLogin => true;

  @override
  final WatchedPageState state = WatchedPageState();

  /// A card is seen once this much of it is on screen.
  static const double seenFraction = 0.5;

  /// The cards on screen now (at least [seenFraction]), by gid.
  final Set<int> _onScreen = <int>{};

  /// The first and last gallery of the stretch scrolled through since the
  /// list was last loaded: everything between them went past the screen,
  /// even what a fast fling gave no time to be reported.
  int? _seenFirst;
  int? _seenLast;

  /// Whether the list was scrolled by hand since it was loaded: only then
  /// is where it is kept as where it was left.
  bool _scrolledByUser = false;
  Timer? _positionTimer;

  /// Set by tests.
  Duration positionDelay = const Duration(milliseconds: 800);

  Worker? _tagSetsWorker;
  int _autoFetchPagesUsed = 0;
  bool _isAutoFetching = false;

  WatchedPageLogic() {
    state.scrollController.addListener(_onScroll);
  }

  @override
  Future<void> onInit() async {
    _tagSetsWorker = ever(myTagsSetting.revision, (_) => _onTagSetsChanged());
    await super.onInit();
  }

  @override
  void onClose() {
    _tagSetsWorker?.dispose();
    state.scrollController.removeListener(_onScroll);
    _positionTimer?.cancel();
    unawaited(watchedProgressService.flush());
    super.onClose();
  }

  void _onTagSetsChanged() {
    // If currently filtering by a tag set that was deleted or disabled, fall back to all.
    if (state.filter.kind == WatchedGalleryFilterKind.tagSet) {
      final OnlineTagSet? target = myTagsSetting.onlineTags[state.filter.tagSetNo];
      if (target == null || !target.enable) {
        state.filter = const WatchedGalleryFilter.all();
      }
    }
    updateSafely([filterBarId, bodyId]);
  }

  /// Galleries currently visible after applying [state.filter] locally over [state.gallerys].
  List<Gallery> get visibleGallerys {
    if (state.filter.isAll) {
      return state.gallerys;
    }
    return state.gallerys.where((Gallery g) => myTagsSetting.matchWatchedGallery(g).matches(state.filter)).toList();
  }

  void setFilter(WatchedGalleryFilter filter) {
    if (state.filter == filter) {
      return;
    }
    _forgetStretch();
    _autoFetchPagesUsed = 0;
    state.filter = filter;

    if (!filter.isAll && userSetting.hasLoggedIn() && !myTagsSetting.hasLoadedOnlineTagSets) {
      unawaited(myTagsSetting.refreshAllOnlineTagSets());
    }

    updateSafely([filterBarId, bodyId, loadingStateId]);
    unawaited(_autoFetchIfNeeded());
  }

  /// More, asked for by hand (the button under a filtered list): the pages
  /// fetched without being asked start over.
  Future<void> loadMoreForFilter() async {
    _autoFetchPagesUsed = 0;
    await loadMore();
  }

  /// More, as the list asks for it each time its last card is built. Under
  /// a filter that card may stay on screen whatever is loaded, a page adding
  /// nothing that matches, and each load then builds it again: these count
  /// towards [maxAutoFetchPages] like the pages fetched to fill the screen.
  /// Past it, scrolling by hand or the button asks for more.
  Future<void> loadMoreFromList() async {
    if (!state.filter.isAll) {
      if (_autoFetchPagesUsed >= maxAutoFetchPages) {
        return;
      }
      _autoFetchPagesUsed++;
    }
    await loadMore();
  }

  Future<void> _autoFetchIfNeeded() async {
    if (_isAutoFetching || state.filter.isAll) {
      return;
    }
    _isAutoFetching = true;
    try {
      while (!state.filter.isAll &&
          visibleGallerys.length < minVisibleItemsForFilter &&
          state.nextGid != null &&
          state.loadingState == LoadingState.idle &&
          _autoFetchPagesUsed < maxAutoFetchPages) {
        _autoFetchPagesUsed++;
        await _loadPage();
      }
    } finally {
      _isAutoFetching = false;
    }
  }

  void _onScroll() {
    if (state.scrollController.hasClients && state.scrollController.position.userScrollDirection != ScrollDirection.idle) {
      _scrolledByUser = true;
      _autoFetchPagesUsed = 0;
    }
  }

  @override
  Future<void> saveSearchConfig(SearchConfig searchConfig) async {
    await localConfigService.write(
      configKey: ConfigEnum.searchConfig,
      subConfigKey: searchConfigKey,
      value: jsonEncode(searchConfig.copyWith(keyword: '', tags: [])),
    );
  }

  @override
  Widget Function(Gallery gallery, Widget card)? get cardWrapper =>
      (Gallery gallery, Widget card) => WatchedCard(gallery: gallery, onVisibilityChanged: onCardVisibilityChanged, child: card);

  /// A card came into view or went out of it.
  void onCardVisibilityChanged(Gallery gallery, double visibleFraction) {
    if (visibleFraction < seenFraction) {
      _onScreen.remove(gallery.gid);
      return;
    }
    _onScreen.add(gallery.gid);

    // In filtered views, mark only the visible gallery itself as read without
    // writing cross-item `older` pointers or overwriting global `lastPosition`.
    if (!state.filter.isAll) {
      watchedProgressService.markSingleRead(gallery);
      return;
    }

    final List<Gallery> gallerys = state.gallerys;
    final int index = gallerys.indexWhere((Gallery g) => g.gid == gallery.gid);
    if (index < 0) {
      return;
    }
    final int first = _seenFirst == null ? -1 : gallerys.indexWhere((Gallery g) => g.gid == _seenFirst);
    final int last = _seenLast == null ? -1 : gallerys.indexWhere((Gallery g) => g.gid == _seenLast);
    if (first < 0 || last < 0) {
      watchedProgressService.markRead(gallerys, index, index);
      _seenFirst = _seenLast = gallery.gid;
    } else {
      // Each end reached anew: what lies between it and the stretch so far.
      if (index < first) {
        watchedProgressService.markRead(gallerys, index, first);
      }
      if (index > last) {
        watchedProgressService.markRead(gallerys, last, index);
      }
      _seenFirst = gallerys[min(first, index)].gid;
      _seenLast = gallerys[max(last, index)].gid;
    }

    if (_scrolledByUser) {
      _positionTimer?.cancel();
      _positionTimer = Timer(positionDelay, _keepPosition);
    }
  }

  /// The gallery at the top of the screen is where the list was left.
  void _keepPosition() {
    if (!state.filter.isAll) {
      return;
    }
    for (final Gallery gallery in state.gallerys) {
      if (_onScreen.contains(gallery.gid)) {
        watchedProgressService.setLastPosition(gallery);
        return;
      }
    }
  }

  void _forgetStretch() {
    _onScreen.clear();
    _seenFirst = _seenLast = null;
    _scrolledByUser = false;
    _positionTimer?.cancel();
  }

  @override
  Future<void> handleRefresh({String? updateId}) async {
    _forgetStretch();
    _autoFetchPagesUsed = 0;
    await super.handleRefresh(updateId: updateId);
    await _autoFetchIfNeeded();
  }

  @override
  Future<void> handleClearAndRefresh() async {
    _forgetStretch();
    _autoFetchPagesUsed = 0;
    await super.handleClearAndRefresh();
  }

  @override
  Future<void> jumpPage(DateTime dateTime) async {
    _forgetStretch();
    _autoFetchPagesUsed = 0;
    await super.jumpPage(dateTime);
    await _autoFetchIfNeeded();
  }

  @override
  Future<void> jumpToGallery(int gid) async {
    _forgetStretch();
    _autoFetchPagesUsed = 0;
    if (!state.filter.isAll) {
      state.filter = const WatchedGalleryFilter.all();
      updateSafely([filterBarId]);
    }
    await super.jumpToGallery(gid);
  }

  /// Asked to list from a gallery while a load was under way.
  int? _pendingGid;

  /// Lists from the gallery [gid] on as soon as the list is free: at once,
  /// or when the load under way (the first one, when the page has only
  /// just been opened) is done.
  Future<void> showFrom(int gid) async {
    if (state.loadingState == LoadingState.loading) {
      _pendingGid = gid;
      return;
    }
    _pendingGid = null;
    await jumpToGallery(gid);
  }

  @override
  Future<void> loadMore({bool checkLoadingState = true}) async {
    await _loadPage(checkLoadingState: checkLoadingState);
    await _autoFetchIfNeeded();
  }

  /// Check for a deferred jump after every page, including pages fetched
  /// to fill the filtered list. Jumping clears the filter and stops the loop.
  Future<void> _loadPage({bool checkLoadingState = true}) async {
    await super.loadMore(checkLoadingState: checkLoadingState);
    final int? pending = _pendingGid;
    if (pending != null && state.loadingState != LoadingState.loading) {
      _pendingGid = null;
      await jumpToGallery(pending);
    }
  }

  @override
  void handleLongPressCard(BuildContext context, Gallery gallery, {Offset? position}) {
    final bool bookmarked = watchedProgressService.isBookmarked(gallery.gid);
    showEHContextMenu(
      context,
      position: position,
      actions: [
        EHContextMenuAction(
          text: bookmarked ? 'removeWatchedBookmark'.tr : 'addWatchedBookmark'.tr,
          icon: Icon(bookmarked ? Icons.bookmark_remove_outlined : Icons.bookmark_add_outlined),
          onTap: () => toggleBookmark(gallery),
        ),
        EHContextMenuAction(
          text: 'watchedProgress'.tr,
          icon: const Icon(Icons.timeline),
          onTap: openProgress,
        ),
      ],
    );
  }

  @override
  void handleSecondaryTapCard(BuildContext context, Gallery gallery, {Offset? position}) {
    handleLongPressCard(context, gallery, position: position);
  }

  void toggleBookmark(Gallery gallery) {
    if (watchedProgressService.isBookmarked(gallery.gid)) {
      watchedProgressService.removeBookmark(gallery.gid);
      toast('watchedBookmarkRemoved'.tr);
    } else {
      watchedProgressService.addBookmark(gallery);
      toast('watchedBookmarkAdded'.tr);
    }
  }

  /// What the other devices read shows up there once their sync is in.
  void openProgress() {
    unawaited(syncService.syncWatchedProgress());
    toRoute(Routes.watchedProgress);
  }

  void openTagSets() {
    toRoute(Routes.tagSets);
  }
}
