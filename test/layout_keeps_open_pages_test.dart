import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/model/jh_layout.dart';
import 'package:jhentai/src/pages/home_page.dart';
import 'package:jhentai/src/routes/eh_page.dart';
import 'package:jhentai/src/routes/routes.dart';
import 'package:jhentai/src/service/log.dart';
import 'package:jhentai/src/setting/style_setting.dart';
import 'package:jhentai/src/utils/route_util.dart';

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

/// A page that shows which route it is and what it was opened with.
class _Page extends StatelessWidget {
  const _Page(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final Object? arguments = ModalRoute.of(context)?.settings.arguments;
    return Material(child: Center(child: Text(arguments == null ? label : '$label $arguments')));
  }
}

/// The home as the app builds it, with empty pages: the layout that applies,
/// with the two navigators of the tablet layout.
class _Home extends StatefulWidget {
  const _Home();

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() => relayout();

  Navigator _column(int id, String firstRoute) {
    return Navigator(
      key: Get.nestedKey(id),
      onGenerateInitialRoutes: (_, __) => [
        GetPageRoute<void>(settings: RouteSettings(name: firstRoute), page: () => _Page(firstRoute), transition: Transition.noTransition),
      ],
      onGenerateRoute: (RouteSettings settings) => GetPageRoute<void>(
        settings: settings,
        page: Routes.pages.firstWhere((EHPage page) => settings.name!.split('?')[0] == page.name).page,
        transition: Transition.noTransition,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, __) => Obx(() {
        styleSetting.actualLayout = resolveLayoutToApply();
        if (styleSetting.actualLayout == LayoutMode.mobileV2) {
          return const _Page('mobile home');
        }
        return Row(
          children: [
            Expanded(child: _column(leftV2, Routes.mobileLayoutV2)),
            Expanded(child: _column(rightV2, Routes.blank)),
          ],
        );
      }),
    );
  }
}

void _window(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = size * 2;
}

Future<void> _pumpApp(WidgetTester tester) async {
  await tester.pumpWidget(
    GetMaterialApp(
      getPages: Routes.pages,
      initialRoute: Routes.home,
      navigatorObservers: [FullScreenPageObserver()],
      defaultTransition: Transition.noTransition,
    ),
  );
  await tester.pumpAndSettle();
}

Finder _shown(String text) => find.text(text).hitTestable();

void main() {
  late List<EHPage> appPages;

  setUp(() {
    log = _SilentLogService();
    styleSetting = StyleSetting();
    styleSetting.layout.value = LayoutMode.tabletV2;
    FullScreenPageObserver.resetForTest();

    // The routes of the app by name and side, with pages that need nothing.
    appPages = Routes.pages;
    Routes.pages = <EHPage>[
      EHPage(name: Routes.home, page: () => const _Home(), side: Side.fullScreen),
      EHPage(name: Routes.read, page: () => const _Page('read'), side: Side.fullScreen),
      EHPage(name: Routes.blank, page: () => const _Page('blank'), side: Side.right),
      EHPage(name: Routes.mobileLayoutV2, page: () => const _Page('left home'), side: Side.left),
      EHPage(name: Routes.setting, page: () => const _Page('setting'), side: Side.left),
      EHPage(name: Routes.details, page: () => const _Page('details')),
      EHPage(name: Routes.imagePage, page: () => const _Page('image')),
    ];
  });

  tearDown(() {
    Routes.pages = appPages;
    Get.reset();
  });

  testWidgets('folded with pages open in both columns, they are all there in the mobile layout, in the order opened', (WidgetTester tester) async {
    addTearDown(tester.view.reset);
    _window(tester, const Size(1000, 700));
    await _pumpApp(tester);
    expect(styleSetting.actualLayout, LayoutMode.tabletV2);

    toRoute(Routes.setting);
    toRoute(Routes.details, arguments: 'a');
    await tester.pumpAndSettle();
    toRoute(Routes.imagePage, arguments: 'b', offAllBefore: false);
    await tester.pumpAndSettle();
    expect(_shown('setting'), findsOneWidget);
    expect(_shown('image b'), findsOneWidget);

    _window(tester, const Size(500, 900));
    await tester.pumpAndSettle();

    expect(styleSetting.actualLayout, LayoutMode.mobileV2);
    expect(_shown('image b'), findsOneWidget);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(_shown('details a'), findsOneWidget);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(_shown('setting'), findsOneWidget);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(_shown('mobile home'), findsOneWidget);
  });

  testWidgets('unfolded, a page opened in the mobile layout moves into the right column', (WidgetTester tester) async {
    addTearDown(tester.view.reset);
    _window(tester, const Size(500, 900));
    await _pumpApp(tester);
    expect(styleSetting.actualLayout, LayoutMode.mobileV2);

    toRoute(Routes.details, arguments: 'a');
    await tester.pumpAndSettle();
    expect(_shown('details a'), findsOneWidget);

    _window(tester, const Size(1000, 700));
    await tester.pumpAndSettle();

    expect(styleSetting.actualLayout, LayoutMode.tabletV2);
    expect(_shown('details a'), findsOneWidget);
    expect(_shown(Routes.mobileLayoutV2), findsOneWidget, reason: 'the left column shows: the page no longer covers the whole window');
    expect(Get.key.currentState!.canPop(), isFalse);
    expect(Get.keys[rightV2]!.currentState!.canPop(), isTrue);
  });

  for (final int frames in [0, 1]) {
    testWidgets('resizing back after $frames frames keeps both pages in order', (WidgetTester tester) async {
      addTearDown(tester.view.reset);
      _window(tester, const Size(590, 900));
      await _pumpApp(tester);
      toRoute(Routes.details, arguments: 'a');
      await tester.pumpAndSettle();
      toRoute(Routes.imagePage, arguments: 'b', offAllBefore: false);
      await tester.pumpAndSettle();

      _window(tester, const Size(605, 900));
      for (int i = 0; i < frames; i++) {
        await tester.pump();
      }
      _window(tester, const Size(590, 900));
      await tester.pumpAndSettle();
      expect(_shown('image b'), findsOneWidget);
      Get.back<void>();
      await tester.pumpAndSettle();
      expect(_shown('details a'), findsOneWidget);
      Get.back<void>();
      await tester.pumpAndSettle();
      expect(_shown('mobile home'), findsOneWidget);
    });
  }

  testWidgets('a full screen page pauses restoration until it closes', (WidgetTester tester) async {
    addTearDown(tester.view.reset);
    _window(tester, const Size(500, 900));
    await _pumpApp(tester);
    toRoute(Routes.details, arguments: 'a');
    await tester.pumpAndSettle();
    toRoute(Routes.imagePage, arguments: 'b', offAllBefore: false);
    await tester.pumpAndSettle();

    _window(tester, const Size(900, 500));
    await tester.pump();
    toRoute(Routes.read);
    await tester.pumpAndSettle();
    expect(_shown('read'), findsOneWidget);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(_shown('image b'), findsOneWidget);
    Get.back<void>(id: rightV2);
    await tester.pumpAndSettle();
    expect(_shown('details a'), findsOneWidget);
  });

  testWidgets('folded while reading, the details page is back under the reader once it closes', (WidgetTester tester) async {
    addTearDown(tester.view.reset);
    _window(tester, const Size(1000, 700));
    await _pumpApp(tester);

    toRoute(Routes.details, arguments: 'a');
    await tester.pumpAndSettle();
    toRoute(Routes.read);
    await tester.pumpAndSettle();
    expect(_shown('read'), findsOneWidget);

    _window(tester, const Size(500, 900));
    await tester.pumpAndSettle();
    expect(styleSetting.actualLayout, LayoutMode.tabletV2, reason: 'held while the reader is open');

    Get.back<void>();
    await tester.pumpAndSettle();

    expect(styleSetting.actualLayout, LayoutMode.mobileV2);
    expect(_shown('details a'), findsOneWidget);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(_shown('mobile home'), findsOneWidget);
  });
}
