import 'dart:async';
import 'dart:convert';

import 'package:animate_do/animate_do.dart' hide FadeInExtension, FadeOutExtension;
import 'package:blur/blur.dart';
import 'package:flutter/material.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/service/jm_reading_service.dart';
import 'package:jhentai/src/widget/series_chapter_dialog.dart';
import 'package:jhentai/src/network/tachi/tachi_source.dart';
import 'package:jhentai/src/network/wnacg_series.dart';
import 'package:jhentai/src/config/ui_config.dart';
import 'package:jhentai/src/extension/widget_extension.dart';
import 'package:jhentai/src/model/gallery.dart';
import 'package:jhentai/src/model/gallery_tag.dart';
import 'package:jhentai/src/setting/preference_setting.dart';
import 'package:jhentai/src/setting/style_setting.dart';
import 'package:waterfall_flow/waterfall_flow.dart';

import '../consts/locale_consts.dart';
import '../utils/date_util.dart';
import 'eh_image.dart';
import 'eh_tag.dart';
import 'eh_gallery_category_tag.dart';
import '../database/dao/gallery_history_dao.dart';
import '../model/gallery_history_model.dart';
import '../service/read_progress_service.dart';

typedef CardCallback = FutureOr<void> Function(Gallery gallery);
typedef CardContextMenuCallback = void Function(Gallery gallery, Offset position);

class EHGalleryListCard extends StatelessWidget {
  final Gallery gallery;
  final bool downloaded;
  final ListMode listMode;
  final CardCallback handleTapCard;
  final CardContextMenuCallback? handleLongPressCard;
  final CardContextMenuCallback? handleSecondaryTapCard;
  final bool withTags;

  const EHGalleryListCard({
    Key? key,
    required this.gallery,
    required this.downloaded,
    required this.listMode,
    required this.handleTapCard,
    this.withTags = true,
    this.handleLongPressCard,
    this.handleSecondaryTapCard,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => handleTapCard(gallery),
      onLongPressStart: handleLongPressCard == null ? null : (details) => handleLongPressCard!(gallery, details.globalPosition),
      onSecondaryTapDown: handleSecondaryTapCard == null ? null : (details) => handleSecondaryTapCard!(gallery, details.globalPosition),
      child: FadeIn(
        duration: const Duration(milliseconds: 100),
        child: SizedBox(
          height: withTags ? UIConfig.galleryCardHeight : UIConfig.galleryCardHeightWithoutTags,
          child: listMode == ListMode.flat || listMode == ListMode.flatWithoutTags ? buildFlatGalleryCard(context) : buildRoundGalleryCard(context),
        ),
      ),
    );
  }

  Widget buildRoundGalleryCard(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: UIConfig.backGroundColor(context),
        boxShadow: [
          BoxShadow(
            color: UIConfig.galleryCardShadowColor(context),
            blurRadius: 3,
            offset: const Offset(2, 2),
          )
        ],
        borderRadius: BorderRadius.circular(15),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: buildFlatGalleryCard(context),
      ),
    );
  }

  Widget buildFlatGalleryCard(BuildContext context) {
    List<Widget> children = [
      buildGalleryCardCover(context),
      Expanded(
        child: buildGalleryCardInfo(context).paddingOnly(left: 6, right: 10, top: 6, bottom: 5),
      ),
    ];

    if (styleSetting.moveCover2RightSide.isTrue) {
      children = children.reversed.toList();
    }

    Widget child = ColoredBox(
      color: UIConfig.backGroundColor(context),
      child: Row(children: children),
    );

    if (gallery.blockedByLocalRules) {
      child = Blur(
        blur: 8,
        blurColor: UIConfig.backGroundColor(context),
        colorOpacity: 0.7,
        child: child,
        overlay: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.cancel_outlined, size: UIConfig.galleryCardFilteredIconSize, color: UIConfig.onBackGroundColor(context)),
            Text('filtered'.tr, style: TextStyle(color: UIConfig.onBackGroundColor(context))),
          ],
        ),
      );
    }

    return child;
  }

  Widget buildGalleryCardCover(BuildContext context) {
    return EHImage(
      galleryImage: gallery.cover,
      containerColor: UIConfig.galleryCardBackGroundColor(context),
      containerHeight: withTags ? UIConfig.galleryCardHeight : UIConfig.galleryCardHeightWithoutTags,
      containerWidth: withTags ? UIConfig.galleryCardCoverWidth : UIConfig.galleryCardCoverWidthWithoutTags,
      heroTag: gallery.blockedByLocalRules ? null : gallery.cover,
      fit: BoxFit.fitWidth,
    );
  }

  Widget buildGalleryCardInfo(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildGalleryCardInfoHeader(context),
        if (withTags && gallery.tags.isNotEmpty) buildGalleryCardTagWaterFlow(context),
        buildGalleryInfoFooter(context),
      ],
    );
  }

  Widget buildGalleryCardInfoHeader(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          gallery.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: UIConfig.galleryCardTitleSize, height: 1.2),
        ),
        if (gallery.uploader != null)
          Text(
            gallery.uploader!,
            style: TextStyle(fontSize: UIConfig.galleryCardTextSize, color: UIConfig.galleryCardTextColor(context)),
          ).marginOnly(top: 2),
      ],
    );
  }

  Widget buildGalleryCardTagWaterFlow(BuildContext context) {
    List<GalleryTag> mergedList = [];
    gallery.tags.forEach((namespace, galleryTags) {
      mergedList.addAll(galleryTags);
    });
    mergedList.sort((a, b) {
      bool aWatched = a.backgroundColor != null;
      bool bWatched = b.backgroundColor != null;
      if (aWatched && !bWatched) {
        return -1;
      } else if (!aWatched && bWatched) {
        return 1;
      } else {
        return 0;
      }
    });

    return SizedBox(
      height: UIConfig.galleryCardTagsHeight,
      child: WaterfallFlow.builder(
        scrollDirection: Axis.horizontal,

        /// disable keepScrollOffset because we used [PageStorageKey], which leads to a conflict with this WaterfallFlow
        controller: ScrollController(keepScrollOffset: false),
        gridDelegate: const SliverWaterfallFlowDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
        ),
        itemCount: mergedList.length,
        itemBuilder: (_, int index) => EHTag(tag: mergedList[index]),
      ).enableMouseDrag(withScrollBar: false),
    );
  }

  Widget buildGalleryInfoFooter(BuildContext context) {
    // A multi-chapter JM album or Tachiyomi manga shows how far it has been read.
    if (gallery.galleryUrl.isJM) {
      return SeriesProgressBuilder(
        reading: jmReadingService,
        seriesId: gallery.galleryUrl.jmChapterId,
        builder: (BuildContext context, SeriesProgress? album) => _buildGalleryInfoFooter(context, album),
      );
    }
    if (gallery.galleryUrl.isTachi) {
      return SeriesProgressBuilder(
        reading: tachiReadingService,
        seriesId: TachiSource.idOf(gallery.galleryUrl.tachiMangaUrl),
        builder: (BuildContext context, SeriesProgress? album) => _buildGalleryInfoFooter(context, album),
      );
    }
    // So does a wnacg collection once it has been opened; any other wnacg
    // gallery has no such record and shows its own progress.
    if (gallery.galleryUrl.isWN) {
      return SeriesProgressBuilder(
        reading: wnacgReadingService,
        seriesId: gallery.galleryUrl.gid,
        builder: (BuildContext context, SeriesProgress? album) => _buildGalleryInfoFooter(context, album),
      );
    }
    return _buildGalleryInfoFooter(context, null);
  }

  Widget _buildGalleryInfoFooter(BuildContext context, SeriesProgress? album) {
    Widget? timeWidget = _buildTime(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            EHGalleryCategoryTag(category: gallery.category),
            Expanded(child: album == null ? const SizedBox() : _buildAlbumPosition(context, album)),
            (album == null ? _buildReadingProgress(context) : _buildProgressRing(context, album.fraction)).marginOnly(right: 8),
            if (downloaded) _buildDownloadIcon(context).marginOnly(right: 4),
            if (gallery.isFavorite) _buildFavoriteIcon().marginOnly(right: 4),
            if (gallery.language != null) _buildLanguage(context).marginOnly(right: 4),
            if (gallery.pageCount != null)
              _buildPageCount(context)
            else if (gallery.chapterCount != null)
              _buildChapterCount(context),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildRatingBar(context),
            timeWidget ?? const SizedBox.shrink(),
          ],
        ),
      ],
    );
  }

  Widget _buildRatingBar(BuildContext context) {
    return RatingBar.builder(
      unratedColor: UIConfig.galleryRatingStarUnRatedColor(context),
      initialRating: gallery.rating,
      itemCount: 5,
      allowHalfRating: true,
      itemSize: 16,
      ignoreGestures: true,
      itemBuilder: (context, _) => Icon(
        Icons.star,
        color: gallery.hasRated ? UIConfig.galleryRatingStarRatedColor(context) : UIConfig.galleryRatingStarColor,
      ),
      onRatingUpdate: (rating) {},
    );
  }

  Widget _buildReadingProgress(BuildContext context) {
    return GetBuilder<ReadProgressService>(
      init: Get.find<ReadProgressService>(),
      id: '${ReadProgressService.readProgressUpdateId}::${gallery.galleryUrl.contentKey}',
      builder: (_) {
        return FutureBuilder<(int, int?)>(
          future: _getReadProgressAndPageCount(),
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const SizedBox.shrink();
            }

            final (readIndex, pageCount) = snapshot.data ?? (0, null);

            // Don't show indicator if no progress
            if (readIndex == 0) {
              return const SizedBox.shrink();
            }

            double progress = pageCount != null && pageCount > 0 ? ((readIndex + 1) / pageCount).clamp(0.0, 1.0) : 0.0;

            return _buildProgressRing(context, progress);
          },
        );
      },
    );
  }

  Widget _buildProgressRing(BuildContext context, double progress) {
    return SizedBox(
      width: UIConfig.galleryCardReadProgressIndicatorSize,
      height: UIConfig.galleryCardReadProgressIndicatorSize,
      child: CircularProgressIndicator(
        value: progress,
        strokeWidth: 2,
        backgroundColor: UIConfig.galleryCardTextColor(context).withValues(alpha: 0.2),
        valueColor: AlwaysStoppedAnimation<Color>(UIConfig.galleryCardTextColor(context)),
      ),
    );
  }

  /// The chapter the ring stands for, e.g. `143/237 · P15/30`.
  Widget _buildAlbumPosition(BuildContext context, JmAlbumProgress album) {
    final Color color = UIConfig.galleryCardTextColor(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Icon(Icons.format_list_numbered, size: 11, color: color),
        const SizedBox(width: 2),
        Flexible(
          child: Text(
            album.positionText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: UIConfig.galleryCardTextSize, color: color),
          ),
        ),
      ],
    ).marginOnly(left: 6, right: 6);
  }

  Future<(int, int?)> _getReadProgressAndPageCount() async {
    final readIndex = await readProgressService.getReadProgressOf(gallery.galleryUrl);
    int? pageCount = gallery.pageCount;
    if (pageCount == null && readIndex > 0) {
      final history = await GalleryHistoryDao.selectByGid(gallery.galleryUrl.storageGid);
      if (history != null) {
        pageCount = GalleryHistoryModel.fromJson(jsonDecode(history.jsonBody)).pageCount;
      }
    }
    return (readIndex, pageCount);
  }

  Widget _buildDownloadIcon(BuildContext context) => Icon(Icons.downloading, size: 11, color: UIConfig.galleryCardTextColor(context));

  Widget _buildFavoriteIcon() => Icon(Icons.favorite, size: 11, color: UIConfig.favoriteTagColor[gallery.favoriteTagIndex!]);

  Text _buildPageCount(BuildContext context) =>
      Text(gallery.pageCount.toString() + 'P', style: TextStyle(fontSize: UIConfig.galleryCardTextSize, color: UIConfig.galleryCardTextColor(context)));

  /// Of a wnacg collection, in place of the pages it does not have.
  Text _buildChapterCount(BuildContext context) => Text(
        'chapterCountShort'.trParams(<String, String>{'count': gallery.chapterCount.toString()}),
        style: TextStyle(fontSize: UIConfig.galleryCardTextSize, color: UIConfig.galleryCardTextColor(context)),
      );

  Text _buildLanguage(BuildContext context) {
    return Text(
      LocaleConsts.language2Abbreviation[gallery.language] ?? '',
      style: TextStyle(fontSize: UIConfig.galleryCardTextSize, color: UIConfig.galleryCardTextColor(context)),
    );
  }

  Widget? _buildTime(BuildContext context) {
    String publishTime = gallery.publishTime.trim();
    if (publishTime.isEmpty) {
      return null;
    }

    String displayTime;
    try {
      displayTime = preferenceSetting.showUtcTime.isTrue
          ? publishTime
          : DateUtil.transformUtc2LocalTimeString(publishTime);
    } catch (_) {
      return null;
    }

    return Text(
      displayTime,
      style: TextStyle(
          fontSize: UIConfig.galleryCardTextSize,
          color: UIConfig.galleryCardTextColor(context),
          decoration: gallery.isExpunged ? TextDecoration.lineThrough : null),
    );
  }
}
