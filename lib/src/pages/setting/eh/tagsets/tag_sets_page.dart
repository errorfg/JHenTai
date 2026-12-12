import 'package:animate_do/animate_do.dart' hide FadeInExtension, FadeOutExtension;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/config/ui_config.dart';
import 'package:jhentai/src/model/tag_set.dart';
import 'package:jhentai/src/pages/setting/eh/tagsets/tag_sets_page_logic.dart';
import 'package:jhentai/src/pages/setting/eh/tagsets/tag_sets_page_state.dart';
import 'package:jhentai/src/setting/my_tags_setting.dart';
import 'package:jhentai/src/setting/style_setting.dart';
import 'package:jhentai/src/utils/iphone_duo.dart';

import '../../../../widget/eh_alert_dialog.dart';
import '../../../../widget/eh_tag_edit_dialog.dart';
import '../../../../widget/eh_wheel_speed_controller.dart';
import '../../../../widget/loading_state_indicator.dart';

class TagSetsPage extends StatelessWidget {
  final TagSetsLogic logic = Get.put<TagSetsLogic>(TagSetsLogic());
  final TagSetsState state = Get.find<TagSetsLogic>().state;

  TagSetsPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildAppBar(context),
      body: _buildBody(context),
      bottomNavigationBar: _buildSelectionBottomBar(context),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    return PreferredSize(
      preferredSize: const Size.fromHeight(kToolbarHeight),
      child: GetBuilder<TagSetsLogic>(
        id: TagSetsLogic.selectionId,
        builder: (_) {
          if (state.selectionMode) {
            final bool allSelected = logic.filteredTags.isNotEmpty &&
                logic.filteredTags.every((WatchedTag t) => state.selectedTagIds.contains(t.tagId));
            return AppBar(
              leading: IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'cancel'.tr,
                onPressed: logic.exitSelectionMode,
              ),
              title: Text('selectedCount'.trParams(<String, String>{'count': '${state.selectedTagIds.length}'})),
              actions: [
                IconButton(
                  icon: Icon(allSelected ? Icons.deselect : Icons.select_all),
                  tooltip: allSelected ? 'clearSelection'.tr : 'selectAll'.tr,
                  onPressed: allSelected ? logic.clearSelection : logic.selectAllFiltered,
                ),
              ],
            );
          }

          return AppBar(
            centerTitle: true,
            title: GetBuilder<TagSetsLogic>(
              id: TagSetsLogic.searchId,
              builder: (_) => state.searchMode
                  ? TextField(
                      controller: state.searchController,
                      autofocus: true,
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'search'.tr,
                        prefixIcon: const Icon(Icons.search, size: 20),
                        contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      onChanged: logic.updateSearchKeyword,
                    )
                  : _buildTitleSelector(context),
            ),
            actions: [
              GetBuilder<TagSetsLogic>(
                id: TagSetsLogic.searchId,
                builder: (_) => IconButton(
                  icon: Icon(state.searchMode ? Icons.close : Icons.search),
                  tooltip: state.searchMode ? 'cancel'.tr : 'search'.tr,
                  onPressed: state.searchMode ? logic.exitSearchMode : logic.enterSearchMode,
                ),
              ),
              GetBuilder<TagSetsLogic>(
                id: TagSetsLogic.tagSetId,
                builder: (_) => state.loadingState == LoadingState.success && !state.searchMode
                    ? IconButton(
                        icon: const Icon(Icons.checklist),
                        tooltip: 'batchManage'.tr,
                        onPressed: logic.enterSelectionMode,
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTitleSelector(BuildContext context) {
    return GetBuilder<TagSetsLogic>(
      id: TagSetsLogic.titleId,
      builder: (_) {
        final ThemeData theme = Theme.of(context);
        final TagSetSummary? current = logic.currentTagSetSummary;
        final String title = current?.name ?? 'myTags'.tr;
        final int? count = state.loadingState == LoadingState.success ? state.tags.length : current?.count;
        final bool isFull = count != null && count >= kTagSetMaxTagCount;
        final Color dotColor = state.currentTagSetBackgroundColor ?? UIConfig.ehWatchedTagDefaultBackGroundColor;

        return InkWell(
          key: const Key('tagSetTitleSelector'),
          borderRadius: BorderRadius.circular(12),
          onTap: state.tagSets.isEmpty || state.loadingState != LoadingState.success ? null : () => _showTagSetManager(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (state.loadingState == LoadingState.success) ...[
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: state.currentTagSetEnable ? dotColor : theme.disabledColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: isFull ? theme.colorScheme.errorContainer : theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$count/$kTagSetMaxTagCount',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: isFull ? theme.colorScheme.onErrorContainer : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
                if (state.tagSets.isNotEmpty) ...[
                  const SizedBox(width: 2),
                  const Icon(Icons.arrow_drop_down, size: 22),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context) {
    return GetBuilder<TagSetsLogic>(
      id: TagSetsLogic.bodyId,
      builder: (_) {
        return LoadingStateIndicator(
          loadingState: state.loadingState,
          errorTapCallback: logic.getCurrentTagSet,
          successWidgetBuilder: () => EHWheelSpeedController(
            controller: state.scrollController,
            child: SafeArea(
              bottom: !isIPhoneDuo && !state.selectionMode,
              child: Column(
                children: [
                  if (!state.currentTagSetEnable) _buildDisabledBanner(context),
                  _buildCategoryFilterBar(context),
                  if (state.searchMode && state.searchKeyword.isNotEmpty) _buildAutoCompleteSuggestions(context),
                  if (logic.filteredTags.isEmpty)
                    Expanded(child: Center(child: Text('noData'.tr)))
                  else
                    Expanded(
                      child: ListView.builder(
                        itemExtent: 64,
                        scrollCacheExtent: const ScrollCacheExtent.pixels(3000),
                        itemCount: logic.filteredTags.length,
                        controller: state.scrollController,
                        itemBuilder: (_, int displayIndex) {
                          WatchedTag tag = logic.filteredTags[displayIndex];
                          return GetBuilder<TagSetsLogic>(
                            id: '${TagSetsLogic.tagId}::${tag.tagId}',
                            // Look up the tag inside the builder: _updateTag replaces
                            // the object in state.tags, and a stale closure here would
                            // keep rendering the pre-update tag.
                            builder: (_) {
                              int index = state.tags.indexWhere((t) => t.tagId == tag.tagId);
                              if (index == -1) {
                                return const SizedBox();
                              }
                              final WatchedTag liveTag = state.tags[index];
                              final bool selected = state.selectedTagIds.contains(liveTag.tagId);
                              return LoadingStateIndicator(
                                loadingState: state.updateTagState,
                                idleWidgetBuilder: () => FadeIn(
                                  child: _Tag(
                                    tag: liveTag,
                                    tagSetBackgroundColor: state.currentTagSetBackgroundColor,
                                    selectionMode: state.selectionMode,
                                    selected: selected,
                                    onTap: state.selectionMode
                                        ? () => logic.toggleSelectTag(liveTag.tagId)
                                        : () => _showTagEditDialog(context, liveTag),
                                    onLongPress: state.selectionMode
                                        ? null
                                        : () => logic.enterSelectionMode(initialTagId: liveTag.tagId),
                                  ),
                                ),
                                errorWidgetSameWithIdle: true,
                              );
                            },
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDisabledBanner(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: theme.colorScheme.secondaryContainer,
      child: Row(
        children: [
          Icon(Icons.visibility_off_outlined, size: 18, color: theme.colorScheme.onSecondaryContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'tagSetDisabledHint'.tr,
              style: TextStyle(fontSize: 13, color: theme.colorScheme.onSecondaryContainer),
            ),
          ),
          TextButton(
            onPressed: () => logic.handleToggleTagSetEnable(state.currentTagSetNo, true),
            child: Text('enable'.tr),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryFilterBar(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        children: [
          _buildFilterChip(
            label: '${'all'.tr} (${state.tags.length})',
            selected: state.categoryFilter == TagSetCategoryFilter.all,
            onTap: () => logic.setCategoryFilter(TagSetCategoryFilter.all),
          ),
          const SizedBox(width: 8),
          _buildFilterChip(
            label: '${'creatorTags'.tr} (${logic.creatorTagCount})',
            selected: state.categoryFilter == TagSetCategoryFilter.creators,
            onTap: () => logic.setCategoryFilter(TagSetCategoryFilter.creators),
          ),
          const SizedBox(width: 8),
          _buildFilterChip(
            label: '${'otherTags'.tr} (${logic.otherTagCount})',
            selected: state.categoryFilter == TagSetCategoryFilter.other,
            onTap: () => logic.setCategoryFilter(TagSetCategoryFilter.other),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip({required String label, required bool selected, required VoidCallback onTap}) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: selected,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      onSelected: (_) => onTap(),
    );
  }

  Widget _buildSelectionBottomBar(BuildContext context) {
    return GetBuilder<TagSetsLogic>(
      id: TagSetsLogic.selectionId,
      builder: (_) {
        if (!state.selectionMode) {
          return const SizedBox.shrink();
        }
        final bool hasSelection = state.selectedTagIds.isNotEmpty;
        final bool canMove = hasSelection && state.tagSets.length > 1;
        return Material(
          elevation: 6,
          color: Theme.of(context).colorScheme.surfaceContainer,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      icon: const Icon(Icons.drive_file_move_outline, size: 18),
                      label: Text('moveToTagSet'.tr),
                      onPressed: canMove ? () => _showBatchMoveTargetDialog(context) : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: Icon(Icons.delete_outline, size: 18, color: hasSelection ? UIConfig.alertColor(context) : null),
                      label: Text(
                        'delete'.tr,
                        style: hasSelection ? TextStyle(color: UIConfig.alertColor(context)) : null,
                      ),
                      onPressed: hasSelection ? () => _confirmBatchDelete(context) : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAutoCompleteSuggestions(BuildContext context) {
    List<WatchedTag> suggestions = logic.autoCompleteSuggestions;
    if (suggestions.isEmpty) {
      return const SizedBox();
    }

    return Material(
      elevation: 4,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 64.0 * 8),
        child: ListView.builder(
          shrinkWrap: true,
          primary: false,
          padding: const EdgeInsets.symmetric(vertical: 4),
          itemCount: suggestions.length,
          itemBuilder: (_, int index) {
            WatchedTag tag = suggestions[index];
            return InkWell(
              onTap: () => logic.applySuggestion(tag),
              child: ListTile(
                dense: true,
                leading: Icon(Icons.subdirectory_arrow_left, size: 18, color: UIConfig.tagSetsPageIconDefaultColor(context)),
                title: Text(
                  tag.tagData.translatedNamespace == null
                      ? '${tag.tagData.namespace}:${tag.tagData.key}'
                      : '${tag.tagData.translatedNamespace}:${tag.tagData.tagName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: tag.tagData.translatedNamespace == null ? null : Text('${tag.tagData.namespace}:${tag.tagData.key}'),
              ),
            );
          },
        ),
      ),
    );
  }

  void _showTagSetManager(BuildContext context) {
    final bool useDialog = !styleSetting.isInMobileLayout;
    final Widget panel = _TagSetManagerPanel(
      logic: logic,
      isDialog: useDialog,
      onCreate: () => _showCreateTagSetDialog(context),
      onRename: (TagSetSummary s) => _showRenameTagSetDialog(context, s),
      onPickColor: (TagSetSummary s) => _showTagSetColorDialog(context, s),
      onToggleEnable: (TagSetSummary s, bool enable) => logic.handleToggleTagSetEnable(s.number, enable),
      onDelete: (TagSetSummary s) => _confirmDeleteTagSet(context, s),
    );

    if (useDialog) {
      showDialog(context: context, builder: (_) => Dialog(child: panel));
    } else {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => panel,
      );
    }
  }

  Future<void> _showCreateTagSetDialog(BuildContext context) async {
    final String? name = await showDialog<String>(
      context: context,
      builder: (_) => _TagSetNameDialog(
        title: 'newTagSet'.tr,
        initialValue: '',
      ),
    );
    if (name != null && name.trim().isNotEmpty) {
      await logic.handleCreateTagSet(name);
    }
  }

  Future<void> _showRenameTagSetDialog(BuildContext context, TagSetSummary tagSet) async {
    final String? name = await showDialog<String>(
      context: context,
      builder: (_) => _TagSetNameDialog(
        title: 'renameTagSet'.tr,
        initialValue: tagSet.name,
      ),
    );
    if (name != null && name.trim().isNotEmpty && name.trim() != tagSet.name) {
      await logic.handleRenameTagSet(tagSet.number, name);
    }
  }

  Future<void> _showTagSetColorDialog(BuildContext context, TagSetSummary tagSet) async {
    final settings = logic.settingsOf(tagSet.number);
    if (settings == null) {
      return;
    }

    final dynamic result = await showDialog(
      context: context,
      builder: (_) => EHTagColorSettingDialog(
        initialColor: settings.color ?? UIConfig.ehWatchedTagDefaultBackGroundColor,
      ),
    );

    if (result == null) {
      return;
    }
    if (result == 'default') {
      await logic.handleUpdateTagSetColor(null, tagSetNo: tagSet.number);
    } else if (result is Color) {
      await logic.handleUpdateTagSetColor(result, tagSetNo: tagSet.number);
    }
  }

  Future<void> _confirmDeleteTagSet(BuildContext context, TagSetSummary tagSet) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => EHDialog(
        title: 'deleteTagSet'.tr,
        content: 'deleteTagSetConfirm'.trParams(<String, String>{'name': tagSet.name}),
      ),
    );
    if (confirmed == true) {
      await logic.handleDeleteTagSet(tagSet.number);
    }
  }

  Future<void> _showBatchMoveTargetDialog(BuildContext context) async {
    final ThemeData theme = Theme.of(context);
    final int moveCount = state.selectedTagIds.length;
    final int? target = await showDialog<int>(
      context: context,
      // Popped by its own context: in the tablet and desktop layouts that of
      // the page belongs to the navigator of the right column.
      builder: (BuildContext dialogContext) => SimpleDialog(
        title: Text('moveTagsToTagSetTitle'.trParams(<String, String>{'count': '$moveCount'})),
        children: [
          for (final TagSetSummary s in state.tagSets)
            if (s.number != state.currentTagSetNo)
              Builder(
                builder: (_) {
                  final int? count = myTagsSetting.onlineTags[s.number]?.count ?? s.count;
                  final int? remaining = count == null ? null : (kTagSetMaxTagCount - count).clamp(0, kTagSetMaxTagCount);
                  final bool insufficient = remaining != null && moveCount > remaining;
                  final String? subtitle = count == null
                      ? null
                      : insufficient
                          ? '$count/$kTagSetMaxTagCount · ${'tagSetCapacityExceeded'.trParams(<String, String>{'remaining': '$remaining'})}'
                          : '$count/$kTagSetMaxTagCount';
                  return ListTile(
                    enabled: !insufficient,
                    title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: subtitle == null
                        ? null
                        : Text(
                            subtitle,
                            style: TextStyle(fontSize: 12, color: insufficient ? theme.colorScheme.error : theme.hintColor),
                          ),
                    onTap: insufficient ? null : () => Navigator.of(dialogContext).pop(s.number),
                  );
                },
              ),
        ],
      ),
    );

    if (target != null) {
      await logic.handleMoveTags(state.selectedTagIds.toList(), target);
    }
  }

  Future<void> _confirmBatchDelete(BuildContext context) async {
    final int count = state.selectedTagIds.length;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => EHDialog(
        title: 'delete'.tr,
        content: 'deleteSelectedTagsConfirm'.trParams(<String, String>{'count': '$count'}),
      ),
    );
    if (confirmed == true) {
      await logic.handleBatchDeleteTags(state.selectedTagIds.toList());
    }
  }

  void _showTagEditDialog(BuildContext context, WatchedTag tag) {
    bool useDialog = !styleSetting.isInMobileLayout;

    Widget dialog = EHTagEditDialog(
      tag: tag,
      tagSetBackgroundColor: state.currentTagSetBackgroundColor,
      currentTagSetNo: state.currentTagSetNo,
      availableTagSets: state.tagSets.length > 1 ? state.tagSets : null,
      showSearchButton: true,
      isDialog: useDialog,
      onConfirm: (_, WatchedTag newTag) {
        int index = logic.state.tags.indexWhere((t) => t.tagId == newTag.tagId);
        if (index != -1) {
          logic.handleUpdateTag(index, newTag);
        }
      },
      onDelete: (WatchedTag deletedTag) {
        int index = logic.state.tags.indexWhere((t) => t.tagId == deletedTag.tagId);
        if (index != -1) {
          logic.deleteTag(index);
        }
      },
      onMoveTagSet: (WatchedTag movedTag, int targetTagSetNo) {
        logic.handleMoveTags(<int>[movedTag.tagId], targetTagSetNo);
      },
    );
    if (useDialog) {
      // showDialog doesn't provide a Material ancestor; the editor content needs one.
      showDialog(context: context, barrierDismissible: true, builder: (_) => Dialog(child: dialog));
    } else {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => SingleChildScrollView(child: dialog),
      );
    }
  }
}

class _TagSetManagerPanel extends StatelessWidget {
  final TagSetsLogic logic;
  final bool isDialog;
  final Future<void> Function() onCreate;
  final Future<void> Function(TagSetSummary) onRename;
  final Future<void> Function(TagSetSummary) onPickColor;
  final Future<void> Function(TagSetSummary, bool) onToggleEnable;
  final Future<void> Function(TagSetSummary) onDelete;

  const _TagSetManagerPanel({
    required this.logic,
    required this.isDialog,
    required this.onCreate,
    required this.onRename,
    required this.onPickColor,
    required this.onToggleEnable,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      // Groups other than the open one can finish loading while this panel is up.
      myTagsSetting.revision.value;
      return _buildPanel(context);
    });
  }

  Widget _buildPanel(BuildContext context) {
    final TagSetsState state = logic.state;
    final ThemeData theme = Theme.of(context);
    final double maxHeight = MediaQuery.of(context).size.height * 0.7;

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 440, maxHeight: maxHeight),
      child: Padding(
        padding: isDialog ? const EdgeInsets.fromLTRB(20, 20, 20, 16) : const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'tagSetManagement'.tr,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                Tooltip(
                  message: state.canCreate ? 'newTagSet'.tr : 'tagSetCreateLimitReached'.tr,
                  child: FilledButton.tonalIcon(
                    icon: const Icon(Icons.add, size: 18),
                    label: Text('newTagSet'.tr),
                    onPressed: state.canCreate
                        ? () {
                            Navigator.of(context).pop();
                            onCreate();
                          }
                        : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: state.tagSets.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (BuildContext itemContext, int index) {
                  final TagSetSummary summary = state.tagSets[index];
                  final bool isCurrent = summary.number == state.currentTagSetNo;
                  final OnlineTagSet? cached = myTagsSetting.onlineTags[summary.number];
                  final settings = logic.settingsOf(summary.number);
                  final bool? enabled = settings?.enabled;
                  final Color dotColor = settings?.color ?? UIConfig.ehWatchedTagDefaultBackGroundColor;
                  final int? count = isCurrent ? state.tags.length : (cached?.count ?? summary.count);
                  final bool isFull = count != null && count >= kTagSetMaxTagCount;

                  final int? creatorCount = isCurrent ? logic.creatorTagCount : cached?.creatorCount;
                  final int? otherCount = isCurrent ? logic.otherTagCount : cached?.otherCount;

                  final List<String> subtitleParts = <String>[];
                  if (count != null) {
                    subtitleParts.add(isFull ? '$count/$kTagSetMaxTagCount · ${'tagSetFull'.tr}' : '$count/$kTagSetMaxTagCount');
                  }
                  if (creatorCount != null && otherCount != null) {
                    subtitleParts.add('${'creatorTags'.tr} $creatorCount · ${'otherTags'.tr} $otherCount');
                  }
                  if (enabled == false) {
                    subtitleParts.add('disabled'.tr);
                  }

                  final bool canDeleteThis = summary.number != 1 &&
                      (isCurrent ? state.canDelete : state.tagSets.length > 1);

                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    selected: isCurrent,
                    selectedTileColor: theme.colorScheme.secondaryContainer.withValues(alpha: 0.35),
                    leading: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: enabled == true ? dotColor : theme.disabledColor,
                        shape: BoxShape.circle,
                        border: Border.all(color: theme.colorScheme.outlineVariant, width: 1),
                      ),
                    ),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            summary.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                              color: enabled == false ? theme.disabledColor : null,
                            ),
                          ),
                        ),
                        if (isCurrent) Icon(Icons.check, size: 18, color: theme.colorScheme.primary),
                      ],
                    ),
                    subtitle: subtitleParts.isEmpty
                        ? null
                        : Text(
                            subtitleParts.join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: isFull ? theme.colorScheme.error : theme.hintColor,
                            ),
                          ),
                    trailing: PopupMenuButton<String>(
                      icon: const Icon(Icons.more_horiz, size: 20),
                      onSelected: (String action) {
                        Navigator.of(context).pop();
                        switch (action) {
                          case 'rename':
                            onRename(summary);
                            break;
                          case 'color':
                            onPickColor(summary);
                            break;
                          case 'toggle':
                            if (enabled != null) {
                              onToggleEnable(summary, !enabled);
                            }
                            break;
                          case 'delete':
                            onDelete(summary);
                            break;
                        }
                      },
                      itemBuilder: (_) => <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'rename',
                          child: Row(
                            children: [
                              const Icon(Icons.edit_outlined, size: 18),
                              const SizedBox(width: 10),
                              Flexible(child: Text('renameTagSet'.tr)),
                            ],
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'color',
                          enabled: settings != null,
                          child: Row(
                            children: [
                              const Icon(Icons.palette_outlined, size: 18),
                              const SizedBox(width: 10),
                              Flexible(child: Text('tagSetDefaultColor'.tr)),
                            ],
                          ),
                        ),
                        if (enabled != null)
                          PopupMenuItem<String>(
                            value: 'toggle',
                            child: Row(
                              children: [
                                Icon(enabled ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18),
                                const SizedBox(width: 10),
                                Flexible(child: Text(enabled ? 'disable'.tr : 'enable'.tr)),
                              ],
                            ),
                          ),
                        if (canDeleteThis) ...[
                          const PopupMenuDivider(),
                          PopupMenuItem<String>(
                            value: 'delete',
                            child: Row(
                              children: [
                                Icon(Icons.delete_outline, size: 18, color: UIConfig.alertColor(context)),
                                const SizedBox(width: 10),
                                Flexible(child: Text('deleteTagSet'.tr, style: TextStyle(color: UIConfig.alertColor(context)))),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      logic.switchTagSet(summary.number);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TagSetNameDialog extends StatefulWidget {
  final String title;
  final String initialValue;

  const _TagSetNameDialog({
    required this.title,
    required this.initialValue,
  });

  @override
  State<_TagSetNameDialog> createState() => _TagSetNameDialogState();
}

class _TagSetNameDialogState extends State<_TagSetNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final String value = _controller.text.trim();
    if (value.isNotEmpty) {
      Navigator.of(context).pop(value);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 32,
        decoration: InputDecoration(hintText: 'tagSetNameHint'.tr),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text('cancel'.tr)),
        TextButton(onPressed: _submit, child: Text('OK'.tr)),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  final WatchedTag tag;
  final Color? tagSetBackgroundColor;
  final bool selectionMode;
  final bool selected;
  final GestureTapCallback? onTap;
  final GestureLongPressCallback? onLongPress;

  const _Tag({
    Key? key,
    required this.tag,
    this.tagSetBackgroundColor,
    this.selectionMode = false,
    this.selected = false,
    this.onTap,
    this.onLongPress,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    Color defaultColor = tag.hidden || tag.weight < 0 ? UIConfig.ehHiddenTagDefaultBackGroundColor : UIConfig.ehWatchedTagDefaultBackGroundColor;
    return Center(
      child: ListTile(
        onTap: onTap,
        onLongPress: onLongPress,
        selected: selectionMode && selected,
        dense: true,
        leading: Icon(
          tag.watched ? Icons.favorite : tag.hidden ? Icons.not_interested : Icons.question_mark,
          color: tag.backgroundColor ?? tagSetBackgroundColor ?? defaultColor,
        ),
        title: Text(
          tag.tagData.translatedNamespace == null
              ? '${tag.tagData.namespace}:${tag.tagData.key}'
              : '${tag.tagData.translatedNamespace}:${tag.tagData.tagName}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: tag.tagData.translatedNamespace == null ? null : Text('${tag.tagData.namespace}:${tag.tagData.key}'),
        trailing: selectionMode
            ? Checkbox(
                value: selected,
                onChanged: (_) => onTap?.call(),
              )
            : Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                ),
                child: Text('${tag.weight}', style: const TextStyle(fontSize: 12)),
              ),
      ),
    );
  }
}

