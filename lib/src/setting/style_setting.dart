import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/config/ui_config.dart';
import 'package:jhentai/src/enum/config_enum.dart';
import 'package:jhentai/src/service/jh_service.dart';
import 'package:jhentai/src/service/log.dart';

import '../model/jh_layout.dart';
import '../utils/iphone_duo.dart';
import '../widget/rotation_suggestion.dart';

StyleSetting styleSetting = StyleSetting();

class StyleSetting with JHLifeCircleBeanWithConfigStorage implements JHLifeCircleBean {
  Rx<ThemeMode> themeMode = ThemeMode.system.obs;
  Rx<Color> lightThemeColor = UIConfig.defaultLightThemeColor.obs;
  Rx<Color> darkThemeColor = UIConfig.defaultDarkThemeColor.obs;
  Rx<ListMode> listMode = ListMode.listWithTags.obs;
  RxnInt crossAxisCountInWaterFallFlow = RxnInt(null);
  RxnInt crossAxisCountInGridDownloadPageForGroup = RxnInt(null);
  RxnInt crossAxisCountInGridDownloadPageForGallery = RxnInt(null);
  RxnInt crossAxisCountInDetailPage = RxnInt(null);
  RxMap<String, ListMode> pageListMode = <String, ListMode>{}.obs;
  RxBool moveCover2RightSide = false.obs;
  RxBool showRotationFAB = false.obs;

  /// The screen orientation chosen with the rotation button, for this run
  /// of the app; empty: the system's. The reader returns to it when it
  /// leaves an orientation of its own.
  List<DeviceOrientation> lockedOrientations = const <DeviceOrientation>[];

  Rx<LayoutMode> layout = PlatformDispatcher.instance.views.first.physicalSize.width / PlatformDispatcher.instance.views.first.devicePixelRatio < 600
      ? LayoutMode.mobileV2.obs
      : GetPlatform.isDesktop
          ? LayoutMode.desktop.obs
          : LayoutMode.tabletV2.obs;

  bool get isInWaterFlowListMode =>
      listMode.value == ListMode.waterfallFlowBig || listMode.value == ListMode.waterfallFlowSmall || listMode.value == ListMode.waterfallFlowMedium;

  Brightness currentBrightness() => themeMode.value == ThemeMode.system
      ? PlatformDispatcher.instance.platformBrightness
      : themeMode.value == ThemeMode.light
          ? Brightness.light
          : Brightness.dark;

  /// Whether [portraitLayout] or [landscapeLayout] applies, by the way the
  /// window is turned, instead of [layout].
  RxBool layoutFollowOrientation = false.obs;
  Rx<LayoutMode> portraitLayout = LayoutMode.mobileV2.obs;
  Rx<LayoutMode> landscapeLayout = GetPlatform.isDesktop ? LayoutMode.desktop.obs : LayoutMode.tabletV2.obs;

  /// If the current window width is too small, App will degrade to mobile mode. Use [actualLayout] to indicate actual layout.
  LayoutMode actualLayout = PlatformDispatcher.instance.views.first.physicalSize.width / PlatformDispatcher.instance.views.first.devicePixelRatio < 600
      ? LayoutMode.mobileV2
      : GetPlatform.isDesktop
          ? LayoutMode.desktop
          : LayoutMode.tabletV2;

  bool get isInMobileLayout => actualLayout == LayoutMode.mobileV2 || actualLayout == LayoutMode.mobile;

  bool get isInTabletLayout => actualLayout == LayoutMode.tabletV2 || actualLayout == LayoutMode.tablet;

  bool get isInV1Layout => actualLayout == LayoutMode.mobile || actualLayout == LayoutMode.tablet;

  bool get isInV2Layout => actualLayout == LayoutMode.mobileV2 || actualLayout == LayoutMode.tabletV2;

  bool get isInDesktopLayout => actualLayout == LayoutMode.desktop;

  /// The window's size as the interface sees it, turned within the app or
  /// not. Read from the view, which exists before the app is built.
  Size get _interfaceSize {
    final FlutterView view = WidgetsBinding.instance.platformDispatcher.views.first;
    return interfaceRotation.turnedSize(view.physicalSize / view.devicePixelRatio);
  }

  /// Whether the interface is wider than it is high.
  bool get isLandscape => _interfaceSize.width > _interfaceSize.height;

  /// The layout chosen for the way the window is turned now;
  /// [resolveActualLayout] may still replace it.
  LayoutMode get preferredLayout {
    if (layoutFollowOrientation.isFalse) {
      return layout.value;
    }
    return isLandscape ? landscapeLayout.value : portraitLayout.value;
  }

  /// The layout that is applied for [layoutMode]: the mobile one where the
  /// window is narrower than 600, and always on iPhone Duo, whose inner
  /// display is too small for two columns.
  LayoutMode resolveActualLayout(LayoutMode layoutMode) {
    if (isIPhoneDuo || layoutMode == LayoutMode.mobileV2 || layoutMode == LayoutMode.mobile || _interfaceSize.width < 600) {
      return LayoutMode.mobileV2;
    }
    if (layoutMode == LayoutMode.tabletV2 || layoutMode == LayoutMode.tablet) {
      return LayoutMode.tabletV2;
    }
    return LayoutMode.desktop;
  }

  @override
  ConfigEnum get configEnum => ConfigEnum.styleSetting;

  @override
  void applyBeanConfig(String configString) {
    Map map = jsonDecode(configString);

    themeMode.value = ThemeMode.values[map['themeMode']];
    lightThemeColor.value = Color(map['lightThemeColor'] ?? lightThemeColor.value.toARGB32());
    darkThemeColor.value = Color(map['darkThemeColor'] ?? darkThemeColor.value.toARGB32());
    listMode.value = ListMode.values[map['listMode']];
    crossAxisCountInWaterFallFlow.value = map['crossAxisCountInWaterFallFlow'];
    crossAxisCountInGridDownloadPageForGroup.value = map['crossAxisCountInGridDownloadPageForGroup'];
    crossAxisCountInGridDownloadPageForGallery.value = map['crossAxisCountInGridDownloadPageForGallery'];
    crossAxisCountInDetailPage.value = map['crossAxisCountInDetailPage'];
    pageListMode.value = Map.from(map['pageListMode']?.map((route, listModeIndex) => MapEntry(route, ListMode.values[listModeIndex])) ?? {});
    moveCover2RightSide.value = map['moveCover2RightSide'] ?? moveCover2RightSide.value;
    showRotationFAB.value = map['showRotationFAB'] ?? showRotationFAB.value;
    layout.value = LayoutMode.values[map['layout'] ?? layout.value.index];
    layoutFollowOrientation.value = map['layoutFollowOrientation'] ?? layoutFollowOrientation.value;
    portraitLayout.value = _withoutV1Layout(LayoutMode.values[map['portraitLayout'] ?? portraitLayout.value.index]);
    landscapeLayout.value = _withoutV1Layout(LayoutMode.values[map['landscapeLayout'] ?? landscapeLayout.value.index]);

    /// old layout has been removed in v5.0.0
    if (isInV1Layout) {
      layout = PlatformDispatcher.instance.views.first.physicalSize.width / PlatformDispatcher.instance.views.first.devicePixelRatio < 600
          ? LayoutMode.mobileV2.obs
          : GetPlatform.isDesktop
              ? LayoutMode.desktop.obs
              : LayoutMode.tabletV2.obs;
    }
    actualLayout = preferredLayout;
  }

  LayoutMode _withoutV1Layout(LayoutMode layoutMode) {
    if (layoutMode == LayoutMode.mobile) {
      return LayoutMode.mobileV2;
    }
    if (layoutMode == LayoutMode.tablet) {
      return LayoutMode.tabletV2;
    }
    return layoutMode;
  }

  @override
  String toConfigString() {
    return jsonEncode({
      'themeMode': themeMode.value.index,
      'lightThemeColor': lightThemeColor.value.toARGB32(),
      'darkThemeColor': darkThemeColor.value.toARGB32(),
      'listMode': listMode.value.index,
      'crossAxisCountInWaterFallFlow': crossAxisCountInWaterFallFlow.value,
      'crossAxisCountInGridDownloadPageForGroup': crossAxisCountInGridDownloadPageForGroup.value,
      'crossAxisCountInGridDownloadPageForGallery': crossAxisCountInGridDownloadPageForGallery.value,
      'crossAxisCountInDetailPage': crossAxisCountInDetailPage.value,
      'pageListMode': pageListMode.map((route, listMode) => MapEntry(route, listMode.index)),
      'moveCover2RightSide': moveCover2RightSide.value,
      'showRotationFAB': showRotationFAB.value,
      'layout': layout.value.index,
      'layoutFollowOrientation': layoutFollowOrientation.value,
      'portraitLayout': portraitLayout.value.index,
      'landscapeLayout': landscapeLayout.value.index,
    });
  }

  @override
  Future<void> doInitBean() async {}

  @override
  void doAfterBeanReady() {
    ever(themeMode, (_) {
      Get.changeThemeMode(themeMode.value);
    });
  }

  Future<void> saveThemeMode(ThemeMode themeMode) async {
    log.debug('saveThemeMode:${themeMode.name}');
    this.themeMode.value = themeMode;
    await saveBeanConfig();
  }

  Future<void> saveLightThemeColor(Color color) async {
    log.debug('saveLightThemeColor:$color');
    this.lightThemeColor.value = color;
    await saveBeanConfig();
  }

  Future<void> saveDarkThemeColor(Color color) async {
    log.debug('saveDarkThemeColor:$color');
    this.darkThemeColor.value = color;
    await saveBeanConfig();
  }

  Future<void> saveListMode(ListMode listMode) async {
    log.debug('saveListMode:${listMode.name}');
    this.listMode.value = listMode;
    await saveBeanConfig();
  }

  Future<void> saveCrossAxisCountInWaterFallFlow(int? crossAxisCountInWaterFallFlow) async {
    log.debug('saveCrossAxisCountInWaterFallFlow:$crossAxisCountInWaterFallFlow');
    this.crossAxisCountInWaterFallFlow.value = crossAxisCountInWaterFallFlow;
    await saveBeanConfig();
  }

  Future<void> saveCrossAxisCountInGridDownloadPageForGroup(int? crossAxisCountInGridDownloadPageForGroup) async {
    log.debug('saveCrossAxisCountInGridDownloadPageForGroup:$crossAxisCountInGridDownloadPageForGroup');
    this.crossAxisCountInGridDownloadPageForGroup.value = crossAxisCountInGridDownloadPageForGroup;
    await saveBeanConfig();
  }

  Future<void> saveCrossAxisCountInGridDownloadPageForGallery(int? crossAxisCountInGridDownloadPageForGallery) async {
    log.debug('saveCrossAxisCountInGridDownloadPageForGallery:$crossAxisCountInGridDownloadPageForGallery');
    this.crossAxisCountInGridDownloadPageForGallery.value = crossAxisCountInGridDownloadPageForGallery;
    await saveBeanConfig();
  }

  Future<void> saveCrossAxisCountInDetailPage(int? crossAxisCountInDetailPage) async {
    log.debug('saveCrossAxisCountInDetailPage:$crossAxisCountInDetailPage');
    this.crossAxisCountInDetailPage.value = crossAxisCountInDetailPage;
    await saveBeanConfig();
  }

  Future<void> savePageListMode(String routeName, ListMode? listMode) async {
    log.debug('savePageListMode:$routeName, $listMode');
    if (listMode == null) {
      this.pageListMode.remove(routeName);
    } else {
      this.pageListMode[routeName] = listMode;
    }
    await saveBeanConfig();
  }

  Future<void> saveMoveCover2RightSide(bool moveCover2RightSide) async {
    log.debug('saveMoveCover2RightSide:$moveCover2RightSide');
    this.moveCover2RightSide.value = moveCover2RightSide;
    await saveBeanConfig();
  }

  Future<void> saveShowRotationFAB(bool value) async {
    log.debug('saveShowRotationFAB:$value');
    showRotationFAB.value = value;
    if (!value) {
      lockOrientation(const <DeviceOrientation>[]);
      interfaceRotation.reset();
    }
    await saveBeanConfig();
  }

  void lockOrientation(List<DeviceOrientation> orientations) {
    log.debug('lockOrientation:$orientations');
    lockedOrientations = orientations;
    SystemChrome.setPreferredOrientations(orientations);
  }

  Future<void> saveLayoutMode(LayoutMode layoutMode) async {
    log.debug('saveLayoutMode:${layoutMode.name}');
    this.layout.value = layoutMode;
    await saveBeanConfig();
  }

  Future<void> saveLayoutFollowOrientation(bool layoutFollowOrientation) async {
    log.debug('saveLayoutFollowOrientation:$layoutFollowOrientation');
    this.layoutFollowOrientation.value = layoutFollowOrientation;
    await saveBeanConfig();
  }

  Future<void> savePortraitLayout(LayoutMode layoutMode) async {
    log.debug('savePortraitLayout:${layoutMode.name}');
    portraitLayout.value = layoutMode;
    await saveBeanConfig();
  }

  Future<void> saveLandscapeLayout(LayoutMode layoutMode) async {
    log.debug('saveLandscapeLayout:${layoutMode.name}');
    landscapeLayout.value = layoutMode;
    await saveBeanConfig();
  }
}

enum ListMode {
  listWithoutTags,
  listWithTags,
  waterfallFlowSmall,
  waterfallFlowBig,
  flat,
  flatWithoutTags,
  waterfallFlowMedium,
}
