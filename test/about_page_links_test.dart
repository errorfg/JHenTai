import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhentai/src/pages/setting/about/setting_about_page.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  testWidgets('the About page sends the reader to this fork: its repository and its wiki', (WidgetTester tester) async {
    PackageInfo.setMockInitialValues(
      appName: 'JHenTai',
      packageName: 'top.jtmonster.jhentai',
      version: '8.2.2',
      buildNumber: '393',
      buildSignature: '',
    );
    final List<String> opened = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (MethodCall call) async {
        if (call.method == 'launch') {
          opened.add((call.arguments as Map<dynamic, dynamic>)['url'] as String);
        }
        return true;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/url_launcher'),
          null,
        ));

    await tester.pumpWidget(const MaterialApp(home: SettingAboutPage()));
    await tester.pumpAndSettle();

    expect(find.text('https://github.com/errorfg/JHenTai'), findsOneWidget);
    expect(find.text('https://github.com/errorfg/JHenTai/wiki'), findsOneWidget);
    expect(find.textContaining('jiangtian616'), findsNothing, reason: 'no address of the upstream repository on this page');

    await tester.tap(find.text('Q&A'));
    await tester.pumpAndSettle();
    expect(opened, <String>['https://github.com/errorfg/JHenTai/wiki']);
  });
}
