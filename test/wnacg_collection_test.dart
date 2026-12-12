import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhentai/src/exception/eh_site_exception.dart';
import 'package:jhentai/src/model/gallery.dart';
import 'package:jhentai/src/model/gallery_detail.dart';
import 'package:jhentai/src/model/gallery_page.dart';
import 'package:jhentai/src/model/gallery_tag.dart';
import 'package:jhentai/src/model/gallery_thumbnail.dart';
import 'package:jhentai/src/model/series.dart';
import 'package:jhentai/src/network/eh_request.dart';
import 'package:jhentai/src/network/wnacg_series.dart';
import 'package:jhentai/src/service/log.dart';
import 'package:jhentai/src/utils/eh_spider_parser.dart';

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

/// Answers each address with the page given for it.
class _Site implements HttpClientAdapter {
  _Site(this.pages);

  final Map<String, String> pages;
  final List<String> asked = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final String address = options.uri.toString();
    asked.add(address);
    final String? page = pages[address];
    if (page == null) {
      return ResponseBody.fromString('not found', 404);
    }
    return ResponseBody.fromString(
      page,
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>['text/html; charset=UTF-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

// Pages with the structure the site served on 2026-12-13, with made-up
// content.

const String _host = 'https://www.wn07.ru';

String _chapterLink(int aid, int number, {int collection = 500}) =>
    '<a class="tagshow" data-chid="$aid" href="/photos-slide-aid-$aid-sid-$collection.html" title="Chapter $number of the book · 10P · 2026-10-${number.toString().padLeft(2, '0')}">第$number話 the book $number</a>';

/// A collection: `章節：` where a gallery has `頁數：`, its tags, and below
/// them the list of its chapters, which uses the class of the tags.
String _collectionPage({required List<int> chapters, int firstNumber = 1, int total = 14, String order = 'asc', bool linksToSecondPage = true}) => '''
<html><body>
<div id="bodywrap" class="userwrap">
    <h2>The collected book</h2>
    <div class="asTB">
        <div class="asTBcell uwthumb">
            <img alt="The collected book" src="//t.example.test/data/t/0500.jpg" width="240" height="302">
            <a id="reader-btn" class="btn" href="/photos-slide-aid-${chapters.first}-sid-500.html">開始閱讀</a>
        </div>
        <div class="asTBcell uwconn">
            <label>分類：雜誌&短篇／漢化</label><label>章節：$total 話</label><label title="x">收藏：7</label>
            <div class="addtags">標籤：<a class="tagshow" href="/albums-index-tag-first.html">first tag</a><a class="tagshow" href="/albums-index-tag-second.html">second tag</a><a class="btnNarrow">+TAG</a></div>
        </div>
        <div class="asTBcell uwuinfo">
            <a href="/users-index-uid-1.html"><img src="//t.example.test/avatar.jpg" class="img_108x108 f_l" >
            <p>the uploader</p></a>
        </div>
    </div>
</div>
<div id="bodywrap" class="cc">
    <div class="cc filter sr_filter" id="sr_pub" data-order="$order" data-mode="list" data-aid="500" data-page="1" data-total="$total" data-per="12" data-pageurl="/photos-index-aid-500-page-%5B%23page%23%5D.html">
        <span class="sr_label">章節目錄：</span>
    </div>
    <div class="sr_compact">
        ${[for (int i = 0; i < chapters.length; i++) _chapterLink(chapters[i], order == 'asc' ? firstNumber + i : firstNumber - i)].join('\n        ')}
        <div class="clear"></div>
    </div>
    <div class="bot_toolbar cc"><div class="f_left paginator"> <span class="thispage">1</span> ${linksToSecondPage ? '<a href="/photos-index-aid-500-page-2.html">2</a>' : ''}</div><div class="f_right sr_count">共 $total 話</div></div>
</div>
</body></html>
''';

/// A gallery of its own, which is what a chapter is.
String _galleryPage(int aid, int pageCount) => '''
<html><body>
<div id="bodywrap" class="userwrap">
    <h2>The book, part $aid</h2>
    <div class="asTB">
        <div class="asTBcell uwthumb"><img alt="x" src="//t.example.test/data/t/$aid.jpg" width="240" height="302"></div>
        <div class="asTBcell uwconn">
            <label>分類：雜誌&短篇／漢化</label><label>頁數：${pageCount}P</label>
            <div class="addtags">標籤：<a class="tagshow" href="/albums-index-tag-first.html">first tag</a></div>
        </div>
        <div class="asTBcell uwuinfo"><a href="/users-index-uid-1.html"><p>the uploader</p></a></div>
    </div>
</div>
</body></html>
''';

String _imageList(int aid, int pageCount) =>
    'document.writeln("		var imglist = [${[for (int i = 1; i <= pageCount; i++) r'{ url: fast_img_host+\"//img.example.test/data/' '$aid/$i' r'.jpg\", caption: \"[' '$i' r']\"}'].join(',')}'
    r',{ url: fast_img_host+\"/themes/weitu/images/bg/shoucang.jpg\", caption: \"喜歡紳士漫畫的同學請加入收藏哦！\"}];");';

/// A list of the site: a collection is marked 合集 and says how many
/// chapters it has; a gallery says how many images. The time is a date.
const String _listPage = '''
<html><body>
<div id="bodywrap"><div class="gallary_wrap"><ul class="cc">
<li class="li gallary_item">
    <div class="pic_box cate-10">
        <a href="/photos-index-aid-500.html" title="The collected book"><img alt="x" src="//t.example.test/data/t/0500.jpg" /></a><span class="sr_tags"><span class="sr_ctag">合集</span></span>
    </div>
    <div class="info">
        <div class="title"><a href="/photos-index-aid-500.html" title="The collected book">The collected book</a></div>
        <div class="info_col">
            14話，
                更新於2026-12-13
        </div>
    </div>
</li>
<li class="li gallary_item">
    <div class="pic_box cate-10">
        <a href="/photos-index-aid-601.html" title="The book, part 601"><img alt="x" src="//t.example.test/data/t/601.jpg" /></a>
    </div>
    <div class="info">
        <div class="title"><a href="/photos-index-aid-601.html" title="The book, part 601">The book, part 601</a></div>
        <div class="info_col">
            26張圖片，
                創建於2026-12-12
        </div>
    </div>
</li>
</ul></div></div>
</body></html>
''';

Map<String, String> _site({int total = 14}) => <String, String>{
      '$_host/photos-index-aid-500.html': _collectionPage(chapters: <int>[for (int i = 601; i <= 612; i++) i], total: total),
      '$_host/photos-index-aid-500-page-2.html': _collectionPage(chapters: <int>[for (int i = 613; i < 601 + total; i++) i], firstNumber: 13, total: total),
      '$_host/photos-index-aid-601.html': _galleryPage(601, 2),
      '$_host/photos-gallery-aid-601.html': _imageList(601, 2),
      '$_host/photos-index-aid-602.html': _galleryPage(602, 3),
      '$_host/photos-gallery-aid-602.html': _imageList(602, 3),
    };

void main() {
  late EHRequest requests;
  late _Site site;

  void open(Map<String, String> pages) {
    site = _Site(pages);
    ehRequest = requests = EHRequest()..useDioForTest(Dio()..httpClientAdapter = site);
  }

  setUp(() {
    log = _SilentLogService();
    open(_site());
  });

  test('in a list, a collection says how many chapters it has where a gallery says its pages', () async {
    open(<String, String>{'$_host/albums-index-page-1.html': _listPage});
    final GalleryPageInfo page = await requests.requestGalleryPage(
      url: '$_host/albums.html',
      parser: EHSpiderParser.galleryPage2GalleryPageInfo,
    );

    final Gallery collection = page.gallerys[0];
    expect(collection.gid, 500);
    expect(collection.chapterCount, 14);
    expect(collection.pageCount, isNull);
    expect(collection.publishTime, '2026-12-13 00:00');

    final Gallery gallery = page.gallerys[1];
    expect(gallery.chapterCount, isNull);
    expect(gallery.pageCount, 26);
    expect(gallery.publishTime, '2026-12-12 00:00');

    expect(Gallery.fromJson(collection.toJson()).chapterCount, 14, reason: 'kept with a favorite');
    expect(gallery.toJson().containsKey('chapterCount'), isFalse);
  });

  test('a collection lists all its chapters in reading order, over the pages of its list', () async {
    final WnacgCollection collection = (await requests.wnacgCollection(500))!;

    expect(collection.title, 'The collected book');
    expect(collection.uploader, 'the uploader');
    expect(collection.chapters.map((WnacgChapterRef c) => c.aid), <int>[for (int i = 601; i <= 614; i++) i]);
    expect(collection.chapters.first.name, '第1話 the book 1');
    expect(collection.chapters.first.date, DateTime(2026, 10, 1));
    expect(collection.chapters.last.name, '第14話 the book 14');
    expect(site.asked, isNot(contains('$_host/photos-gallery-aid-500.html')), reason: 'a collection has no pages of its own to ask for');
  });

  test('the chapters of a collection are not taken for its tags', () async {
    final ({GalleryDetail galleryDetails, String apikey}) page = await requests.requestDetailPage(
      galleryUrl: '$_host/photos-index-aid-500.html',
      parser: EHSpiderParser.detailPage2GalleryAndDetailAndApikey,
    );
    expect(
      page.galleryDetails.tags.values.expand((List<GalleryTag> tags) => tags).map((GalleryTag tag) => tag.tagData.key),
      <String>['first tag', 'second tag'],
    );
  });

  test('listed last first for a reader who chose so, the chapters still come in reading order', () async {
    open(<String, String>{
      '$_host/photos-index-aid-500.html': _collectionPage(chapters: <int>[603, 602, 601], firstNumber: 3, total: 3, order: 'desc', linksToSecondPage: false),
    });
    final WnacgCollection collection = (await requests.wnacgCollection(500))!;
    expect(collection.chapters.map((WnacgChapterRef c) => c.aid), <int>[601, 602, 603]);
    expect(collection.chapters.first.name, '第1話 the book 1');
  });

  test('a gallery of its own is not a collection, and not a chapter until a collection lists it', () async {
    expect(await requests.wnacgCollection(601), isNull);
    expect(requests.wnacgSeries.isChapter(wnacgGalleryUrl(601)), isFalse);

    await requests.wnacgCollection(500);
    expect(requests.wnacgSeries.isChapter(wnacgGalleryUrl(601)), isTrue);
    expect(requests.wnacgSeries.isChapter(wnacgGalleryUrl(500)), isFalse, reason: 'the collection itself');
  });

  test('a chapter comes with its collection: where it stands, its own title and its pages', () async {
    await requests.wnacgCollection(500);
    final SeriesBundle bundle = await requests.wnacgSeries.bundle(wnacgGalleryUrl(602));

    expect(bundle.seriesId, 500);
    expect(bundle.seriesUrl.gid, 500);
    expect(bundle.seriesTitle, 'The collected book');
    expect(bundle.isMultiChapter, isTrue);
    expect(bundle.chapters.length, 14);
    expect(bundle.chapterIndex, 1);
    expect(bundle.chapterId, 602);
    expect(bundle.title, 'The book, part 602');
    expect(bundle.pageCount, 3);
    expect(bundle.pageThumbnails().map((GalleryThumbnail t) => t.href), <String>['wn://602/1', 'wn://602/2', 'wn://602/3']);
    expect(await requests.wnacgSeries.chapterPageCount(wnacgGalleryUrl(601)), 2);
    expect(requests.wnacgSeries.chapterTitle(bundle, 0), 'The collected book 第1話 the book 1');
  });

  test('a favorite keeps the chapter count without an artificial zero page count', () async {
    await requests.wnacgCollection(500);
    final Gallery snapshot = Gallery.fromJson(jsonDecode(jsonEncode(requests.wnacgCollectionGallery(500))));
    expect(snapshot.chapterCount, 14);
    expect(snapshot.pageCount, isNull);
  });

  test('refresh drops removed chapters but leaves a chapter now listed by another collection alone', () async {
    await requests.wnacgCollection(500);
    site.pages['$_host/photos-index-aid-501.html'] = _collectionPage(chapters: [602, 700], total: 2, linksToSecondPage: false);
    await requests.wnacgCollection(501);
    site.pages['$_host/photos-index-aid-500.html'] = _collectionPage(chapters: [603, 604], total: 2, linksToSecondPage: false);
    final WnacgCollection? updated = await requests.wnacgCollection(500, refresh: true);
    expect(requests.wnacgSeries.isChapter(wnacgGalleryUrl(601)), isFalse);
    expect(requests.wnacgCollectionOfChapter(602)?.id, 501);
    expect(requests.wnacgCollectionOfChapter(603), same(updated));
  });

  test('a broken second page leaves the complete collection and the chapter lookup intact', () async {
    final WnacgCollection? previous = await requests.wnacgCollection(500);
    site.pages['$_host/photos-index-aid-500-page-2.html'] = '<html></html>';
    await expectLater(requests.wnacgCollection(500, refresh: true), throwsA(isA<EHSiteException>()));
    expect(await requests.wnacgCollection(500), same(previous));
    expect(requests.wnacgCollectionOfChapter(614), same(previous));
  });

  test('a chapter keeps its progress where reading it by itself does, the collection its own records apart', () {
    expect(wnacgReadingService.keyOfChapter(601), wnacgGalleryUrl(601).contentKey);
    expect(wnacgReadingService.keyOfChapter(601), 'wn:601');
    expect(wnacgReadingService.keyOfChapters(500), 'wnc:chapters:500');
    expect(wnacgReadingService.keyOfPages(601), 'wnc:pages:601');
  });

  test('asked for again, a chapter brings the chapters its collection got since', () async {
    open(_site(total: 13));
    expect((await requests.wnacgCollection(500))!.chapters.length, 13);

    site.pages.addAll(_site());
    await requests.requestDetailPage(
      galleryUrl: '$_host/photos-index-aid-601.html',
      useCacheIfAvailable: false,
      parser: EHSpiderParser.detailPage2GalleryAndDetailAndApikey,
    );

    final SeriesBundle bundle = await requests.wnacgSeries.bundle(wnacgGalleryUrl(601));
    expect(bundle.chapters.length, 14);
    expect(requests.wnacgSeries.isChapter(wnacgGalleryUrl(614)), isTrue);
  });
}
