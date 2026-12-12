import 'package:flutter/cupertino.dart';
import 'package:jhentai/src/database/database.dart';
import 'package:jhentai/src/model/gallery.dart';
import 'package:jhentai/src/model/gallery_tag.dart';

/// E-Hentai / ExHentai enforces a hard cap of 100 tags per tag set.
const int kTagSetMaxTagCount = 100;

/// Namespaces treated as followed creators (explicitly excluding `cosplayer`).
const Set<String> kCreatorTagNamespaces = {'artist', 'group'};

bool isCreatorTagNamespace(String namespace) => kCreatorTagNamespaces.contains(namespace.toLowerCase());

class WatchedTag {
  int tagId;
  TagData tagData;
  bool watched;
  bool hidden;
  Color? backgroundColor;
  int weight;

  WatchedTag({
    required this.tagId,
    required this.tagData,
    required this.watched,
    required this.hidden,
    this.backgroundColor,
    required this.weight,
  });

  bool get isCreatorTag => isCreatorTagNamespace(tagData.namespace);

  WatchedTag copyWith({
    int? tagId,
    TagData? tagData,
    bool? watched,
    bool? hidden,
    Color? backgroundColor,
    int? weight,
  }) {
    return WatchedTag(
      tagId: tagId ?? this.tagId,
      tagData: tagData ?? this.tagData.copyWith(),
      watched: watched ?? this.watched,
      hidden: hidden ?? this.hidden,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      weight: weight ?? this.weight,
    );
  }

  @override
  String toString() {
    return 'TagSet{tagId: $tagId, tagData: $tagData, watched: $watched, hidden: $hidden, backgroundColor: $backgroundColor, weight: $weight}';
  }
}

class TagSetSummary {
  final int number;
  final String name;
  final int? count;

  const TagSetSummary({
    required this.number,
    required this.name,
    this.count,
  });

  bool get isFull => count != null && count! >= kTagSetMaxTagCount;

  int? get remaining => count == null ? null : (kTagSetMaxTagCount - count!).clamp(0, kTagSetMaxTagCount);

  TagSetSummary copyWith({
    int? number,
    String? name,
    int? count,
  }) {
    return TagSetSummary(
      number: number ?? this.number,
      name: name ?? this.name,
      count: count ?? this.count,
    );
  }
}

class OnlineTagSet {
  final int number;
  final String name;
  final bool enable;
  final Color? tagSetBackGroundColor;
  final List<WatchedTag> tags;

  const OnlineTagSet({
    required this.number,
    required this.name,
    required this.enable,
    this.tagSetBackGroundColor,
    required this.tags,
  });

  int get count => tags.length;

  bool get isFull => count >= kTagSetMaxTagCount;

  int get remaining => (kTagSetMaxTagCount - count).clamp(0, kTagSetMaxTagCount);

  int get creatorCount => tags.where((WatchedTag t) => t.isCreatorTag).length;

  int get otherCount => tags.length - creatorCount;
}

class MyTagsPageInfo {
  final int currentTagSetNo;
  final List<TagSetSummary> tagSets;
  final bool tagSetEnable;
  final Color? tagSetBackgroundColor;
  final List<WatchedTag> tags;
  final String apikey;
  final bool canCreate;
  final bool canDelete;

  const MyTagsPageInfo({
    required this.currentTagSetNo,
    required this.tagSets,
    required this.tagSetEnable,
    this.tagSetBackgroundColor,
    required this.tags,
    required this.apikey,
    required this.canCreate,
    required this.canDelete,
  });
}

enum WatchedGalleryFilterKind { all, creators, other, tagSet }

class WatchedGalleryFilter {
  final WatchedGalleryFilterKind kind;
  final int? tagSetNo;

  const WatchedGalleryFilter.all()
      : kind = WatchedGalleryFilterKind.all,
        tagSetNo = null;

  const WatchedGalleryFilter.creators()
      : kind = WatchedGalleryFilterKind.creators,
        tagSetNo = null;

  const WatchedGalleryFilter.other()
      : kind = WatchedGalleryFilterKind.other,
        tagSetNo = null;

  const WatchedGalleryFilter.tagSet(int this.tagSetNo) : kind = WatchedGalleryFilterKind.tagSet;

  bool get isAll => kind == WatchedGalleryFilterKind.all;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is WatchedGalleryFilter && other.kind == kind && other.tagSetNo == tagSetNo;
  }

  @override
  int get hashCode => Object.hash(kind, tagSetNo);
}

class WatchedGalleryMatch {
  final List<WatchedTag> matchedCreatorTags;
  final List<WatchedTag> matchedOtherTags;
  final Set<int> matchedTagSetNos;

  const WatchedGalleryMatch({
    required this.matchedCreatorTags,
    required this.matchedOtherTags,
    required this.matchedTagSetNos,
  });

  bool get hasCreatorMatch => matchedCreatorTags.isNotEmpty;

  bool get hasOtherMatch => matchedOtherTags.isNotEmpty;

  bool get hasAnyMatch => hasCreatorMatch || hasOtherMatch;

  bool matches(WatchedGalleryFilter filter) {
    switch (filter.kind) {
      case WatchedGalleryFilterKind.all:
        return true;
      case WatchedGalleryFilterKind.creators:
        return hasCreatorMatch;
      case WatchedGalleryFilterKind.other:
        // Inclusive matching: any gallery matching a watched non-creator tag is included.
        return hasOtherMatch;
      case WatchedGalleryFilterKind.tagSet:
        return filter.tagSetNo != null && matchedTagSetNos.contains(filter.tagSetNo);
    }
  }
}

/// Evaluates which watched tags across enabled [onlineTags] match [gallery].
WatchedGalleryMatch matchWatchedGalleryWithTagSets(
  Gallery gallery,
  Map<int, OnlineTagSet> onlineTags,
) {
  final List<WatchedTag> matchedCreators = <WatchedTag>[];
  final List<WatchedTag> matchedOthers = <WatchedTag>[];
  final Set<int> matchedTagSetNos = <int>{};

  if (gallery.tags.isEmpty || onlineTags.isEmpty) {
    return const WatchedGalleryMatch(
      matchedCreatorTags: <WatchedTag>[],
      matchedOtherTags: <WatchedTag>[],
      matchedTagSetNos: <int>{},
    );
  }

  // Build normalized gallery tag lookup: (namespace -> set of lowercase keys).
  final Map<String, Set<String>> galleryTagKeysByNs = <String, Set<String>>{};
  gallery.tags.forEach((String ns, List<GalleryTag> list) {
    final String normNs = ns.toLowerCase();
    final Set<String> keys = galleryTagKeysByNs.putIfAbsent(normNs, () => <String>{});
    for (final GalleryTag gt in list) {
      final String tagNs = gt.tagData.namespace.toLowerCase();
      if (tagNs != normNs) {
        galleryTagKeysByNs.putIfAbsent(tagNs, () => <String>{}).add(gt.tagData.key.toLowerCase());
      }
      keys.add(gt.tagData.key.toLowerCase());
    }
  });

  for (final MapEntry<int, OnlineTagSet> entry in onlineTags.entries) {
    final OnlineTagSet tagSet = entry.value;
    if (!tagSet.enable) {
      continue;
    }
    for (final WatchedTag watchedTag in tagSet.tags) {
      if (!watchedTag.watched) {
        continue;
      }
      final String ns = watchedTag.tagData.namespace.toLowerCase();
      final String key = watchedTag.tagData.key.toLowerCase();
      final Set<String>? keys = galleryTagKeysByNs[ns];
      if (keys == null || !keys.contains(key)) {
        continue;
      }

      matchedTagSetNos.add(entry.key);
      if (isCreatorTagNamespace(ns)) {
        matchedCreators.add(watchedTag);
      } else {
        matchedOthers.add(watchedTag);
      }
    }
  }

  return WatchedGalleryMatch(
    matchedCreatorTags: matchedCreators,
    matchedOtherTags: matchedOthers,
    matchedTagSetNos: matchedTagSetNos,
  );
}
