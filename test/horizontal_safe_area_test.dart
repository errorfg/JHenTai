import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhentai/src/utils/iphone_duo.dart';
import 'package:jhentai/src/widget/horizontal_safe_area.dart';

const double _devicePixelRatio = 3;
const Size _windowSize = Size(900, 400);

/// A page with a body of its own, which unlike an app bar does not avoid the
/// side insets by itself.
Future<void> _pumpPage(WidgetTester tester, EdgeInsets insets, {bool removeLeft = false}) async {
  tester.view.devicePixelRatio = _devicePixelRatio;
  tester.view.physicalSize = _windowSize * _devicePixelRatio;
  final FakeViewPadding padding = FakeViewPadding(
    left: insets.left * _devicePixelRatio,
    top: insets.top * _devicePixelRatio,
    right: insets.right * _devicePixelRatio,
    bottom: insets.bottom * _devicePixelRatio,
  );
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);

  const Widget page = HorizontalSafeArea(
    child: Scaffold(body: SizedBox.expand(key: Key('body'))),
  );
  await tester.pumpWidget(
    MaterialApp(
      home: removeLeft ? Builder(builder: (BuildContext context) => MediaQuery.removePadding(context: context, removeLeft: true, child: page)) : page,
    ),
  );
}

Rect _body(WidgetTester tester) => tester.getRect(find.byKey(const Key('body')));

void main() {
  tearDown(() => isIPhoneDuo = false);

  testWidgets('a navigation bar at the side of a phone held sideways is avoided', (WidgetTester tester) async {
    await _pumpPage(tester, const EdgeInsets.only(right: 48));
    expect(_body(tester).left, 0);
    expect(_body(tester).right, _windowSize.width - 48);
  });

  testWidgets('the cutout sides of an iPhone held sideways are both avoided, the bottom is left to the page', (WidgetTester tester) async {
    await _pumpPage(tester, const EdgeInsets.only(left: 59, right: 59, bottom: 21));
    expect(_body(tester).left, 59);
    expect(_body(tester).right, _windowSize.width - 59);
    expect(_body(tester).bottom, _windowSize.height);
  });

  testWidgets('the right column of the tablet layout keeps only the inset of its own edge', (WidgetTester tester) async {
    await _pumpPage(tester, const EdgeInsets.only(left: 59, right: 59), removeLeft: true);
    expect(_body(tester).left, 0);
    expect(_body(tester).right, _windowSize.width - 59);
  });

  testWidgets('on iPhone Duo the page is left to lay itself out around the vertical bar', (WidgetTester tester) async {
    isIPhoneDuo = true;
    await _pumpPage(tester, const EdgeInsets.only(right: 84, bottom: 34));
    expect(_body(tester).left, 0);
    expect(_body(tester).right, _windowSize.width);
  });
}
