import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/config/ui_config.dart';
import 'package:jhentai/src/model/gallery.dart';
import 'package:jhentai/src/model/tag_set.dart';
import 'package:jhentai/src/pages/watched/watched_page_state.dart';
import 'package:jhentai/src/setting/my_tags_setting.dart';
import 'package:jhentai/src/setting/site_setting.dart';
import 'package:jhentai/src/setting/style_setting.dart';
import 'package:jhentai/src/setting/user_setting.dart';
import 'package:jhentai/src/widget/eh_gallery_collection.dart';
import 'package:jhentai/src/widget/eh_wheel_speed_controller.dart';
import 'package:jhentai/src/widget/loading_state_indicator.dart';

import '../base/base_page.dart';
import 'watched_page_logic.dart';

class WatchedPage extends BasePage<WatchedPageLogic, WatchedPageState> {
  const WatchedPage({
    Key? key,
    bool showMenuButton = false,
    bool showTitle = false,
    String? name,
  }) : super(
          key: key,
          showMenuButton: showMenuButton,
          showJumpButton: true,
          showFilterButton: true,
          showTitle: showTitle,
          showScroll2TopButton: true,
          name: name,
        );

  @override
  List<Widget> buildAppBarActions() {
    return [
      IconButton(
        key: const Key('watchedTagSetsButton'),
        icon: const Icon(Icons.label_outline, size: 22),
        tooltip: 'myTags'.tr,
        onPressed: logic.openTagSets,
      ),
      IconButton(
        key: const Key('watchedProgressButton'),
        icon: const Icon(Icons.timeline, size: 22),
        tooltip: 'watchedProgress'.tr,
        onPressed: logic.openProgress,
      ),
      ...super.buildAppBarActions(),
    ];
  }

  @override
  Widget buildBody(BuildContext context) {
    return Column(
      children: [
        _buildFilterBar(context),
        _buildDisplayModeBanner(context),
        Expanded(child: buildListBody(context)),
      ],
    );
  }

  Widget _buildFilterBar(BuildContext context) {
    return Obx(() {
      // Subscribe to login state and tag set updates.
      final bool loggedIn = userSetting.ipbMemberId.value != null;
      final int _ = myTagsSetting.revision.value;
      if (!loggedIn) {
        return const SizedBox.shrink();
      }
      final List<OnlineTagSet> enabledTagSets = myTagsSetting.sortedOnlineTagSets.where((OnlineTagSet s) => s.enable).toList();

      return GetBuilder<WatchedPageLogic>(
        id: WatchedPageLogic.filterBarId,
        global: false,
        init: logic,
        builder: (_) {
          final ThemeData theme = Theme.of(context);
          final WatchedGalleryFilter current = state.filter;
          return SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              children: [
                _buildFilterChip(
                  key: const Key('watchedFilterAll'),
                  label: 'all'.tr,
                  selected: current.kind == WatchedGalleryFilterKind.all,
                  onTap: () => logic.setFilter(const WatchedGalleryFilter.all()),
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  key: const Key('watchedFilterCreators'),
                  label: 'creatorTags'.tr,
                  selected: current.kind == WatchedGalleryFilterKind.creators,
                  onTap: () => logic.setFilter(const WatchedGalleryFilter.creators()),
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  key: const Key('watchedFilterOther'),
                  label: 'otherTags'.tr,
                  selected: current.kind == WatchedGalleryFilterKind.other,
                  onTap: () => logic.setFilter(const WatchedGalleryFilter.other()),
                ),
                if (enabledTagSets.isNotEmpty) ...[
                  Center(
                    child: Container(
                      width: 1,
                      height: 18,
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                  for (int i = 0; i < enabledTagSets.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    _buildFilterChip(
                      key: Key('watchedFilterTagSet-${enabledTagSets[i].number}'),
                      label: enabledTagSets[i].name,
                      dotColor: enabledTagSets[i].tagSetBackGroundColor ?? UIConfig.ehWatchedTagDefaultBackGroundColor,
                      selected: current == WatchedGalleryFilter.tagSet(enabledTagSets[i].number),
                      onTap: () => logic.setFilter(WatchedGalleryFilter.tagSet(enabledTagSets[i].number)),
                    ),
                  ],
                ],
              ],
            ),
          );
        },
      );
    });
  }

  Widget _buildFilterChip({
    Key? key,
    required String label,
    Color? dotColor,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      key: key,
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dotColor != null) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      ),
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      onSelected: (_) => onTap(),
    );
  }

  Widget _buildDisplayModeBanner(BuildContext context) {
    return Obx(() {
      final FrontPageDisplayType displayType = SiteSetting.frontPageDisplayType.value;
      return GetBuilder<WatchedPageLogic>(
        id: WatchedPageLogic.filterBarId,
        global: false,
        init: logic,
        builder: (_) {
          if (state.filter.isAll || displayType == FrontPageDisplayType.extended || !userSetting.hasLoggedIn()) {
            return const SizedBox.shrink();
          }
          final ThemeData theme = Theme.of(context);
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            color: theme.colorScheme.tertiaryContainer,
            child: Row(
              children: [
                Icon(Icons.info_outline, size: 16, color: theme.colorScheme.onTertiaryContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'watchedFilterExtendedModeHint'.tr,
                    style: TextStyle(fontSize: 12, color: theme.colorScheme.onTertiaryContainer),
                  ),
                ),
              ],
            ),
          );
        },
      );
    });
  }

  @override
  Widget buildListBody(BuildContext context) {
    return GetBuilder<WatchedPageLogic>(
      id: logic.bodyId,
      global: false,
      init: logic,
      builder: (_) {
        if (state.gallerys.isEmpty && state.loadingState != LoadingState.idle) {
          return buildCenterStatusIndicator();
        }

        final List<Gallery> shown = logic.visibleGallerys;
        return NotificationListener<UserScrollNotification>(
          onNotification: logic.onUserScroll,
          child: EHWheelSpeedController(
            controller: state.scrollController,
            child: CustomScrollView(
              key: state.pageStorageKey,
              controller: state.scrollController,
              physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
              scrollBehavior: UIConfig.scrollBehaviourWithScrollBarWithMouse,
              slivers: <Widget>[
                buildPullDownIndicator(),
                if (shown.isEmpty && !state.filter.isAll)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _buildEmptyFilterState(context),
                  )
                else ...[
                  buildGalleryCollection(context),
                  buildLoadMoreIndicator(),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyFilterState(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: GetBuilder<WatchedPageLogic>(
          id: logic.loadingStateId,
          global: false,
          init: logic,
          builder: (_) {
            if (state.loadingState == LoadingState.loading) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  UIConfig.loadingAnimation(context),
                  const SizedBox(height: 12),
                  Text('watchedFilterScanning'.tr, style: theme.textTheme.bodyMedium),
                ],
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.filter_list_off, size: 42, color: theme.colorScheme.outline),
                const SizedBox(height: 12),
                Text(
                  'watchedFilterNoMatches'.trParams(<String, String>{'scanned': '${state.gallerys.length}'}),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    if (state.nextGid != null)
                      FilledButton.tonalIcon(
                        icon: const Icon(Icons.expand_more, size: 18),
                        label: Text('loadMoreOlder'.tr),
                        onPressed: logic.loadMoreForFilter,
                      ),
                    OutlinedButton(
                      onPressed: () => logic.setFilter(const WatchedGalleryFilter.all()),
                      child: Text('showAll'.tr),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget buildGalleryCollection(BuildContext context) {
    return Obx(
      () {
        final int _ = myTagsSetting.revision.value;
        return EHGalleryCollection(
          key: state.galleryCollectionKey,
          context: context,
          gallerys: logic.visibleGallerys,
          listMode: styleSetting.pageListMode[state.route] ?? styleSetting.listMode.value,
          loadingState: state.loadingState,
          handleTapCard: logic.handleTapGalleryCard,
          handleLongPressCard: (gallery, position) => logic.handleLongPressCard(context, gallery, position: position),
          handleSecondaryTapCard: (gallery, position) => logic.handleSecondaryTapCard(context, gallery, position: position),
          handleLoadMore: logic.loadMoreFromList,
          wrapCard: logic.cardWrapper,
        );
      },
    );
  }

  @override
  Widget buildLoadMoreIndicator() {
    return SliverPadding(
      padding: const EdgeInsets.only(top: 16, bottom: 40),
      sliver: SliverToBoxAdapter(
        child: GetBuilder<WatchedPageLogic>(
          id: logic.loadingStateId,
          global: false,
          init: logic,
          builder: (_) {
            if (!state.filter.isAll && state.loadingState == LoadingState.idle && state.nextGid != null) {
              return Center(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.expand_more, size: 18),
                  label: Text('loadMoreOlder'.tr),
                  onPressed: logic.loadMoreForFilter,
                ),
              );
            }
            return LoadingStateIndicator(
              loadingState: state.loadingState,
              errorTapCallback: logic.loadMoreForFilter,
            );
          },
        ),
      ),
    );
  }

  @override
  WatchedPageLogic get logic => Get.put<WatchedPageLogic>(WatchedPageLogic(), permanent: true);

  @override
  WatchedPageState get state => Get.find<WatchedPageLogic>().state;
}
