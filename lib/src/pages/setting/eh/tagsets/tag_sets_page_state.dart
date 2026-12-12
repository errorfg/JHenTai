import 'package:flutter/material.dart';
import 'package:jhentai/src/mixin/scroll_to_top_state_mixin.dart';
import 'package:jhentai/src/model/tag_set.dart';
import 'package:jhentai/src/widget/loading_state_indicator.dart';

enum TagSetCategoryFilter { all, creators, other }

class TagSetsState with Scroll2TopStateMixin {
  int currentTagSetNo = 1;

  List<TagSetSummary> tagSets = <TagSetSummary>[];
  List<WatchedTag> tags = <WatchedTag>[];

  bool currentTagSetEnable = true;
  Color? currentTagSetBackgroundColor;
  String apikey = '';
  bool canCreate = false;
  bool canDelete = false;

  LoadingState loadingState = LoadingState.idle;
  LoadingState updateTagSetState = LoadingState.idle;
  LoadingState updateTagState = LoadingState.idle;

  final TextEditingController searchController = TextEditingController();
  bool searchMode = false;
  String searchKeyword = '';

  TagSetCategoryFilter categoryFilter = TagSetCategoryFilter.all;
  bool selectionMode = false;
  final Set<int> selectedTagIds = <int>{};
}
