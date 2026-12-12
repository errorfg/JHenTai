import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/database/database.dart';
import 'package:jhentai/src/model/gallery.dart';
import 'package:jhentai/src/model/gallery_image.dart';
import 'package:jhentai/src/model/gallery_tag.dart';
import 'package:jhentai/src/model/series.dart';
import 'package:jhentai/src/network/wnacg_series.dart';
import 'package:jhentai/src/service/cloud/pending_sync_tracker.dart';
import 'package:jhentai/src/service/gallery_download_service.dart';
import 'package:jhentai/src/service/history_service.dart';
import 'package:jhentai/src/service/isolate_service.dart';
import 'package:jhentai/src/service/local_config_service.dart';
import 'package:jhentai/src/service/log.dart';
import 'package:jhentai/src/service/read_progress_service.dart';
import 'package:jhentai/src/setting/style_setting.dart';
import 'package:jhentai/src/widget/eh_gallery_list_card_.dart';
import 'package:jhentai/src/widget/series_chapter_dialog.dart';
import 'package:jhentai/src/widget/series_chapter_download_dialog.dart';

class _Downloads extends GalleryDownloadService {
  @override
  bool containGallery(int gid) => gid == 601 || gid == wnacgGalleryUrl(602).storageGid;
}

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

/// Runs JSON work inline; the app's isolate is not started in tests.
class _InlineIsolateService extends IsolateService {
  @override
  Future<String> jsonEncodeAsync(Object object) async => jsonEncode(object);

  @override
  Future<dynamic> jsonDecodeAsync(String string) async => jsonDecode(string);
}

/// A collection of six chapters, each a gallery with a number of its own.
const int _collection = 500;
const List<int> _chapters = <int>[601, 602, 603, 604, 605, 606];

Gallery _card({required int gid, int? pageCount, int? chapterCount}) => Gallery(
      galleryUrl: wnacgGalleryUrl(gid),
      title: 'The collected book',
      category: 'Manga',
      cover: GalleryImage(url: 'https://cdn.example.test/cover.jpg'),
      pageCount: pageCount,
      chapterCount: chapterCount,
      rating: 0,
      hasRated: false,
      favoriteTagIndex: null,
      favoriteTagName: null,
      language: null,
      uploader: null,
      publishTime: '',
      isExpunged: false,
      tags: LinkedHashMap<String, List<GalleryTag>>(),
    );

void main() {
  late AppDb db;

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    log = _SilentLogService();
    isolateService = _InlineIsolateService();
    wnacgReadingService = WnacgReadingService();
  });

  Future<void> prepare(WidgetTester tester) async {
    await tester.runAsync(() async {
      appDb = db = AppDb.forTesting(NativeDatabase.memory());
      pendingSyncTracker = PendingSyncTracker();
      readProgressService = ReadProgressService();
      historyService = HistoryService();
      localConfigService = LocalConfigService();
    });
    Get.testMode = true;
    Get.put<ReadProgressService>(readProgressService, permanent: true);
    Get.addTranslations(<String, Map<String, String>>{
      'en_US': <String, String>{'chapterCountShort': '@count ch.'},
    });
    Get.locale = const Locale('en', 'US');
    addTearDown(Get.reset);
    final Directory cache = Directory.systemTemp.createTempSync('wn_card_test');
    addTearDown(() => cache.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall call) async => cache.path,
    );
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> show(WidgetTester tester, Gallery gallery) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EHGalleryListCard(
              key: UniqueKey(),
              gallery: gallery,
              downloaded: false,
              listMode: ListMode.listWithoutTags,
              handleTapCard: (_) {},
            ),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    // The card first looks whether this is a collection that was opened, and
    // then, as it is not, reads the gallery's own progress.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
  }

  testWidgets('the chapter badge and picker distinguish EH 601 from wnacg 601 and 602', (WidgetTester tester) async {
    await prepare(tester);
    final GalleryDownloadService previous = galleryDownloadService;
    addTearDown(() => galleryDownloadService = previous);
    galleryDownloadService = _Downloads();
    final chapters = [for (final id in [601, 602]) SeriesChapter(id: id, url: wnacgGalleryUrl(id), name: 'Chapter $id')];
    await tester.pumpWidget(MaterialApp(home: SeriesChapterDownloadDialog(chapters: chapters, currentChapterId: 601)));
    final tiles = tester.widgetList<CheckboxListTile>(find.byType(CheckboxListTile)).toList();
    expect(tiles.first.onChanged, isNotNull);
    expect(tiles.last.onChanged, isNull);

    await tester.pumpWidget(MaterialApp(
      home: SeriesChapterDialog(reading: wnacgReadingService, chapters: chapters, currentChapterId: 601, onTap: (_) {}),
    ));
    expect(find.descendant(of: find.byKey(const Key('seriesChapter:601')), matching: find.byIcon(Icons.download_done)), findsNothing);
    expect(find.descendant(of: find.byKey(const Key('seriesChapter:602')), matching: find.byIcon(Icons.download_done)), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.runAsync(db.close);
  });

  testWidgets('the card of a collection says how many chapters it has, and once it has been read where it stands', (WidgetTester tester) async {
    await prepare(tester);

    // As the list gives it, never opened.
    await show(tester, _card(gid: _collection, chapterCount: 6));
    expect(find.text('6 ch.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    // A favorite saved before the fix also has a page count of zero.
    await show(tester, _card(gid: _collection, chapterCount: 6, pageCount: 0));
    expect(find.text('6 ch.'), findsOneWidget);
    expect(find.text('0P'), findsNothing);

    // Opened: its chapters are known; two read, the third at page 15 of 30.
    await tester.runAsync(() async {
      await wnacgReadingService.remember(albumId: _collection, chapterIds: _chapters);
      await wnacgReadingService.markRead(<int>[601, 602]);
      await wnacgReadingService.remember(albumId: _collection, pageCounts: <int, int>{603: 30}, openedChapterId: 603);
      await readProgressService.updateReadProgress(wnacgReadingService.keyOfChapter(603), 14);
    });
    await show(tester, _card(gid: _collection, chapterCount: 6));

    expect(find.text('3/6 · P15/30'), findsOneWidget);
    final CircularProgressIndicator ring = tester.widget(find.byType(CircularProgressIndicator));
    expect(ring.value, closeTo(0.5, 1e-9));
    expect(find.text('6 ch.'), findsOneWidget);

    await tester.runAsync(db.close);
  });

  testWidgets('a chapter read from the collection shows that progress on its own card, as a gallery', (WidgetTester tester) async {
    await prepare(tester);
    await tester.runAsync(() async {
      await wnacgReadingService.remember(albumId: _collection, chapterIds: _chapters);
      await readProgressService.updateReadProgress(wnacgReadingService.keyOfChapter(603), 14);
    });

    await show(tester, _card(gid: 603, pageCount: 30));

    expect(find.text('30P'), findsOneWidget);
    expect(find.textContaining('/6'), findsNothing, reason: 'a gallery of its own on its card');
    final CircularProgressIndicator ring = tester.widget(find.byType(CircularProgressIndicator));
    expect(ring.value, closeTo(0.5, 1e-9));

    await tester.runAsync(db.close);
  });
}
