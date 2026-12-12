import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/extension/dio_exception_extension.dart';
import 'package:jhentai/src/extension/get_logic_extension.dart';
import 'package:jhentai/src/network/eh_request.dart';
import 'package:jhentai/src/setting/my_tags_setting.dart';
import 'package:jhentai/src/setting/user_setting.dart';
import 'package:jhentai/src/utils/eh_spider_parser.dart';
import 'package:jhentai/src/utils/toast_util.dart';

import '../../../../database/database.dart';
import '../../../../exception/eh_site_exception.dart';
import '../../../../mixin/scroll_to_top_logic_mixin.dart';
import '../../../../mixin/scroll_to_top_state_mixin.dart';
import '../../../../model/tag_set.dart';
import '../../../../service/tag_translation_service.dart';
import '../../../../utils/color_util.dart';
import '../../../../service/log.dart';
import '../../../../utils/snack_util.dart';
import '../../../../widget/loading_state_indicator.dart';
import 'tag_sets_page_state.dart';

class TagSetsLogic extends GetxController with Scroll2TopLogicMixin {
  static const String titleId = 'titleId';
  static const String bodyId = 'bodyId';
  static const String loadingStateId = 'loadingStateId';
  static const String tagSetId = 'tagSetId';
  static const String tagId = 'tagId';
  static const String searchId = 'searchId';
  static const String selectionId = 'selectionId';

  final TagSetsState state = TagSetsState();

  @override
  Scroll2TopStateMixin get scroll2TopState => state;

  @override
  void onInit() {
    super.onInit();
    getCurrentTagSet();
  }

  @override
  void onClose() {
    state.searchController.dispose();
    super.onClose();
  }

  TagSetSummary? get currentTagSetSummary =>
      state.tagSets.firstWhereOrNull((TagSetSummary t) => t.number == state.currentTagSetNo);

  int get creatorTagCount => state.tags.where((WatchedTag t) => t.isCreatorTag).length;

  int get otherTagCount => state.tags.length - creatorTagCount;

  List<WatchedTag> get filteredTags {
    Iterable<WatchedTag> list = state.tags;
    switch (state.categoryFilter) {
      case TagSetCategoryFilter.all:
        break;
      case TagSetCategoryFilter.creators:
        list = list.where((WatchedTag t) => t.isCreatorTag);
        break;
      case TagSetCategoryFilter.other:
        list = list.where((WatchedTag t) => !t.isCreatorTag);
        break;
    }

    if (state.searchKeyword.isEmpty) {
      return list.toList();
    }
    String keyword = state.searchKeyword.toLowerCase();
    return list.where((tag) => _matchTag(tag, keyword)).toList();
  }

  /// Suggestions complete the keyword to a full tag name from the current tag set.
  List<WatchedTag> get autoCompleteSuggestions {
    if (state.searchKeyword.isEmpty) {
      return const [];
    }
    return filteredTags.take(8).toList();
  }

  bool _matchTag(WatchedTag tag, String keyword) {
    TagData tagData = tag.tagData;
    if ('${tagData.namespace}:${tagData.key}'.toLowerCase().contains(keyword)) {
      return true;
    }
    if (tagData.key.toLowerCase().contains(keyword)) {
      return true;
    }
    if (tagData.tagName?.toLowerCase().contains(keyword) ?? false) {
      return true;
    }
    return tagData.translatedNamespace?.toLowerCase().contains(keyword) ?? false;
  }

  void setCategoryFilter(TagSetCategoryFilter filter) {
    if (state.categoryFilter == filter) {
      return;
    }
    state.categoryFilter = filter;
    updateSafely([bodyId, selectionId]);
  }

  void enterSearchMode() {
    state.selectionMode = false;
    state.selectedTagIds.clear();
    state.searchMode = true;
    updateSafely([searchId, selectionId, bodyId]);
  }

  void exitSearchMode() {
    Get.focusScope?.unfocus();
    state.searchMode = false;
    state.searchKeyword = '';
    state.searchController.clear();
    updateSafely([searchId, tagSetId, bodyId]);
  }

  void updateSearchKeyword(String keyword) {
    state.searchKeyword = keyword;
    updateSafely([bodyId]);
  }

  void applySuggestion(WatchedTag tag) {
    Get.focusScope?.unfocus();
    String keyword = '${tag.tagData.namespace}:${tag.tagData.key}';
    state.searchController.text = keyword;
    updateSearchKeyword(keyword);
  }

  void enterSelectionMode({int? initialTagId}) {
    if (state.searchMode) {
      Get.focusScope?.unfocus();
      state.searchMode = false;
      state.searchKeyword = '';
      state.searchController.clear();
    }
    state.selectionMode = true;
    state.selectedTagIds.clear();
    if (initialTagId != null) {
      state.selectedTagIds.add(initialTagId);
    }
    updateSafely([searchId, titleId, selectionId, bodyId]);
  }

  void exitSelectionMode() {
    state.selectionMode = false;
    state.selectedTagIds.clear();
    updateSafely([searchId, titleId, selectionId, bodyId]);
  }

  void toggleSelectTag(int tagId) {
    if (!state.selectedTagIds.remove(tagId)) {
      state.selectedTagIds.add(tagId);
    }
    updateSafely([selectionId, '${TagSetsLogic.tagId}::$tagId']);
  }

  void selectAllFiltered() {
    for (final WatchedTag tag in filteredTags) {
      state.selectedTagIds.add(tag.tagId);
    }
    updateSafely([selectionId, bodyId]);
  }

  void clearSelection() {
    state.selectedTagIds.clear();
    updateSafely([selectionId, bodyId]);
  }

  void switchTagSet(int tagSetNo) {
    if (state.currentTagSetNo == tagSetNo) {
      return;
    }
    state.currentTagSetNo = tagSetNo;
    state.searchMode = false;
    state.searchKeyword = '';
    state.searchController.clear();
    state.selectionMode = false;
    state.selectedTagIds.clear();
    getCurrentTagSet();
  }

  Future<void> getCurrentTagSet() async {
    state.tags.clear();
    state.selectionMode = false;
    state.selectedTagIds.clear();
    state.loadingState = LoadingState.loading;
    updateSafely([titleId, tagSetId, searchId, selectionId, bodyId]);

    MyTagsPageInfo pageInfo;
    try {
      pageInfo = await ehRequest.requestMyTagsPage(
        tagSetNo: state.currentTagSetNo,
        parser: EHSpiderParser.myTagsPage2TagSetNamesAndTagSetsAndApikey,
      );
    } on DioException catch (e) {
      log.error('getTagSetFailed'.tr, e.errorMsg);
      snack('getTagSetFailed'.tr, e.errorMsg ?? '', isShort: true);
      state.loadingState = LoadingState.error;
      updateSafely([titleId, tagSetId, bodyId]);
      return;
    } on EHSiteException catch (e) {
      log.error('getTagSetFailed'.tr, e.message);
      snack('getTagSetFailed'.tr, e.message, isShort: true);
      state.loadingState = LoadingState.error;
      updateSafely([titleId, tagSetId, bodyId]);
      return;
    } catch (e) {
      log.error('getTagSetFailed'.tr, e.toString());
      snack('getTagSetFailed'.tr, e.toString(), isShort: true);
      state.loadingState = LoadingState.error;
      updateSafely([titleId, tagSetId, bodyId]);
      return;
    }

    state.currentTagSetNo = pageInfo.currentTagSetNo;
    state.currentTagSetEnable = pageInfo.tagSetEnable;
    state.currentTagSetBackgroundColor = pageInfo.tagSetBackgroundColor;
    state.tagSets = pageInfo.tagSets;
    state.tags = pageInfo.tags;
    state.apikey = pageInfo.apikey;
    state.canCreate = pageInfo.canCreate;
    state.canDelete = pageInfo.canDelete;

    myTagsSetting.syncFromPageInfo(pageInfo);

    await _translateTagNamesIfNeeded();

    state.loadingState = LoadingState.success;
    updateSafely([titleId, tagSetId, searchId, selectionId, bodyId]);
  }

  Future<void> handleCreateTagSet(String rawName) async {
    final String name = rawName.trim();
    if (name.isEmpty) {
      return;
    }

    final Set<int> existingNos = state.tagSets.map((TagSetSummary s) => s.number).toSet();
    state.loadingState = LoadingState.loading;
    updateSafely([tagSetId, bodyId]);

    int? createdNo;
    try {
      createdNo = await ehRequest.requestCreateTagSet(
        name: name,
        currentTagSetNo: state.currentTagSetNo,
      );
    } on DioException catch (e) {
      log.error('createTagSetFailed'.tr, e.errorMsg);
      snack('createTagSetFailed'.tr, e.errorMsg ?? '', isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, bodyId]);
      return;
    } on EHSiteException catch (e) {
      log.error('createTagSetFailed'.tr, e.message);
      snack('createTagSetFailed'.tr, e.message, isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, bodyId]);
      return;
    } catch (e) {
      log.error('createTagSetFailed'.tr, e.toString());
      snack('createTagSetFailed'.tr, e.toString(), isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, bodyId]);
      return;
    }

    toast('createTagSetSuccess'.tr);
    if (createdNo != null) {
      state.currentTagSetNo = createdNo;
      await getCurrentTagSet();
    } else {
      await getCurrentTagSet();
      final TagSetSummary? added = state.tagSets.firstWhereOrNull((TagSetSummary s) => !existingNos.contains(s.number));
      if (added != null && added.number != state.currentTagSetNo) {
        state.currentTagSetNo = added.number;
        await getCurrentTagSet();
      }
    }

    myTagsSetting.refreshAllOnlineTagSets();
  }

  Future<void> handleRenameTagSet(int tagSetNo, String rawName) async {
    final String name = rawName.trim();
    if (name.isEmpty) {
      return;
    }

    state.loadingState = LoadingState.loading;
    updateSafely([tagSetId, bodyId]);

    try {
      await ehRequest.requestRenameTagSet(tagSetNo: tagSetNo, name: name);
    } on DioException catch (e) {
      log.error('updateTagSetFailed'.tr, e.errorMsg);
      snack('updateTagSetFailed'.tr, e.errorMsg ?? '', isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, bodyId]);
      return;
    } on EHSiteException catch (e) {
      log.error('updateTagSetFailed'.tr, e.message);
      snack('updateTagSetFailed'.tr, e.message, isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, bodyId]);
      return;
    } catch (e) {
      log.error('updateTagSetFailed'.tr, e.toString());
      snack('updateTagSetFailed'.tr, e.toString(), isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, bodyId]);
      return;
    }

    toast('success'.tr);
    await getCurrentTagSet();
    myTagsSetting.refreshOnlineTagSets(tagSetNo);
  }

  Future<void> handleToggleTagSetEnable(int tagSetNo, bool enable) async {
    final Color? preservedColor =
        tagSetNo == state.currentTagSetNo ? state.currentTagSetBackgroundColor : myTagsSetting.onlineTags[tagSetNo]?.tagSetBackGroundColor;

    state.loadingState = LoadingState.loading;
    updateSafely([tagSetId, bodyId]);

    try {
      await ehRequest.requestUpdateTagSet(
        tagSetNo: tagSetNo,
        enable: enable,
        color: color2aRGBString(preservedColor),
      );
    } on DioException catch (e) {
      log.error('updateTagSetFailed'.tr, e.errorMsg);
      snack('updateTagSetFailed'.tr, e.errorMsg ?? '', isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, bodyId]);
      return;
    } on EHSiteException catch (e) {
      log.error('updateTagSetFailed'.tr, e.message);
      snack('updateTagSetFailed'.tr, e.message, isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, bodyId]);
      return;
    } catch (e) {
      log.error('updateTagSetFailed'.tr, e.toString());
      snack('updateTagSetFailed'.tr, e.toString(), isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, bodyId]);
      return;
    }

    toast('success'.tr);
    await getCurrentTagSet();
    myTagsSetting.refreshOnlineTagSets(tagSetNo);
  }

  Future<void> handleUpdateTagSetColor(Color? newColor, {int? tagSetNo}) async {
    final int targetNo = tagSetNo ?? state.currentTagSetNo;
    final Color? oldColor =
        targetNo == state.currentTagSetNo ? state.currentTagSetBackgroundColor : myTagsSetting.onlineTags[targetNo]?.tagSetBackGroundColor;
    if (newColor == oldColor) {
      return;
    }

    final bool preservedEnable =
        targetNo == state.currentTagSetNo ? state.currentTagSetEnable : (myTagsSetting.onlineTags[targetNo]?.enable ?? true);

    state.loadingState = LoadingState.loading;
    updateSafely([tagSetId, bodyId]);

    try {
      await ehRequest.requestUpdateTagSet(
        tagSetNo: targetNo,
        enable: preservedEnable,
        color: color2aRGBString(newColor),
      );
    } on DioException catch (e) {
      log.error('updateTagSetFailed'.tr, e.errorMsg);
      snack('updateTagSetFailed'.tr, e.errorMsg ?? '', isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, bodyId]);
      return;
    } on EHSiteException catch (e) {
      log.error('updateTagSetFailed'.tr, e.message);
      snack('updateTagSetFailed'.tr, e.message, isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, bodyId]);
      return;
    } catch (e) {
      log.error('updateTagSetFailed'.tr, e.toString());
      snack('updateTagSetFailed'.tr, e.toString(), isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, bodyId]);
      return;
    }

    await getCurrentTagSet();
    myTagsSetting.refreshOnlineTagSets(targetNo);
  }

  Future<void> handleDeleteTagSet(int tagSetNo) async {
    state.loadingState = LoadingState.loading;
    updateSafely([tagSetId, bodyId]);

    try {
      await ehRequest.requestDeleteTagSet(tagSetNo: tagSetNo);
    } on DioException catch (e) {
      log.error('deleteTagSetFailed'.tr, e.errorMsg);
      snack('deleteTagSetFailed'.tr, e.errorMsg ?? '', isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, bodyId]);
      return;
    } on EHSiteException catch (e) {
      log.error('deleteTagSetFailed'.tr, e.message);
      snack('deleteTagSetFailed'.tr, e.message, isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, bodyId]);
      return;
    } catch (e) {
      log.error('deleteTagSetFailed'.tr, e.toString());
      snack('deleteTagSetFailed'.tr, e.toString(), isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, bodyId]);
      return;
    }

    toast('deleteTagSetSuccess'.tr);
    if (tagSetNo == state.currentTagSetNo) {
      final TagSetSummary? fallback = state.tagSets.firstWhereOrNull((TagSetSummary s) => s.number != tagSetNo);
      state.currentTagSetNo = fallback?.number ?? MyTagsSetting.defaultTagSetNo;
    }
    await getCurrentTagSet();
    myTagsSetting.refreshAllOnlineTagSets();
  }

  Future<void> handleMoveTags(List<int> tagIds, int targetTagSetNo) async {
    if (tagIds.isEmpty || targetTagSetNo == state.currentTagSetNo) {
      return;
    }

    final TagSetSummary? targetSummary = state.tagSets.firstWhereOrNull((TagSetSummary s) => s.number == targetTagSetNo);
    final int? remaining = myTagsSetting.onlineTags[targetTagSetNo]?.remaining ?? targetSummary?.remaining;
    if (remaining != null && tagIds.length > remaining) {
      toast('tagSetCapacityExceeded'.trParams(<String, String>{'remaining': '$remaining'}));
      return;
    }

    final int fromTagSetNo = state.currentTagSetNo;
    state.loadingState = LoadingState.loading;
    updateSafely([tagSetId, selectionId, bodyId]);

    try {
      await ehRequest.requestMassUpdateWatchedTags(
        watchedTagIds: tagIds,
        fromTagSetNo: fromTagSetNo,
        targetTagSetNo: targetTagSetNo,
      );
    } on DioException catch (e) {
      log.error('moveTagsFailed'.tr, e.errorMsg);
      snack('moveTagsFailed'.tr, e.errorMsg ?? '', isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, selectionId, bodyId]);
      return;
    } on EHSiteException catch (e) {
      log.error('moveTagsFailed'.tr, e.message);
      snack('moveTagsFailed'.tr, e.message, isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, selectionId, bodyId]);
      return;
    } catch (e) {
      log.error('moveTagsFailed'.tr, e.toString());
      snack('moveTagsFailed'.tr, e.toString(), isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, selectionId, bodyId]);
      return;
    }

    toast('moveTagsSuccess'.trParams(<String, String>{'count': '${tagIds.length}'}));
    await getCurrentTagSet();
    await Future.wait([
      myTagsSetting.refreshOnlineTagSets(fromTagSetNo),
      myTagsSetting.refreshOnlineTagSets(targetTagSetNo),
    ]);
  }

  Future<void> handleBatchDeleteTags(List<int> tagIds) async {
    if (tagIds.isEmpty) {
      return;
    }

    final int fromTagSetNo = state.currentTagSetNo;
    state.loadingState = LoadingState.loading;
    updateSafely([tagSetId, selectionId, bodyId]);

    try {
      await ehRequest.requestMassUpdateWatchedTags(
        watchedTagIds: tagIds,
        fromTagSetNo: fromTagSetNo,
        targetTagSetNo: 0,
      );
    } on DioException catch (e) {
      log.error('deleteTagFailed'.tr, e.errorMsg);
      snack('deleteTagFailed'.tr, e.errorMsg ?? '', isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, selectionId, bodyId]);
      return;
    } on EHSiteException catch (e) {
      log.error('deleteTagFailed'.tr, e.message);
      snack('deleteTagFailed'.tr, e.message, isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, selectionId, bodyId]);
      return;
    } catch (e) {
      log.error('deleteTagFailed'.tr, e.toString());
      snack('deleteTagFailed'.tr, e.toString(), isShort: true);
      state.loadingState = LoadingState.success;
      updateSafely([titleId, tagSetId, selectionId, bodyId]);
      return;
    }

    toast('deleteTagSuccess'.tr);
    await getCurrentTagSet();
    myTagsSetting.refreshOnlineTagSets(fromTagSetNo);
  }

  /// Pack all edited fields (status / weight / color) into one API call.
  Future<void> handleUpdateTag(int tagSetIndex, WatchedTag newTag) async {
    WatchedTag oldTag = state.tags[tagSetIndex];
    if (newTag.watched == oldTag.watched && newTag.hidden == oldTag.hidden && newTag.weight == oldTag.weight && newTag.backgroundColor == oldTag.backgroundColor) {
      return;
    }

    await _updateTag(newTag);
  }

  Future<void> deleteTag(int tagSetIndex) async {
    WatchedTag tag = state.tags[tagSetIndex];
    log.info('Delete tag:$tag');

    state.updateTagState = LoadingState.loading;
    updateSafely(['$tagId::${tag.tagId}']);

    try {
      await ehRequest.requestDeleteWatchedTag(watchedTagId: state.tags[tagSetIndex].tagId, tagSetNo: state.currentTagSetNo);
    } on DioException catch (e) {
      log.error('deleteTagFailed'.tr, e.errorMsg);
      snack('deleteTagFailed'.tr, e.errorMsg ?? '', isShort: true);
      state.updateTagState = LoadingState.error;
      updateSafely(['$tagId::${tag.tagId}']);
      return;
    } on EHSiteException catch (e) {
      log.error('deleteTagFailed'.tr, e.message);
      snack('deleteTagFailed'.tr, e.message, isShort: true);
      state.updateTagState = LoadingState.error;
      updateSafely(['$tagId::${tag.tagId}']);
      return;
    } catch (e) {
      log.error('deleteTagFailed'.tr, e.toString());
      snack('deleteTagFailed'.tr, e.toString(), isShort: true);
      state.updateTagState = LoadingState.error;
      updateSafely(['$tagId::${tag.tagId}']);
      return;
    }

    toast('${'deleteTagSuccess'.tr}: ${state.tags[tagSetIndex].tagData.namespace}:${state.tags[tagSetIndex].tagData.key}');
    state.tags.removeAt(tagSetIndex);
    state.tagSets = state.tagSets
        .map((TagSetSummary s) => s.number == state.currentTagSetNo ? s.copyWith(count: state.tags.length) : s)
        .toList();

    state.updateTagState = LoadingState.idle;
    updateSafely([titleId, bodyId]);

    myTagsSetting.refreshOnlineTagSets(state.currentTagSetNo);
  }

  Future<void> _updateTag(WatchedTag tag) async {
    log.info('Update tag:$tag');

    state.updateTagState = LoadingState.loading;
    updateSafely(['$tagId::${tag.tagId}']);

    try {
      await ehRequest.requestUpdateWatchedTag(
        apiuid: userSetting.ipbMemberId.value!,
        apikey: state.apikey,
        tagId: tag.tagId,
        tagColor: color2aRGBString(tag.backgroundColor),
        tagWeight: tag.weight,
        watch: tag.watched,
        hidden: tag.hidden,
      );
    } on DioException catch (e) {
      log.error('updateTagFailed'.tr, e.errorMsg);
      snack('updateTagFailed'.tr, e.errorMsg ?? '', isShort: true);
      state.updateTagState = LoadingState.error;
      updateSafely(['$tagId::${tag.tagId}']);
      return;
    } on EHSiteException catch (e) {
      log.error('updateTagFailed'.tr, e.message);
      snack('updateTagFailed'.tr, e.message, isShort: true);
      state.updateTagState = LoadingState.error;
      updateSafely(['$tagId::${tag.tagId}']);
      return;
    } catch (e) {
      log.error('updateTagFailed'.tr, e.toString());
      snack('updateTagFailed'.tr, e.toString(), isShort: true);
      state.updateTagState = LoadingState.error;
      updateSafely(['$tagId::${tag.tagId}']);
      return;
    }

    int tagIndex = state.tags.indexWhere((element) => element.tagId == tag.tagId);
    if (tagIndex != -1) {
      state.tags[tagIndex] = tag;
    }
    state.updateTagState = LoadingState.idle;

    toast('success'.tr);
    updateSafely(['$tagId::${tag.tagId}']);

    myTagsSetting.refreshOnlineTagSets(state.currentTagSetNo);
  }

  Future<void> _translateTagNamesIfNeeded() async {
    if (tagTranslationService.isReady) {
      for (WatchedTag tagSet in state.tags) {
        TagData? tagData = await tagTranslationService.getTagTranslation(tagSet.tagData.namespace, tagSet.tagData.key);
        if (tagData != null) {
          tagSet.tagData = tagData;
        }
      }
    }
  }
}
