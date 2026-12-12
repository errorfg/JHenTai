import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:jhentai/src/extension/widget_extension.dart';
import 'package:jhentai/src/mixin/scroll_status_listener.dart';
import 'package:jhentai/src/mixin/scroll_status_listener_state.dart';
import 'package:jhentai/src/mixin/window_widget_mixin.dart';
import 'package:jhentai/src/model/read_page_info.dart';
import 'package:jhentai/src/model/tap_zone_config.dart';
import 'package:jhentai/src/pages/read/layout/horizontal_list/horizontal_list_layout.dart';
import 'package:jhentai/src/pages/read/layout/horizontal_page/horizontal_page_layout.dart';
import 'package:jhentai/src/pages/read/read_page_logic.dart';
import 'package:jhentai/src/pages/read/read_page_state.dart';
import 'package:jhentai/src/service/super_resolution_service.dart';
import 'package:jhentai/src/widget/eh_mouse_button_listener.dart';
import 'package:jhentai/src/widget/tap_zone_guide_overlay.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:window_manager/window_manager.dart';

import '../../config/ui_config.dart';
import '../../service/gallery_download_service.dart';
import '../../setting/keyboard_shortcut_setting.dart';
import '../../setting/read_setting.dart';
import '../../model/gallery_image.dart';
import '../../utils/iphone_duo.dart';
import '../../utils/route_util.dart';
import '../../utils/screen_size_util.dart';
import '../../widget/eh_image.dart';
import '../../widget/eh_keyboard_listener.dart';
import '../../widget/eh_read_page_stack.dart';
import '../../widget/eh_thumbnail.dart';
import '../../widget/eh_wheel_speed_controller_for_read_page.dart';
import '../../widget/loading_state_indicator.dart';
import 'layout/horizontal_double_column/horizontal_double_column_layout.dart';
import 'layout/vertical_list/vertical_list_layout.dart';

class ReadPage extends StatefulWidget {
  const ReadPage({super.key});

  @override
  State<ReadPage> createState() => _ReadPageState();
}

class _ReadPageState extends State<ReadPage> with ScrollStatusListener, WindowListener, WindowWidgetMixin {
  final ReadPageLogic logic = Get.put<ReadPageLogic>(ReadPageLogic());
  final ReadPageState state = Get.find<ReadPageLogic>().state;

  @override
  ScrollStatusListerState get scrollStatusListerState => state;

  @override
  Brightness? get titleBarBrightness => Brightness.dark;

  @override
  Color? get titleBarColor => Colors.black;

  @override
  double get fullScreenTopPadding => 0;

  @override
  Widget build(BuildContext context) {
    Widget child = AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
        statusBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Obx(
        () => EHMouseButtonListener(
          mouseHandlers: keyboardShortcutSetting.buildMouseHandlerMap(
            onToNext: logic.toNext,
            onToPrev: logic.toPrev,
            onToLeft: logic.toLeft,
            onToRight: logic.toRight,
            onBack: backRoute,
            onToggleMenu: logic.toggleMenu,
            onToggleFirstPageAlone: logic.handleM,
            onToggleFullScreen: toggleFullScreen,
          ),
          child: EHKeyboardListener(
            focusNode: state.focusNode,
            keyHandlers: {
              LogicalKeyboardKey.escape: backRoute,
              ...keyboardShortcutSetting.buildHandlerMap(
                onToNext: logic.toNext,
                onToPrev: logic.toPrev,
                onToLeft: logic.toLeft,
                onToRight: logic.toRight,
                onBack: backRoute,
                onToggleMenu: logic.toggleMenu,
                onToggleFirstPageAlone: logic.handleM,
                onToggleFullScreen: toggleFullScreen,
              ),
            },
            child: DefaultTextStyle(
              style: DefaultTextStyle.of(context).style.copyWith(
                    color: UIConfig.readPageForeGroundColor,
                    fontSize: 12,
                    decoration: TextDecoration.none,
                  ),
              child: Container(
                color: Colors.black,
                child: Stack(
                  children: [
                    EHReadPageStack(
                      children: [
                        buildGestureRegion(),
                        buildLayout(),
                        GetBuilder<ReadPageLogic>(
                          id: logic.guideOverlayId,
                          builder: (_) => state.showTapZoneGuide
                              ? TapZoneGuideOverlay(onDismiss: logic.dismissTapZoneGuide)
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                    buildRightBottomInfo(context),
                    buildNextBookButton(context),
                    buildPreviousBookLoading(context),
                    buildTopMenu(context),
                    buildBottomMenu(context),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return GetBuilder<ReadPageLogic>(
      id: logic.pageId,
      builder: (_) {
        if (readSetting.enableImmersiveMode.isFalse) {
          return buildWindow(child: child);
        }
        return child;
      },
    );
  }

  @override
  Widget buildWindow({required Widget child}) {
    return GetPlatform.isWindows
        ? buildWindowsTitle(child)
        : GetPlatform.isLinux
            ? buildLinuxTitle(child)
            : GetPlatform.isMacOS
                ? buildMaxOSTitle(child)
                : child;
  }

  /// Main region to display images
  Widget buildLayout() {
    Widget child = GetBuilder<ReadPageLogic>(
      id: logic.layoutId,
      builder: (_) {
        return LayoutBuilder(
          builder: (context, constraints) {
            logic.clearImageContainerSized();
            state.displayRegionSize = Size(constraints.maxWidth, constraints.maxHeight);

            if (logic.effectiveReadDirection == ReadDirection.top2bottomList) {
              return VerticalListLayout();
            }
            if (logic.isInListReadDirection) {
              return HorizontalListLayout();
            }
            if (logic.isInDoubleColumnReadDirection) {
              return HorizontalDoubleColumnLayout();
            }
            return HorizontalPageLayout();
          },
        );
      },
    );

    return wrapScrollListener(child);
  }

  /// right-bottom info
  Widget buildRightBottomInfo(BuildContext context) {
    return Positioned(
      bottom: 0,
      right: 0,
      child: Obx(
        () {
          if (readSetting.showStatusInfo.isFalse) {
            return const SizedBox();
          }

          Widget child = DefaultTextStyle(
            style: DefaultTextStyle.of(context).style.copyWith(
                  color: UIConfig.readPageForeGroundColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  decoration: TextDecoration.none,
                ),
            child: Container(
              decoration: BoxDecoration(
                color: UIConfig.readPageRightBottomRegionColor,
                borderRadius: const BorderRadius.only(topLeft: Radius.circular(8)),
              ),
              alignment: Alignment.center,

              // Out of an inset at the right edge, such as a display cutout.
              // iPhone Duo's is its vertical bar, which is clear down here.
              padding: EdgeInsets.only(
                right: isIPhoneDuo ? 32 : max(32, MediaQuery.paddingOf(context).right + 8),
                bottom: 1,
                top: 3,
                left: 6,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _buildPageNoInfo().marginOnly(right: 10),
                  _buildCurrentTime().marginOnly(right: 10),
                  if (!GetPlatform.isDesktop) _buildBatteryLevel(),
                ],
              ),
            ),
          );

          return GetBuilder<ReadPageLogic>(
            id: logic.rightBottomInfoId,
            builder: (_) => state.isMenuOpen ? child.fadeOut() : child.fadeIn(),
          );
        },
      ),
    );
  }

  Widget _buildPageNoInfo() {
    return GetBuilder<ReadPageLogic>(
      id: logic.pageNoId,
      builder: (_) => Text('${logic.pageNumberOf(state.currentImageIndex)}/${logic.currentSegment.pageCount}'),
    );
  }

  Widget _buildCurrentTime() {
    return GetBuilder<ReadPageLogic>(
      id: logic.currentTimeId,
      builder: (_) => Text(DateFormat('HH:mm').format(DateTime.now())),
    );
  }

  Widget _buildBatteryLevel() {
    return GetBuilder<ReadPageLogic>(
      id: logic.batteryId,
      builder: (_) => Text('${state.batteryLevel}%'),
    );
  }

  /// gesture for turn page and pop menu
  Widget buildGestureRegion() {
    return GetBuilder<ReadPageLogic>(
      id: logic.tapZoneId,
      builder: (_) {
        TapZoneConfig config = readSetting.tapZoneConfig;
        List<int> columnFlex = [
          config.leftColumnWidthRatio,
          config.middleColumnWidthRatio,
          config.rightColumnWidthRatio,
        ];
        List<int> rowFlex = [
          config.topRowHeightRatio,
          config.middleRowHeightRatio,
          config.bottomRowHeightRatio,
        ];
        Widget buildCell(int index) => Expanded(
              flex: columnFlex[index % 3],
              child: GestureDetector(
                onTap: () => logic.handleTapZone(index),
                behavior: HitTestBehavior.opaque,
              ),
            );

        return Column(
          children: [
            for (int row = 0; row < 3; row++)
              Expanded(
                flex: rowFlex[row],
                child: Row(
                  children: [
                    for (int col = 0; col < 3; col++) buildCell(row * 3 + col),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  /// top menu
  Widget buildTopMenu(BuildContext context) {
    return GetBuilder<ReadPageLogic>(
      id: logic.topMenuId,
      builder: (_) {
        // Slide the whole app bar (leading/title/actions together) in from the
        // top instead of animating its height. Growing the height only animates
        // the middle/trailing slots; the leading is laid out at full toolbar
        // height and pops in place.
        final double menuHeight = UIConfig.appBarHeight + context.mediaQuery.padding.top;
        return AnimatedPositioned(
          duration: const Duration(milliseconds: 200),
          curve: Curves.ease,
          top: state.isMenuOpen ? 0 : -menuHeight,
          height: menuHeight,
          width: fullScreenWidth,
          child: AppBar(
            backgroundColor: UIConfig.readPageMenuColor,
            title: Text(logic.currentSegment.info.galleryTitle, style: const TextStyle(color: UIConfig.readPageButtonColor)),
            leading: const BackButton(color: UIConfig.readPageButtonColor),
            actions: [
              if (logic.hasSiblingBooks) ...[
                IconButton(
                  tooltip: logic.previousSiblingLabel,
                  icon: const Icon(Icons.skip_previous, color: UIConfig.readPageButtonColor),
                  onPressed: logic.openingSibling || logic.loadingPreviousBook ? null : () => logic.openSiblingBook(next: false),
                ),
                IconButton(
                  tooltip: logic.nextSiblingLabel,
                  icon: const Icon(Icons.skip_next, color: UIConfig.readPageButtonColor),
                  onPressed: logic.openingSibling || logic.loadingPreviousBook ? null : () => logic.openSiblingBook(next: true),
                ),
              ],
              if (logic.canUseRealtimeSr)
                IconButton(
                  key: const Key('realtimeSrToggle'),
                  tooltip: '${'realtimeSr'.tr} (${'experimental'.tr})',
                  icon: Icon(
                    logic.realtimeSrOn ? Icons.hd : Icons.hd_outlined,
                    color: logic.realtimeSrOn ? UIConfig.readPageActiveButtonColor(context) : UIConfig.readPageButtonColor,
                  ),
                  onPressed: logic.toggleRealtimeSr,
                ),
              if (GetPlatform.isDesktop &&
                  state.readPageInfo.gid != null &&
                  (state.readPageInfo.mode == ReadMode.downloaded || state.readPageInfo.mode == ReadMode.archive) &&
                  state.readPageInfo.useSuperResolution)
                TextButton(
                  child: GetBuilder<SuperResolutionService>(
                    id: '${SuperResolutionService.superResolutionId}::${state.readPageInfo.gid}',
                    builder: (_) => Text(
                      'AI' + logic.getSuperResolutionProgress(),
                      style: TextStyle(
                        fontSize: 18,
                        color: state.useSuperResolution ? UIConfig.readPageActiveButtonColor(context) : UIConfig.readPageButtonColor,
                      ),
                    ),
                  ),
                  onPressed: logic.handleTapSuperResolutionButton,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(56, 56),
                  ),
                ),
              Obx(() {
                if (!logic.isInDoubleColumnReadDirection) {
                  return const SizedBox();
                }
                return ElevatedButton(
                  child: Icon(
                    Icons.looks_one,
                    color: state.displayFirstPageAlone ? UIConfig.readPageActiveButtonColor(context) : UIConfig.readPageButtonColor,
                    // ElevatedButton M3 default iconSize (18) shrinks a bare child Icon; pin size explicitly
                    size: 24,
                  ),
                  onPressed: logic.toggleDisplayFirstPageAlone,
                  style: ElevatedButton.styleFrom(
                    elevation: 0,
                    padding: const EdgeInsets.all(0),
                    surfaceTintColor: Colors.transparent,
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    minimumSize: const Size(56, 56),
                  ),
                );
              }),
              // Phones and tablets lock the brightness here; desktops,
              // where there is none to lock, turn pages by themselves.
              if (GetPlatform.isMobile)
                Obx(
                  () => ElevatedButton(
                    key: const Key('brightnessLockButton'),
                    child: Icon(
                      readSetting.enableCustomReadBrightness.isTrue ? Icons.brightness_high : Icons.brightness_auto,
                      size: 24,
                      color: readSetting.enableCustomReadBrightness.isTrue ? UIConfig.readPageActiveButtonColor(context) : UIConfig.readPageButtonColor,
                    ),
                    onPressed: logic.toggleBrightnessLock,
                    style: ElevatedButton.styleFrom(
                      elevation: 0,
                      padding: const EdgeInsets.all(0),
                      surfaceTintColor: Colors.transparent,
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      minimumSize: const Size(56, 56),
                    ),
                  ),
                )
              else
              GetBuilder<ReadPageLogic>(
                id: logic.autoModeId,
                builder: (_) => ElevatedButton(
                  child: Icon(Icons.schedule, size: 24, color: state.autoMode ? UIConfig.readPageActiveButtonColor(context) : UIConfig.readPageButtonColor),
                  onPressed: logic.toggleAutoMode,
                  style: ElevatedButton.styleFrom(
                    elevation: 0,
                    padding: const EdgeInsets.all(0),
                    surfaceTintColor: Colors.transparent,
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    minimumSize: const Size(56, 56),
                  ),
                ),
              ),
              if (readSetting.enableBottomMenu.isFalse)
                ElevatedButton(
                  child: const Icon(Icons.settings, size: 24, color: UIConfig.readPageButtonColor),
                  onPressed: () => logic.openReadSetting(context),
                  style: ElevatedButton.styleFrom(
                    elevation: 0,
                    padding: const EdgeInsets.all(0),
                    surfaceTintColor: Colors.transparent,
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    minimumSize: const Size(56, 56),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// bottom menu
  Widget buildBottomMenu(BuildContext context) {
    return GetBuilder<ReadPageLogic>(
      id: logic.bottomMenuId,
      builder: (_) => Obx(
        () => AnimatedPositioned(
          duration: const Duration(milliseconds: 200),
          curve: Curves.ease,
          bottom: state.isMenuOpen
              ? 0
              : (readSetting.showThumbnails.isTrue ? -UIConfig.readPageBottomThumbnailsRegionHeight : 0) -
                  UIConfig.readPageBottomSliderHeight -
                  (readSetting.enableBottomMenu.isTrue ? UIConfig.readPageBottomActionHeight : 0) -
                  max(MediaQuery.of(context).viewPadding.bottom, UIConfig.readPageBottomSpacingHeight),
          left: 0,
          right: 0,
          child: ColoredBox(
            color: UIConfig.readPageMenuColor,

            // The background runs edge to edge; what is in the menu stays out
            // of the side insets (not iPhone Duo's, see the page number).
            child: SafeArea(
              top: false,
              bottom: false,
              left: !isIPhoneDuo,
              right: !isIPhoneDuo,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (readSetting.showThumbnails.isTrue) Offstage(offstage: !state.isMenuOpen, child: _buildThumbnails(context)),
                  _buildSlider(),
                  if (readSetting.enableBottomMenu.isTrue) _buildBottomAction(),
                  SizedBox(height: max(MediaQuery.of(context).viewPadding.bottom, UIConfig.readPageBottomSpacingHeight)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildThumbnails(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: UIConfig.readPageBottomThumbnailsRegionHeight,
      child: Obx(
        () => EHWheelSpeedControllerForReadPage(
          scrollOffsetController: state.thumbnailsScrollOffsetController,
          stopScrollWhenCtrlPressed: false,
          child: ScrollablePositionedList.separated(
            scrollDirection: Axis.horizontal,
            reverse: logic.isInRight2LeftDirection,
            physics: const ClampingScrollPhysics(),
            minCacheExtent: 1 * fullScreenWidth,
            initialScrollIndex: state.initialIndex,
            itemCount: state.pageCount,
            itemScrollController: state.thumbnailsScrollController,
            itemPositionsListener: state.thumbnailPositionsListener,
            scrollOffsetController: state.thumbnailsScrollOffsetController,
            itemBuilder: (_, index) => GetBuilder<ReadPageLogic>(
              id: logic.thumbnailNoId,
              builder: (_) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 6),
                  SizedBox(
                    height: UIConfig.readPageThumbnailHeight,
                    width: UIConfig.readPageThumbnailWidth,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => logic.jump2ImageIndex(index),
                      child:
                          state.readPageInfo.mode == ReadMode.online ? _buildThumbnailInOnlineMode(context, index) : _buildThumbnailInLocalMode(context, index),
                    ),
                  ),
                  const SizedBox(height: 4),
                  GetBuilder<ReadPageLogic>(
                    builder: (_) => Center(
                      child: Container(
                        width: 24,
                        decoration: BoxDecoration(
                          color: state.currentImageIndex == index
                              ? UIConfig.readPageBottomCurrentImageHighlightBackgroundColor(context)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          logic.pageNumberOf(index).toString(),
                          style: TextStyle(
                            fontSize: 9,
                            color: state.currentImageIndex == index ? UIConfig.readPageBottomCurrentImageHighlightForegroundColor(context) : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Expanded(child: SizedBox()),
                ],
              ),
            ),
            separatorBuilder: (_, __) => const SizedBox(width: 6),
          ),
        ).enableMouseDrag(withScrollBar: false),
      ),
    );
  }

  Widget _buildThumbnailInOnlineMode(BuildContext context, int index) {
    return GetBuilder<ReadPageLogic>(
      id: '${logic.onlineImageId}::$index',
      builder: (_) {
        if (state.thumbnails[index] == null) {
          if (state.parseImageHrefsStates[index] == LoadingState.idle) {
            logic.beginToParseImageHref(index);
          }

          return Center(child: UIConfig.loadingAnimation(context));
        }

        return LayoutBuilder(
          builder: (_, constraints) => EHThumbnail(
            thumbnail: state.thumbnails[index]!,
            containerHeight: constraints.maxHeight,
            containerWidth: constraints.maxWidth,
            borderRadius: BorderRadius.circular(8),
          ),
        );
      },
    );
  }

  /// Shown at the top while the book before the first one is fetched.
  Widget buildPreviousBookLoading(BuildContext context) {
    return GetBuilder<ReadPageLogic>(
      id: logic.endOfBookId,
      builder: (_) {
        if (!logic.loadingPreviousBook) {
          return const SizedBox();
        }
        return Positioned(
          key: const Key('previousBookLoading'),
          left: 0,
          right: 0,
          top: 12 + context.mediaQuery.padding.top,
          child: const Center(
            child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2)),
          ),
        );
      },
    );
  }

  /// Shown at the end of a book that belongs to a series.
  Widget buildNextBookButton(BuildContext context) {
    return GetBuilder<ReadPageLogic>(
      id: logic.endOfBookId,
      builder: (_) {
        if (!logic.showsNextBookButton) {
          return const SizedBox();
        }
        return Positioned(
          left: 0,
          right: 0,
          bottom: 48 + context.mediaQuery.padding.bottom,
          child: Center(
            child: FilledButton.icon(
              onPressed: logic.openingSibling ? null : () => logic.openSiblingBook(next: true),
              icon: logic.openingSibling
                  ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.skip_next),
              label: Text(logic.nextSiblingLabel),
            ),
          ),
        );
      },
    );
  }

  Widget _buildThumbnailInLocalMode(BuildContext context, int index) {
    return GetBuilder<GalleryDownloadService>(
      id: '${galleryDownloadService.downloadImageId}::${state.readPageInfo.gid}::$index',
      builder: (_) {
        if (state.images[index]?.downloadStatus != DownloadStatus.downloaded) {
          return Center(child: UIConfig.loadingAnimation(context));
        }
        final GalleryImage image = state.images[index]!;
        return LayoutBuilder(
          builder: (_, constraints) => EHImage(
            galleryImage: image.thumbnailUrl == null
                ? image
                : GalleryImage(
                    url: image.thumbnailUrl!,
                    headers: image.headers,
                    cacheKey: image.thumbnailCacheKey,
                    downloadStatus: DownloadStatus.downloaded,
                  ),
            containerHeight: constraints.maxHeight,
            containerWidth: constraints.maxWidth,
            borderRadius: BorderRadius.circular(8),
            maxBytes: 1024 * 50,
            disableAnimation: true,
          ),
        );
      },
    );
  }

  Widget _buildSlider() {
    return GetBuilder<ReadPageLogic>(
      id: logic.sliderId,
      builder: (_) => SizedBox(
        height: UIConfig.readPageBottomSliderHeight,
        width: double.infinity,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(logic.isInRight2LeftDirection ? logic.currentSegment.pageCount.toString() : logic.pageNumberOf(state.currentImageIndex).toString())
                .marginOnly(left: 36, right: 4),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ExcludeFocus(
                    child: Material(
                      color: Colors.transparent,
                      child: RotatedBox(
                        quarterTurns: logic.isInRight2LeftDirection ? 2 : 0,
                        child: Slider(
                          min: 1,
                          max: logic.currentSegment.pageCount.toDouble(),
                          value: logic.pageNumberOf(state.currentImageIndex).toDouble(),
                          thumbColor: UIConfig.readPageForeGroundColor,
                          onChanged: logic.handleSlide,
                          onChangeEnd: logic.handleSlideEnd,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Text(logic.isInRight2LeftDirection ? logic.pageNumberOf(state.currentImageIndex).toString() : logic.currentSegment.pageCount.toString())
                .marginOnly(right: 36, left: 4),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomAction() {
    final ReadDirection effectiveDirection = logic.effectiveReadDirection;

    return SizedBox(
      height: UIConfig.readPageBottomActionHeight,
      width: double.infinity,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Material(
            color: Colors.transparent,
            child: PopupMenuButton<ReadDirection>(
              initialValue: effectiveDirection,
              icon: const Icon(Icons.height, color: UIConfig.readPageButtonColor),
              itemBuilder: (_) => ReadDirection.values
                  .map(
                    (e) => PopupMenuItem<ReadDirection>(child: Text(e.name.tr), value: e),
                  )
                  .toList(),
              onSelected: (ReadDirection value) => logic.saveReadDirection(value),
            ),
          ),
          Material(
            color: Colors.transparent,
            child: PopupMenuButton<DeviceDirection>(
              initialValue: readSetting.deviceDirection.value,
              icon: const Icon(Icons.screen_rotation, color: UIConfig.readPageButtonColor),
              itemBuilder: (_) => DeviceDirection.values
                  .map(
                    (e) => PopupMenuItem<DeviceDirection>(child: Text(e.name.tr), value: e),
                  )
                  .toList(),
              onSelected: (DeviceDirection value) {
                readSetting.saveDeviceDirection(value);
                logic.onEffectiveSettingChanged();
              },
            ),
          ),
          GestureDetector(
            child: AbsorbPointer(
              child: Material(
                color: Colors.transparent,
                child: PopupMenuButton(
                  icon: const Icon(Icons.settings, color: UIConfig.readPageButtonColor),
                  itemBuilder: (_) => [],
                ),
              ),
            ),
            onTap: () => logic.openReadSetting(context),
          ),
        ],
      ),
    );
  }
}
