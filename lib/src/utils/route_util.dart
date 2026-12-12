import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/extension/list_extension.dart';
import 'package:jhentai/src/pages/home_page.dart';
import 'package:jhentai/src/routes/eh_page.dart';
import 'package:jhentai/src/routes/routes.dart';
import 'package:jhentai/src/service/log.dart';
import 'package:jhentai/src/setting/style_setting.dart';

import '../model/jh_layout.dart';
import '../pages/layout/desktop/desktop_layout_page_logic.dart';

/// adaptive to different layout
Future<T?>? toRoute<T>(
  String routeName, {
  dynamic arguments,
  bool preventDuplicates = true,
  bool? offAllBefore,
  Map<String, String>? parameters,
  int? id,
}) {
  EHPage page = Routes.pages.firstWhere((page) => page.name == routeName);

  /// only one [Route]
  if (styleSetting.isInMobileLayout || page.side == Side.fullScreen || id == fullScreen) {
    return Get.toNamed(
      routeName,
      arguments: arguments,
      preventDuplicates: preventDuplicates,
      parameters: parameters,
    );
  }

  if (page.side == Side.left) {
    if (styleSetting.isInDesktopLayout) {
      DesktopLayoutPageLogic logic = Get.find<DesktopLayoutPageLogic>();

      int? tabIndex = logic.state.icons.firstIndexWhereOrNull((icon) => icon.routeName == routeName);
      if (tabIndex != null) {
        logic.handleTapTabBarButton(tabIndex);
        return Future.value(null);
      } else {
        return Get.toNamed(
          routeName,
          arguments: arguments,
          id: left,
          parameters: parameters,
          preventDuplicates: preventDuplicates,
        );
      }
    }

    /// left [Route]
    return Get.toNamed(
      routeName,
      arguments: arguments,
      id: styleSetting.isInV2Layout ? leftV2 : left,
      preventDuplicates: preventDuplicates,
      parameters: parameters,
    );
  }

  if (offAllBefore ?? page.offAllBefore) {
    Get.until(
      (route) => route.settings.name == Routes.blank,
      id: styleSetting.isInV2Layout ? rightV2 : right,
    );

    Get.engine.addPostFrameCallback((_) {
      Get.toNamed(
        routeName,
        arguments: arguments,
        id: styleSetting.isInV2Layout ? rightV2 : right,
        parameters: parameters,
        preventDuplicates: preventDuplicates,
      );
    });

    return null;
  }

  /// right [Route]
  if (preventDuplicates && isRouteAtTop(routeName)) {
    return null;
  }

  return Get.toNamed(
    routeName,
    arguments: arguments,
    id: styleSetting.isInV2Layout ? rightV2 : right,
    parameters: parameters,
    preventDuplicates: preventDuplicates,
  );
}

/// pop current route
void backRoute<T>({
  String? currentRoute,
  T? result,
  bool closeOverlays = false,
  bool canPop = true,
}) {
  Side side = Routes.pages.firstWhereOrNull((page) => page.name == currentRoute)?.side ?? Side.fullScreen;

  return Get.back(
    result: result,
    closeOverlays: closeOverlays,
    canPop: canPop,
    id: styleSetting.isInMobileLayout
        ? null
        : side == Side.left
            ? styleSetting.isInV2Layout
                ? leftV2
                : left
            : side == Side.right
                ? styleSetting.isInV2Layout
                    ? rightV2
                    : right
                : null,
  );
}

/// pop current active route triggered by esc or fifth button or system back button
void popLeftRoute<T>({
  T? result,
  bool closeOverlays = false,
  bool canPop = true,
}) {
  return Get.back(
    result: result,
    closeOverlays: closeOverlays,
    canPop: canPop,
    id: styleSetting.isInMobileLayout
        ? null
        : styleSetting.isInV2Layout
            ? leftV2
            : left,
  );
}

/// pop current active right route triggered by esc or fifth button or system back button

void popRightRoute<T>({
  T? result,
  bool closeOverlays = false,
  bool canPop = true,
}) {
  return Get.back(
    result: result,
    closeOverlays: closeOverlays,
    canPop: canPop,
    id: styleSetting.isInMobileLayout
        ? null
        : styleSetting.isInV2Layout
            ? rightV2
            : right,
  );
}

/// pop current route and push a new route
Future<T?>? offRoute<T>(
  String routeName, {
  dynamic arguments,
  bool preventDuplicates = true,
  Map<String, String>? parameters,
}) {
  Side side = Routes.pages.firstWhereOrNull((page) => page.name == routeName)?.side ?? Side.fullScreen;

  return Get.offNamed(
    routeName,
    arguments: arguments,
    id: styleSetting.isInMobileLayout
        ? null
        : side == Side.left
            ? styleSetting.isInV2Layout
                ? leftV2
                : left
            : side == Side.right
                ? styleSetting.isInV2Layout
                    ? rightV2
                    : right
                : null,
    preventDuplicates: preventDuplicates,
    parameters: parameters,
  );
}

/// pop routes until [predicate] match
void untilRoute({String? currentRoute, required RoutePredicate predicate}) {
  Side side = Routes.pages.firstWhereOrNull((page) => page.name == currentRoute)?.side ?? Side.fullScreen;

  return Get.until(
    predicate,
    id: styleSetting.isInMobileLayout
        ? null
        : side == Side.left
            ? styleSetting.isInV2Layout
                ? leftV2
                : left
            : side == Side.right
                ? styleSetting.isInV2Layout
                    ? rightV2
                    : right
                : null,
  );
}

/// pop all pages in right screen if exists
void untilRoute2DesktopHomePage() {
  Get.until((route) => route.settings.name == Routes.desktopHome, id: left);
}

/// check if route with [routeName] is at top
bool isRouteAtTop(String routeName) {
  Side side = Routes.pages.firstWhereOrNull((page) => page.name == routeName)?.side ?? Side.fullScreen;

  if (styleSetting.isInMobileLayout || side == Side.fullScreen) {
    return Get.currentRoute == routeName;
  }

  if (side == Side.left) {
    if (styleSetting.actualLayout == LayoutMode.desktop) {
      DesktopLayoutPageLogic logic = Get.find<DesktopLayoutPageLogic>();
      return logic.state.icons[logic.state.selectedTabIndex].routeName == routeName || leftRouting.current == routeName;
    }
    return leftRouting.current == routeName;
  }

  return rightRouting.current == routeName;
}

/// Saves a layout setting and applies the layout it gives, see [relayout].
Future<void> switchLayoutMode(LayoutMode layoutMode) => _saveLayoutSetting(() => styleSetting.saveLayoutMode(layoutMode));

Future<void> switchLayoutFollowOrientation(bool followOrientation) =>
    _saveLayoutSetting(() => styleSetting.saveLayoutFollowOrientation(followOrientation));

Future<void> switchPortraitLayoutMode(LayoutMode layoutMode) => _saveLayoutSetting(() => styleSetting.savePortraitLayout(layoutMode));

Future<void> switchLandscapeLayoutMode(LayoutMode layoutMode) => _saveLayoutSetting(() => styleSetting.saveLandscapeLayout(layoutMode));

/// [save] sets the value at once and stores it afterwards, so the layout it
/// gives can be worked out right after it is called.
Future<void> _saveLayoutSetting(Future<void> Function() save) async {
  final Future<void> saved = save();
  relayout();
  await saved;
}

/// Works out again which layout applies, after a layout setting changed or
/// the window was resized or turned, and where it differs moves the pages
/// that are open into it.
///
/// The pages live in different navigators in each layout: the root one in the
/// mobile layout, [leftV2] and [rightV2] in the tablet one, [left] and [right]
/// in the desktop one. A change of layout only replaces the layout widget in
/// [HomePage], so pages opened before would stay where they were: a setting
/// page opened in the mobile layout would go on covering the tablet layout,
/// and the pages of the two columns would be dropped with their navigators.
/// They are popped from the old navigators and pushed again into the new
/// ones, which builds them anew.
///
/// To be called before [HomePage] rebuilds: the nested navigators of the old
/// layout are disposed then.
void relayout() {
  final LayoutMode oldLayout = styleSetting.actualLayout;
  final LayoutMode newLayout = resolveLayoutToApply();
  if (oldLayout == newLayout) {
    return;
  }

  log.info('Relayout from ${oldLayout.name} to ${newLayout.name}');

  // Pages already restored are back in a navigator. Put them before the
  // ones still waiting for their frame, even if the window changed twice.
  _pendingLayoutRoutes.insertAll(0, _popOpenedRoutes(oldLayout));
  styleSetting.actualLayout = newLayout;
  _scheduleRouteRestore();
}

/// The layout [HomePage] is to build now.
///
/// It stays as it is while a full screen page such as the read page covers
/// [HomePage]: the pages below it cannot be moved (the details page would be
/// pushed above the read page). [FullScreenPageObserver] calls [relayout]
/// once such pages are gone.
LayoutMode resolveLayoutToApply() {
  // Read the settings in every case, so that the Obx in HomePage listens to them.
  final LayoutMode layout = styleSetting.resolveActualLayout(styleSetting.preferredLayout);
  return FullScreenPageObserver.hasFullScreenPage ? styleSetting.actualLayout : layout;
}

/// Follows the full screen pages over the home in the root navigator, see
/// [resolveLayoutToApply].
class FullScreenPageObserver extends NavigatorObserver {
  static final Set<Route> _homes = <Route>{};
  static final Set<Route> _fullScreenPages = <Route>{};

  /// The last full screen page has gone and [relayout] has not run yet.
  ///
  /// [HomePage] comes back on stage and is laid out in the very frame the
  /// page is popped, before the callback that runs [relayout]. Had the window
  /// been resized or turned meanwhile, it would build the new layout then
  /// and dispose the nested navigators of the old one with the pages in them
  /// (folding the device on the read page would lead back to the gallery
  /// list, not to the details page). So the old layout stays until
  /// [relayout] has moved them.
  static bool _relayoutPending = false;

  /// Raised once [_relayoutPending] is over, to rebuild [HomePage]. Not the
  /// flag itself: observers may be called during a build.
  static final RxInt _relayoutCount = 0.obs;

  @visibleForTesting
  static void resetForTest() {
    _homes.clear();
    _fullScreenPages.clear();
    _relayoutPending = false;
    _pendingLayoutRoutes.clear();
    _restoreScheduled = false;
  }

  static bool get hasFullScreenPage {
    // For the Obx in HomePage to listen to.
    _relayoutCount.value;
    return _relayoutPending || _fullScreenPages.isNotEmpty;
  }

  @override
  void didPush(Route route, Route? previousRoute) => _add(route);

  @override
  void didPop(Route route, Route? previousRoute) => _remove(route);

  @override
  void didRemove(Route route, Route? previousRoute) => _remove(route);

  @override
  void didReplace({Route? newRoute, Route? oldRoute}) {
    if (newRoute != null) {
      _add(newRoute);
    }
    if (oldRoute != null) {
      _remove(oldRoute);
    }
  }

  void _add(Route route) {
    if (route is! PageRoute) {
      return;
    }
    final String? name = route.settings.name?.split('?')[0];
    if (name == Routes.home) {
      _homes.add(route);
      return;
    }

    // Before there is a home, as the lock page at start, there is no layout
    // to keep: the home then builds the layout that applies at once.
    if (_homes.isNotEmpty && _sideOfRoute(name) == Side.fullScreen) {
      _fullScreenPages.add(route);
    }
  }

  void _remove(Route route) {
    if (_homes.remove(route) && _homes.isEmpty) {
      _pendingLayoutRoutes.clear();
    }
    if (_fullScreenPages.remove(route) && _fullScreenPages.isEmpty && !_relayoutPending) {
      _relayoutPending = true;

      // The navigator is locked while its observers are called.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _relayoutPending = false;

        // Unless another full screen page was pushed meanwhile: then this
        // comes again after that one.
        if (_fullScreenPages.isEmpty) {
          relayout();
          // A full screen route could have interrupted the restoration
          // without the layout changing again.
          _scheduleRouteRestore();
        }

        // relayout() only sets StyleSetting.actualLayout; HomePage has to
        // rebuild to apply it.
        _relayoutCount.value++;
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
  }
}

/// Pops the pages open in [layout]; their settings, in the order they were
/// pushed, those of the left side first.
List<RouteSettings> _popOpenedRoutes(LayoutMode layout) {
  if (layout == LayoutMode.mobileV2 || layout == LayoutMode.mobile) {
    return _popRoutesAbove(Routes.home);
  }
  if (layout == LayoutMode.tabletV2 || layout == LayoutMode.tablet) {
    return [..._popRoutesAbove(Routes.mobileLayoutV2, id: leftV2), ..._popRoutesAbove(Routes.blank, id: rightV2)];
  }
  return [..._popRoutesAbove(Routes.desktopHome, id: left), ..._popRoutesAbove(Routes.blank, id: right)];
}

/// Pops the pages above [baseRouteName] in the navigator [id]; their
/// settings, in the order they were pushed.
List<RouteSettings> _popRoutesAbove(String baseRouteName, {int? id}) {
  if (id != null && Get.keys[id]?.currentState == null) {
    return [];
  }

  final List<RouteSettings> routes = [];
  bool reachedBase = false;
  Get.until(
    (route) {
      if (route.isFirst || route.settings.name == baseRouteName) {
        reachedBase = true;
        return true;
      }

      final Side? side = _sideOfRoute(route.settings.name);

      // A full screen page stays in the root navigator in every layout.
      if (side == Side.fullScreen) {
        return true;
      }

      // Routes that are not pages, such as dialogs, are only popped.
      if (side != null) {
        routes.insert(0, route.settings);
      }
      return false;
    },
    id: id,
  );

  // They were open above a full screen page, which cannot be moved: back they go.
  if (!reachedBase) {
    _pushRoutesOneByOne(routes, (route) => Get.toNamed(route.name!, arguments: route.arguments, id: id, preventDuplicates: false));
    return [];
  }

  return routes;
}

final List<RouteSettings> _pendingLayoutRoutes = [];
bool _restoreScheduled = false;

/// One callback for the whole queue. Resolve the destination on each frame:
/// between two pushes the previous navigator may have been disposed.
void _scheduleRouteRestore({int retry = 0}) {
  if (_restoreScheduled || _pendingLayoutRoutes.isEmpty) {
    return;
  }
  _restoreScheduled = true;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    _restoreScheduled = false;
    if (_pendingLayoutRoutes.isEmpty || FullScreenPageObserver.hasFullScreenPage) {
      return;
    }
    final LayoutMode layout = styleSetting.actualLayout;
    if (!_isLayoutBuilt(layout)) {
      if (retry < 10) {
        _scheduleRouteRestore(retry: retry + 1);
      }
      return;
    }

    // Each page reads Get.arguments when built, so push only one per frame.
    _pushLayoutRoute(_pendingLayoutRoutes.removeAt(0), layout);
    _scheduleRouteRestore();
  });
  WidgetsBinding.instance.ensureVisualUpdate();
}

bool _isLayoutBuilt(LayoutMode layout) {
  if (layout == LayoutMode.mobileV2 || layout == LayoutMode.mobile) {
    return Get.key.currentState != null;
  }
  if (layout == LayoutMode.tabletV2 || layout == LayoutMode.tablet) {
    return Get.keys[leftV2]?.currentState != null && Get.keys[rightV2]?.currentState != null;
  }
  return Get.keys[left]?.currentState != null && Get.keys[right]?.currentState != null;
}

void _pushLayoutRoute(RouteSettings route, LayoutMode layout) {
  final bool inMobileLayout = layout == LayoutMode.mobileV2 || layout == LayoutMode.mobile;
  final bool inTabletLayout = layout == LayoutMode.tabletV2 || layout == LayoutMode.tablet;

  // In the desktop layout the list of settings is a tab, not a page: select
  // it, so that it shows beside the setting pages.
  if (layout == LayoutMode.desktop &&
      route.name!.startsWith(Routes.settingPrefix) &&
      !Get.keys[left]!.currentState!.canPop() &&
      !isRouteAtTop(Routes.setting)) {
    toRoute(Routes.setting);
  }

  if (inMobileLayout) {
    Get.toNamed(route.name!, arguments: route.arguments, preventDuplicates: false);
  } else if (_sideOfRoute(route.name) == Side.left) {
    // Pages of the left side may be tabs in the desktop layout, which toRoute sees to.
    toRoute(route.name!, arguments: route.arguments, preventDuplicates: false);
  } else {
    // toRoute would push a page with offAllBefore a frame later, breaking the order.
    Get.toNamed(route.name!, arguments: route.arguments, id: inTabletLayout ? rightV2 : right, preventDuplicates: false);
  }
}

/// A page reads the global Get.arguments when it is built, a frame after it
/// is pushed: so one page a frame.
void _pushRoutesOneByOne(List<RouteSettings> routes, void Function(RouteSettings route) push) {
  if (routes.isEmpty) {
    return;
  }

  push(routes.first);

  if (routes.length > 1) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _pushRoutesOneByOne(routes.sublist(1), push));
    WidgetsBinding.instance.ensureVisualUpdate();
  }
}

Side? _sideOfRoute(String? routeName) {
  return Routes.pages.firstWhereOrNull((page) => page.name == routeName?.split('?')[0])?.side;
}
