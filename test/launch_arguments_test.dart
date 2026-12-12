import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/model/content_scheme.dart';
import 'package:jhentai/src/pages/home_page.dart';
import 'package:jhentai/src/routes/eh_page.dart';
import 'package:jhentai/src/routes/routes.dart';
import 'package:jhentai/src/setting/advanced_setting.dart';
import 'package:jhentai/src/setting/scheme_setting.dart';
import 'package:jhentai/src/utils/launch_arguments.dart';

// Use the real HomePage initialization without starting the site views.
class _Home extends HomePage {
  @override
  StatefulElement createElement() => _EmptyBody(this);
}

class _EmptyBody extends StatefulElement {
  _EmptyBody(super.widget);

  @override
  Widget build() => const SizedBox.shrink();
}

void main() {
  const String link = 'https://e-hentai.org/g/1234567/abcdef1234/';

  test('the gallery link is read in each of its three forms', () {
    expect(galleryLinkInLaunchArguments(<String>['-g', link]), link);
    expect(galleryLinkInLaunchArguments(<String>['--gallery', link]), link);
    expect(galleryLinkInLaunchArguments(<String>['--gallery=$link']), link);
  });

  test('flags the engine adds in debug mode do not get in the way', () {
    expect(galleryLinkInLaunchArguments(<String>['--enable-dart-profiling', '-g', ' $link ', '--observatory-port=0']), link);
  });

  test('without a link the app starts as usual', () {
    expect(galleryLinkInLaunchArguments(<String>[]), isNull);
    expect(galleryLinkInLaunchArguments(<String>['--enable-dart-profiling']), isNull);
    expect(galleryLinkInLaunchArguments(<String>['-g']), isNull);
    expect(galleryLinkInLaunchArguments(<String>['--gallery=']), isNull);
  });

  testWidgets('an invalid desktop target preserves and reopens the last library', (WidgetTester tester) async {
    final pages = Routes.pages;
    final bool clipboard = advancedSetting.enableCheckClipboard.value;
    addTearDown(() {
      Routes.pages = pages;
      advancedSetting.enableCheckClipboard.value = clipboard;
      schemeSetting.ownPage.value = null;
      Get.reset();
    });
    advancedSetting.enableCheckClipboard.value = false;
    Routes.pages = [
      EHPage(name: Routes.komga, side: Side.fullScreen, page: () => const Scaffold(body: Text('Library'))),
    ];
    schemeSetting.ownPage.value = ContentScheme.komga;
    launchArguments = ['-g', 'invalid'];
    await tester.pumpWidget(GetMaterialApp(home: _Home()));
    await tester.pumpAndSettle();
    expect(launchArguments, isEmpty);
    expect(schemeSetting.ownPage.value, ContentScheme.komga);
    expect(find.text('Library'), findsOneWidget);
  }, skip: !GetPlatform.isDesktop);
}
