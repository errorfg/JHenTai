import 'dart:ui';

import 'package:dio/dio.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/database/database.dart';
import 'package:jhentai/src/extension/dio_exception_extension.dart';
import 'package:jhentai/src/model/gallery.dart';
import 'package:jhentai/src/setting/user_setting.dart';
import 'package:retry/retry.dart';

import '../exception/eh_site_exception.dart';
import '../model/tag_set.dart';
import '../network/eh_request.dart';
import '../service/jh_service.dart';
import '../utils/eh_spider_parser.dart';
import '../service/log.dart';

MyTagsSetting myTagsSetting = MyTagsSetting();

class MyTagsSetting with JHLifeCircleBeanErrorCatch implements JHLifeCircleBean {
  Map<int, OnlineTagSet> onlineTags = <int, OnlineTagSet>{};
  List<TagSetSummary> tagSetSummaries = <TagSetSummary>[];
  bool canCreateTagSet = false;
  bool hasLoadedOnlineTagSets = false;

  /// Incremented whenever [onlineTags] or [tagSetSummaries] changes.
  final RxInt revision = 0.obs;

  static const int defaultTagSetNo = 1;

  List<OnlineTagSet> get sortedOnlineTagSets {
    final List<OnlineTagSet> list = onlineTags.values.toList()..sort((a, b) => a.number.compareTo(b.number));
    return list;
  }

  @override
  List<JHLifeCircleBean> get initDependencies => super.initDependencies..add(userSetting);

  @override
  Future<void> doInitBean() async {
    /// listen to login and logout
    ever(userSetting.ipbMemberId, (v) {
      if (userSetting.hasLoggedIn()) {
        refreshAllOnlineTagSets();
      } else {
        _clearOnlineTagSets();
      }
    });
  }

  @override
  Future<void> doAfterBeanReady() async {
    refreshAllOnlineTagSets();
  }

  Future<void> refreshAllOnlineTagSets() async {
    final int? memberId = userSetting.ipbMemberId.value;
    if (memberId == null) {
      return;
    }

    log.info('refresh MyTagsSetting');

    MyTagsPageInfo defaultTagSetPageInfo;
    try {
      defaultTagSetPageInfo = await retry(
        () => ehRequest.requestMyTagsPage(tagSetNo: defaultTagSetNo, parser: EHSpiderParser.myTagsPage2TagSetNamesAndTagSetsAndApikey),
        retryIf: (e) => e is DioException,
        maxAttempts: 3,
      );
    } on DioException catch (e) {
      log.error('getTagSetFailed'.tr, e.errorMsg);
      return;
    } on EHSiteException catch (e) {
      log.error('getTagSetFailed'.tr, e.message);
      return;
    } catch (e) {
      log.error('getTagSetFailed'.tr, e.toString());
      return;
    }

    if (userSetting.ipbMemberId.value != memberId) {
      return;
    }
    _applyPageInfo(defaultTagSetPageInfo, notify: false);
    log.info('refresh default tag set success, length: ${onlineTags[defaultTagSetPageInfo.currentTagSetNo]?.tags.length}');

    /// fetch all remaining tag sets before notifying listeners
    final List<Future<void>> tasks = <Future<void>>[
      for (final TagSetSummary tagSet in defaultTagSetPageInfo.tagSets)
        if (tagSet.number != defaultTagSetPageInfo.currentTagSetNo) _fetchSingleTagSet(tagSet.number, notify: false),
    ];
    if (tasks.isNotEmpty) {
      await Future.wait(tasks);
    }

    if (userSetting.ipbMemberId.value != memberId) {
      return;
    }
    hasLoadedOnlineTagSets = true;
    revision.value++;

    // A group can also be deleted on another device. The selector lists
    // every group even when a request for one group's contents failed.
    final int? remembered = userSetting.defaultTagSetNo.value;
    if (remembered != null && tagSetSummaries.isNotEmpty && !hasTagSet(remembered)) {
      await userSetting.saveDefaultTagSetNo(null);
    }
  }

  Future<void> refreshOnlineTagSets(int tagSetNo) async {
    await _fetchSingleTagSet(tagSetNo, notify: true);
  }

  Future<void> _fetchSingleTagSet(int tagSetNo, {required bool notify}) async {
    final int? memberId = userSetting.ipbMemberId.value;
    if (memberId == null) {
      return;
    }

    log.info('refreshOnlineTagSets tagSetNo: $tagSetNo');

    MyTagsPageInfo pageInfo;
    try {
      pageInfo = await retry(
        () => ehRequest.requestMyTagsPage(tagSetNo: tagSetNo, parser: EHSpiderParser.myTagsPage2TagSetNamesAndTagSetsAndApikey),
        retryIf: (e) => e is DioException,
        maxAttempts: 3,
      );
    } on DioException catch (e) {
      log.error('getTagSetFailed'.tr, e.errorMsg);
      return;
    } on EHSiteException catch (e) {
      log.error('getTagSetFailed'.tr, e.message);
      return;
    } catch (e) {
      log.error('getTagSetFailed'.tr, e.toString());
      return;
    }

    if (userSetting.ipbMemberId.value != memberId) {
      return;
    }
    _applyPageInfo(pageInfo, notify: notify);
    log.info('refresh tag set: ${pageInfo.currentTagSetNo} success, length: ${onlineTags[pageInfo.currentTagSetNo]?.tags.length}');
  }

  /// Syncs parsed `/mytags` page data into the local cache without extra network requests.
  void syncFromPageInfo(MyTagsPageInfo pageInfo) {
    _applyPageInfo(pageInfo, notify: true);
  }

  void _applyPageInfo(MyTagsPageInfo pageInfo, {required bool notify}) {
    tagSetSummaries = pageInfo.tagSets;
    canCreateTagSet = pageInfo.canCreate;

    final Set<int> validNumbers = pageInfo.tagSets.map((TagSetSummary s) => s.number).toSet();
    if (validNumbers.isNotEmpty) {
      onlineTags.removeWhere((int key, _) => !validNumbers.contains(key));
    }

    final String name = pageInfo.tagSets.firstWhereOrNull((TagSetSummary s) => s.number == pageInfo.currentTagSetNo)?.name ?? 'Tagset #${pageInfo.currentTagSetNo}';

    onlineTags[pageInfo.currentTagSetNo] = OnlineTagSet(
      number: pageInfo.currentTagSetNo,
      name: name,
      enable: pageInfo.tagSetEnable,
      tagSetBackGroundColor: pageInfo.tagSetBackgroundColor,
      // A list of its own: the page that parsed [pageInfo] keeps and empties the other.
      tags: List<WatchedTag>.of(pageInfo.tags),
    );

    // Keep cached names of other sets in sync if one was renamed elsewhere.
    for (final TagSetSummary summary in pageInfo.tagSets) {
      final OnlineTagSet? existing = onlineTags[summary.number];
      if (existing != null && existing.name != summary.name) {
        onlineTags[summary.number] = OnlineTagSet(
          number: existing.number,
          name: summary.name,
          enable: existing.enable,
          tagSetBackGroundColor: existing.tagSetBackGroundColor,
          tags: existing.tags,
        );
      }
    }

    if (notify) {
      hasLoadedOnlineTagSets = true;
      revision.value++;
    }
  }

  bool hasTagSet(int tagSetNo) => tagSetSummaries.any((s) => s.number == tagSetNo);

  bool isTagSetFull(int tagSetNo) {
    final OnlineTagSet? cached = onlineTags[tagSetNo];
    if (cached != null) {
      return cached.isFull;
    }
    return tagSetSummaries.firstWhereOrNull((TagSetSummary s) => s.number == tagSetNo)?.isFull ?? false;
  }

  WatchedGalleryMatch matchWatchedGallery(Gallery gallery) {
    return matchWatchedGalleryWithTagSets(gallery, onlineTags);
  }

  ({Color? tagSetBackGroundColor, WatchedTag tag})? getOnlineTagSetByTagData(TagData tagData) {
    for (final OnlineTagSet tagSetInfo in onlineTags.values) {
      WatchedTag? tagSet = tagSetInfo.tags.firstWhereOrNull((tagSet) => tagSet.tagData.namespace == tagData.namespace && tagSet.tagData.key == tagData.key);
      if (tagSet != null) {
        return (tagSetBackGroundColor: tagSetInfo.tagSetBackGroundColor, tag: tagSet);
      }
    }

    return null;
  }

  Future<void> _clearOnlineTagSets() async {
    onlineTags.clear();
    tagSetSummaries = <TagSetSummary>[];
    canCreateTagSet = false;
    hasLoadedOnlineTagSets = false;
    revision.value++;
    log.debug('clear MyTagsSetting success');
  }
}
