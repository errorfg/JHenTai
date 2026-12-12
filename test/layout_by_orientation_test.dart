import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/model/jh_layout.dart';
import 'package:jhentai/src/routes/routes.dart';
import 'package:jhentai/src/service/log.dart';
import 'package:jhentai/src/setting/style_setting.dart';
import 'package:jhentai/src/utils/iphone_duo.dart';
import 'package:jhentai/src/utils/route_util.dart';
import 'package:jhentai/src/widget/rotation_suggestion.dart';

class _SilentLogService extends LogService {
  @override
  void trace(Object msg, [bool withStack = false]) {}
  @override
  void debug(Object msg, [bool withStack = false]) {}
  @override
  void info(Object msg, [bool withStack = false]) {}
  @override
  void warning(Object msg, [Object? error, bool withStack = false]) {}
  @override
  void error(Object msg, [Object? error, StackTrace? stackTrace]) {}
}

void _window(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = size * 2;
  addTearDown(tester.view.reset);
}

/// A home with the navigators and the observer of the app; the pages are
/// empty, only their route names matter here.
Future<void> _pumpApp(WidgetTester tester, {required String initialRoute}) async {
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: Get.key,
      navigatorObservers: [FullScreenPageObserver()],
      initialRoute: initialRoute,
      onGenerateInitialRoutes: (String name) => [MaterialPageRoute<void>(settings: RouteSettings(name: name), builder: (_) => const SizedBox())],
      onGenerateRoute: (RouteSettings settings) => MaterialPageRoute<void>(settings: settings, builder: (_) => const SizedBox()),
    ),
  );
}

void main() {
  setUp(() {
    log = _SilentLogService();
    styleSetting = StyleSetting();
    styleSetting.layout.value = LayoutMode.tabletV2;
    FullScreenPageObserver.resetForTest();
  });

  tearDown(() {
    isIPhoneDuo = false;
    interfaceRotation.turns.value = 0;
  });

  group('which layout applies', () {
    testWidgets('a window narrower than 600 gets the mobile layout whatever is chosen', (WidgetTester tester) async {
      _window(tester, const Size(500, 900));
      expect(styleSetting.resolveActualLayout(LayoutMode.tabletV2), LayoutMode.mobileV2);
      expect(styleSetting.resolveActualLayout(LayoutMode.desktop), LayoutMode.mobileV2);

      _window(tester, const Size(900, 500));
      expect(styleSetting.resolveActualLayout(LayoutMode.tabletV2), LayoutMode.tabletV2);
      expect(styleSetting.resolveActualLayout(LayoutMode.desktop), LayoutMode.desktop);
      expect(styleSetting.resolveActualLayout(LayoutMode.mobileV2), LayoutMode.mobileV2);
    });

    testWidgets('following the orientation, upright and sideways each get their own layout', (WidgetTester tester) async {
      styleSetting.layoutFollowOrientation.value = true;
      styleSetting.portraitLayout.value = LayoutMode.mobileV2;
      styleSetting.landscapeLayout.value = LayoutMode.tabletV2;

      _window(tester, const Size(700, 1000));
      expect(styleSetting.isLandscape, isFalse);
      expect(styleSetting.preferredLayout, LayoutMode.mobileV2);

      _window(tester, const Size(1000, 700));
      expect(styleSetting.isLandscape, isTrue);
      expect(styleSetting.preferredLayout, LayoutMode.tabletV2);

      styleSetting.layoutFollowOrientation.value = false;
      expect(styleSetting.preferredLayout, LayoutMode.tabletV2, reason: 'the single layout setting');
    });

    testWidgets('the interface turned within the app counts as the window turned', (WidgetTester tester) async {
      styleSetting.layoutFollowOrientation.value = true;
      styleSetting.portraitLayout.value = LayoutMode.mobileV2;
      styleSetting.landscapeLayout.value = LayoutMode.tabletV2;
      _window(tester, const Size(700, 1000));

      interfaceRotation.turns.value = 1;
      expect(styleSetting.isLandscape, isTrue);
      expect(styleSetting.resolveActualLayout(styleSetting.preferredLayout), LayoutMode.tabletV2);
    });

    testWidgets('iPhone Duo keeps the mobile layout at any width', (WidgetTester tester) async {
      _window(tester, const Size(951, 669));
      isIPhoneDuo = true;
      expect(styleSetting.resolveActualLayout(LayoutMode.tabletV2), LayoutMode.mobileV2);
    });

    testWidgets('a layout that needs 600 is offered for the orientation that has it', (WidgetTester tester) async {
      _window(tester, const Size(400, 800));
      final JHLayout tablet = JHLayout.allLayouts.firstWhere((JHLayout l) => l.mode == LayoutMode.tabletV2);
      final JHLayout mobile = JHLayout.allLayouts.firstWhere((JHLayout l) => l.mode == LayoutMode.mobileV2);
      expect(tablet.isSupportedIn(Orientation.portrait), isFalse);
      expect(tablet.isSupportedIn(Orientation.landscape), isTrue);
      expect(mobile.isSupportedIn(Orientation.portrait), isTrue);
    });

    testWidgets('the three settings are stored and read back, old layout values included', (WidgetTester tester) async {
      _window(tester, const Size(1000, 700));
      styleSetting.layoutFollowOrientation.value = true;
      styleSetting.portraitLayout.value = LayoutMode.tabletV2;
      styleSetting.landscapeLayout.value = LayoutMode.desktop;
      final Map<String, dynamic> stored = jsonDecode(styleSetting.toConfigString()) as Map<String, dynamic>;

      final StyleSetting read = StyleSetting()..applyBeanConfig(jsonEncode(stored));
      expect(read.layoutFollowOrientation.value, isTrue);
      expect(read.portraitLayout.value, LayoutMode.tabletV2);
      expect(read.landscapeLayout.value, LayoutMode.desktop);
      expect(read.actualLayout, LayoutMode.desktop, reason: 'the window is sideways');

      stored['portraitLayout'] = LayoutMode.mobile.index;
      stored['landscapeLayout'] = LayoutMode.tablet.index;
      final StyleSetting old = StyleSetting()..applyBeanConfig(jsonEncode(stored));
      expect(old.portraitLayout.value, LayoutMode.mobileV2);
      expect(old.landscapeLayout.value, LayoutMode.tabletV2);
    });
  });

  group('while a full screen page is open', () {
    testWidgets('the layout stays, and changes once the page is gone', (WidgetTester tester) async {
      _window(tester, const Size(1000, 700));
      styleSetting.actualLayout = LayoutMode.tabletV2;
      await _pumpApp(tester, initialRoute: Routes.home);
      expect(resolveLayoutToApply(), LayoutMode.tabletV2);

      Get.key.currentState!.pushNamed(Routes.read);
      await tester.pumpAndSettle();

      // Folded while reading: too narrow for two columns now.
      _window(tester, const Size(500, 900));
      relayout();
      expect(styleSetting.actualLayout, LayoutMode.tabletV2);
      expect(resolveLayoutToApply(), LayoutMode.tabletV2);

      Get.key.currentState!.pop();
      // The frame in which the home is back on stage: still the old layout,
      // whose navigators hold the pages to move.
      expect(resolveLayoutToApply(), LayoutMode.tabletV2);
      await tester.pumpAndSettle();
      expect(styleSetting.actualLayout, LayoutMode.mobileV2);
      expect(resolveLayoutToApply(), LayoutMode.mobileV2);
    });

    testWidgets('the lock page before the first home does not hold a layout', (WidgetTester tester) async {
      _window(tester, const Size(500, 900));
      // As read from the settings, before any home was built.
      styleSetting.actualLayout = LayoutMode.tabletV2;
      await _pumpApp(tester, initialRoute: Routes.lock);

      Get.key.currentState!.pushReplacementNamed(Routes.home);
      expect(resolveLayoutToApply(), LayoutMode.mobileV2);
      await tester.pumpAndSettle();
      expect(resolveLayoutToApply(), LayoutMode.mobileV2);
    });
  });
}
