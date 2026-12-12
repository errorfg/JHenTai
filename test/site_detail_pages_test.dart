import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhentai/src/model/gallery_detail.dart';
import 'package:jhentai/src/model/gallery_tag.dart';
import 'package:jhentai/src/network/eh_request.dart';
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

// The pages below have the structure the sites served on 2026-12-13, with
// made-up content.

/// A wnacg gallery: each tag is a link with the class `tagshow`, beside the
/// button that adds tags; the uploader is in the cell after.
const String _wnDetail = '''
<html><body>
<div id="bodywrap" class="userwrap">
    <h2>A book for the test</h2>
    <div class="asTB">
        <div class="asTBcell uwthumb">
            <img alt="A book for the test" src="//t.example.test/data/t/0001.jpg" width="240" height="302">
            <a id="reader-btn" class="btn" style="width:130px;" href="/photos-slist-aid-77.html">開始閱讀</a>
        </div>
        <div class="asTBcell uwconn">
            <label>分類：同人誌／漢化</label><label>頁數：2P</label><label title="x">收藏：3</label>
            <div class="addtags">標籤：<a class="tagshow" href="/albums-index-tag-first.html">first tag</a><a class="tagshow" href="/albums-index-tag-second.html">second tag</a><a onclick="alert('x')" class="btnNarrow" style="margin-left:15px;">+TAG</a>				<label class="inline_edit f_r" style="display:none;">
					<a class="btnNarrow" style="display:none;">+TAG</a>
					<a class="btnNarrow">+TAG</a>
				</label>
			</div>
            <p id="rm-state" style="display:none;"></p>
        </div>
        <div class="asTBcell uwuinfo">
            <a href="/users-index-uid-1.html"><img src="//t.example.test/avatar.jpg" class="img_108x108 f_l" >
            <p>the uploader</p></a>
            <p>投搞作品 <font color="#D70202">14</font> 部</p>
            <p>關注 <font color="#1382EB">0</font></p>
        </div>
    </div>
</div>
</body></html>
''';

const String _wnImages = r'''
document.writeln("	<script>");
document.writeln("		var imglist = [{ url: fast_img_host+\"//img.example.test/data/0001.jpg\", caption: \"[01]\"},{ url: fast_img_host+\"//img.example.test/data/0002.jpg\", caption: \"[02]\"},{ url: fast_img_host+\"/themes/weitu/images/bg/shoucang.jpg\", caption: \"喜歡紳士漫畫的同學請加入收藏哦！\"}];");
document.writeln("");
document.writeln("		$(function(){");
document.writeln("			imgscroll.beLoad($(\"#img_list\"),imglist,hash);");
''';

/// An nhentai.to gallery: its data is the object given to N.gallery(), with
/// trailing commas, followed by a comment and a guarded gallery.init().
const String _nhToGallery = '''
<html><body>
<div id="cover"><a href="/g/5/1/"><img src="https://cdn.example.test/galleries/900/cover.jpg" /></a></div>
<div id="thumbnail-container">
  <div class="thumb-container"><a class="gallerythumb" href="/g/5/1/"><img class="lazyload" data-src="https://cdn.example.test/galleries/900/1t.jpg" /></a></div>
  <div class="thumb-container"><a class="gallerythumb" href="/g/5/2/"><img class="lazyload" data-src="https://cdn.example.test/galleries/900/2t.jpg" /></a></div>
</div>
<script>
        var gallery = new N.gallery({
            "id": 4000,
            "media_id": "900",
            "title": {
                "english": "A {book} for the test",
                "japanese": "テストの本",
                "pretty": "A book"
            },
            "images": {
                "pages": [{"t":"j","w":1275,"h":1844},{"t":"j","w":1268,"h":1844}],
                "cover": {"t":"j","w":350,"h":506},
                "thumbnail": {"t":"j","w":250,"h":362},
            },
            "scanlator": "",
            "upload_date": 1589352571,
            "tags": [{"id":19,"nh_id":"12227","type":"language","name":"english","url":"\\/language\\/english\\/","count":1,"pivot":{"book_id":4000,"tag_id":19}}],
            "num_pages": 2,
        });
        // Isolate the reader init: some books trigger a null-id error inside
        // N.gallery.init(); without this guard it would halt everything below
        // (favorite button, like/dislike, show-more).
        try { gallery.init(); } catch (e) { if (window.console) console.warn('gallery.init skipped:', e); }

        (function() {
            var other = {"later": "braces"};
        })();
</script>
</body></html>
''';

void main() {
  late EHRequest requests;

  setUp(() {
    log = _SilentLogService();
  });

  Future<GalleryDetail> detailOf(String galleryUrl, Map<String, String> pages) async {
    requests = EHRequest()..useDioForTest(Dio()..httpClientAdapter = _Site(pages));
    final ({GalleryDetail galleryDetails, String apikey}) page = await requests.requestDetailPage(
      galleryUrl: galleryUrl,
      parser: EHSpiderParser.detailPage2GalleryAndDetailAndApikey,
    );
    return page.galleryDetails;
  }

  test('a wnacg gallery shows its tags and its uploader', () async {
    final GalleryDetail detail = await detailOf('https://www.wn07.ru/photos-index-aid-77.html', <String, String>{
      'https://www.wn07.ru/photos-index-aid-77.html': _wnDetail,
      'https://www.wn07.ru/photos-gallery-aid-77.html': _wnImages,
    });

    expect(detail.rawTitle, 'A book for the test');
    expect(detail.pageCount, 2);
    expect(
      detail.tags.values.expand((List<GalleryTag> tags) => tags).map((GalleryTag tag) => tag.tagData.key),
      <String>['first tag', 'second tag'],
      reason: 'the two tags, not the buttons that add tags',
    );
    expect(detail.uploader, 'the uploader');
  });

  test('an nhentai.to gallery is read whatever the page puts after its data', () async {
    final GalleryDetail detail = await detailOf('https://nhentai.to/g/5/', <String, String>{
      'https://nhentai.to/g/5/': _nhToGallery,
    });

    expect(detail.rawTitle, 'A {book} for the test');
    expect(detail.japaneseTitle, 'テストの本');
    expect(detail.pageCount, 2);
  });
}
