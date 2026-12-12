import 'dart:collection';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/database/database.dart';
import 'package:jhentai/src/enum/config_enum.dart';
import 'package:jhentai/src/exception/eh_parse_exception.dart';
import 'package:jhentai/src/l18n/en_US.dart';
import 'package:jhentai/src/l18n/ko_KR.dart';
import 'package:jhentai/src/l18n/pt_BR.dart';
import 'package:jhentai/src/l18n/ru_RU.dart';
import 'package:jhentai/src/l18n/zh_CN.dart';
import 'package:jhentai/src/l18n/zh_TW.dart';
import 'package:jhentai/src/model/gallery.dart';
import 'package:jhentai/src/model/gallery_image.dart';
import 'package:jhentai/src/model/gallery_page.dart';
import 'package:jhentai/src/model/gallery_tag.dart';
import 'package:jhentai/src/model/gallery_url.dart';
import 'package:jhentai/src/model/tag_set.dart';
import 'package:jhentai/src/network/eh_request.dart';
import 'package:jhentai/src/pages/setting/eh/tagsets/tag_sets_page.dart';
import 'package:jhentai/src/pages/setting/eh/tagsets/tag_sets_page_logic.dart';
import 'package:jhentai/src/pages/setting/eh/tagsets/tag_sets_page_state.dart';
import 'package:jhentai/src/pages/watched/watched_page_logic.dart';
import 'package:jhentai/src/service/local_config_service.dart';
import 'package:jhentai/src/service/log.dart';
import 'package:jhentai/src/service/watched_progress_service.dart';
import 'package:jhentai/src/setting/my_tags_setting.dart';
import 'package:jhentai/src/setting/user_setting.dart';
import 'package:jhentai/src/utils/eh_spider_parser.dart';
import 'package:jhentai/src/widget/eh_tag_edit_dialog.dart';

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

class _FakeWatchedLogic extends WatchedPageLogic {
  final List<GalleryPageInfo> pages;
  int fetchCount = 0;

  _FakeWatchedLogic(this.pages);

  @override
  // ignore: must_call_super
  Future<void> onInit() async {}

  @override
  Future<GalleryPageInfo> getGalleryPage({String? prevGid, String? nextGid, DateTime? seek}) async {
    final int idx = fetchCount;
    fetchCount++;
    if (idx < pages.length) {
      return pages[idx];
    }
    return GalleryPageInfo(gallerys: <Gallery>[]);
  }

  @override
  Future<List<Gallery>> postHandleNewGallerys(List<Gallery> gallerys, {bool cleanDuplicate = true}) async => gallerys;
}

class _OfflineTagSetsLogic extends TagSetsLogic {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _TagSetRequests extends EHRequest {
  final List<int> groups = [1, 2];
  final List<({int number, bool enabled, String? color})> updates = [];

  @override
  Future<T> requestMyTagsPage<T>({int tagSetNo = 1, required HtmlParser<T> parser}) async {
    return MyTagsPageInfo(
      currentTagSetNo: tagSetNo,
      tagSets: [for (final int number in groups) TagSetSummary(number: number, name: 'Group $number')],
      tagSetEnable: tagSetNo == 1,
      tagSetBackgroundColor: tagSetNo == 2 ? const Color(0xff112233) : null,
      tags: [],
      apikey: 'test',
      canCreate: true,
      canDelete: tagSetNo != 1,
    ) as T;
  }

  @override
  Future<T> requestUpdateTagSet<T>({required int tagSetNo, required bool enable, required String? color, HtmlParser<T>? parser}) async {
    updates.add((number: tagSetNo, enabled: enable, color: color));
    return null as T;
  }

  @override
  Future<void> requestDeleteTagSet({required int tagSetNo}) async {
    groups.remove(tagSetNo);
  }
}

Gallery _makeGallery(int gid, List<(String, String)> rawTags) {
  final LinkedHashMap<String, List<GalleryTag>> tags = LinkedHashMap<String, List<GalleryTag>>();
  for (final (String ns, String key) in rawTags) {
    tags.putIfAbsent(ns, () => <GalleryTag>[]).add(
          GalleryTag(tagData: TagData(namespace: ns, key: key)),
        );
  }
  return Gallery(
    galleryUrl: GalleryUrl(isEH: false, gid: gid, token: 'abcdef1234'),
    title: 'Gallery $gid',
    category: 'Doujinshi',
    cover: GalleryImage(url: 'https://ehgt.org/t/$gid.jpg', width: 250, height: 350),
    pageCount: 24,
    rating: 4.5,
    hasRated: false,
    language: 'japanese',
    uploader: 'uploader',
    publishTime: '2026-12-12 10:00',
    isExpunged: false,
    tags: tags,
  );
}

WatchedTag _makeWatchedTag(
  int id,
  String ns,
  String key, {
  bool watched = true,
  bool hidden = false,
  int weight = 10,
}) {
  return WatchedTag(
    tagId: id,
    tagData: TagData(namespace: ns, key: key),
    watched: watched,
    hidden: hidden,
    weight: weight,
  );
}

void main() {
  setUp(() {
    log = _SilentLogService();
    appDb = AppDb.forTesting(NativeDatabase.memory());
    Get.testMode = true;
    myTagsSetting = MyTagsSetting();
    watchedProgressService = WatchedProgressService()..flushDelay = const Duration(days: 1);
    Get.put<WatchedProgressService>(watchedProgressService, permanent: true);
  });

  tearDown(() async {
    Get.reset();
    await appDb.close();
  });

  group('EHSpiderParser mytags parsing', () {
    test('parses tag set names, counts, create/delete capabilities, and tags', () {
      const String html = '''
<html><body>
<div id="outer">
<script type="text/javascript">
var apiuid = 12345;
var apikey = "abc123def";
var tagset_name = "author (fav)";
</script>
<div id="tagset_outer">
  <div>
    <select onchange="document.location='/mytags?tagset='+this.value">
      <option value="1">Tagset #1 (99)</option>
      <option value="2" selected="selected">author (fav) (98)</option>
      <option value="3">Tagset #3 (100)</option>
    </select>
    <input type="button" value="Rename" onclick="do_tagset_rename()" />
    <input type="button" value="New Tagset" onclick="do_tagset_create()" />
    <input type="button" value="Delete Tagset" onclick="do_tagset_delete()" />
  </div>
  <input type="checkbox" id="tagset_enable" checked="checked" />
  <input type="text" id="tagcolor" value="#3377FF" />
</div>
<div id="usertags_outer">
  <div id="usertag_0"></div>
  <div id="usertag_101">
    <div id="tagpreview_101" title="artist:alice"></div>
    <input type="checkbox" id="tagwatch_101" checked="checked" />
    <input type="checkbox" id="taghide_101" />
    <input type="text" id="tagcolor_101" value="" />
    <input type="text" id="tagweight_101" value="15" />
  </div>
  <div id="usertag_102">
    <div id="tagpreview_102" title="female:glasses"></div>
    <input type="checkbox" id="tagwatch_102" />
    <input type="checkbox" id="taghide_102" checked="checked" />
    <input type="text" id="tagcolor_102" value="#DF4646" />
    <input type="text" id="tagweight_102" value="-20" />
  </div>
</div>
</div>
</body></html>
''';

      final MyTagsPageInfo info = EHSpiderParser.myTagsPage2TagSetNamesAndTagSetsAndApikey(Headers(), html);
      expect(info.currentTagSetNo, 2);
      expect(info.apikey, 'abc123def');
      expect(info.tagSetEnable, isTrue);
      expect(info.canCreate, isTrue);
      expect(info.canDelete, isTrue);
      expect(info.tagSets.length, 3);

      expect(info.tagSets[0].number, 1);
      expect(info.tagSets[0].name, 'Tagset #1');
      expect(info.tagSets[0].count, 99);
      expect(info.tagSets[0].isFull, isFalse);
      expect(info.tagSets[0].remaining, 1);

      expect(info.tagSets[1].number, 2);
      expect(info.tagSets[1].name, 'author (fav)');
      expect(info.tagSets[1].count, 98);

      expect(info.tagSets[2].number, 3);
      expect(info.tagSets[2].name, 'Tagset #3');
      expect(info.tagSets[2].count, 100);
      expect(info.tagSets[2].isFull, isTrue);
      expect(info.tagSets[2].remaining, 0);

      expect(info.tags.length, 2);
      expect(info.tags[0].tagData.namespace, 'artist');
      expect(info.tags[0].tagData.key, 'alice');
      expect(info.tags[0].watched, isTrue);
      expect(info.tags[0].hidden, isFalse);
      expect(info.tags[0].weight, 15);
      expect(info.tags[1].watched, isFalse);
      expect(info.tags[1].hidden, isTrue);
      expect(info.tags[1].weight, -20);
    });

    test('detects disabled create/delete controls and disabled tag set', () {
      const String html = '''
<html><body>
<script>var apikey = "k1";</script>
<div id="tagset_outer">
  <div>
    <select><option value="1" selected="selected">Tagset #1 (5)</option></select>
    <input type="button" value="New Tagset" onclick="do_tagset_create()" disabled="disabled" />
  </div>
  <input type="checkbox" id="tagset_enable" />
</div>
<div id="usertags_outer"></div>
</body></html>
''';
      final MyTagsPageInfo info = EHSpiderParser.myTagsPage2TagSetNamesAndTagSetsAndApikey(Headers(), html);
      expect(info.tagSetEnable, isFalse);
      expect(info.canCreate, isFalse);
      expect(info.canDelete, isFalse);
    });
  });

  test('a page that is not /mytags fails to parse instead of reading as an empty tag set', () {
    const String html = '<html><body><div id="outer"><p>This page requires you to log on.</p></div></body></html>';
    expect(
      () => EHSpiderParser.myTagsPage2TagSetNamesAndTagSetsAndApikey(Headers(), html),
      throwsA(isA<EHParseException>()),
    );
  });

  test('the cached tag set keeps its tags when the page that parsed them empties its own list', () {
    final List<WatchedTag> parsed = <WatchedTag>[_makeWatchedTag(1, 'artist', 'alice'), _makeWatchedTag(2, 'female', 'glasses')];
    myTagsSetting.syncFromPageInfo(
      MyTagsPageInfo(
        currentTagSetNo: 1,
        tagSets: const <TagSetSummary>[TagSetSummary(number: 1, name: 'Tagset #1', count: 2)],
        tagSetEnable: true,
        tags: parsed,
        apikey: 'k1',
        canCreate: true,
        canDelete: false,
      ),
    );

    // What TagSetsLogic does with its list when another tag set is opened.
    parsed.clear();
    expect(myTagsSetting.onlineTags[1]!.tags.map((WatchedTag t) => t.tagId).toList(), <int>[1, 2]);
  });

  group('EHRequest mytags form encoding & redirect parsing', () {
    test('encodes multiple modify_usertags[] entries for mass move and delete', () {
      final String moveBody = EHRequest.encodeMyTagsMassFormBody(
        targetTagSetNo: 4,
        tagIds: <int>[101, 202, 303],
      );
      expect(
        moveBody,
        'usertag_action=mass&tagname_new=&tagcolor_new=&usertag_target=4&tagweight_new=10'
        '&modify_usertags%5B%5D=101&modify_usertags%5B%5D=202&modify_usertags%5B%5D=303',
      );

      final String deleteBody = EHRequest.encodeMyTagsMassFormBody(
        targetTagSetNo: 0,
        tagIds: <int>[55],
      );
      expect(deleteBody, contains('usertag_target=0'));
      expect(deleteBody, contains('modify_usertags%5B%5D=55'));
    });

    test('parses tagset number from 302 Location header', () {
      final Headers headers = Headers.fromMap(<String, List<String>>{
        HttpHeaders.locationHeader: <String>['https://exhentai.org/mytags?tagset=4'],
      });
      expect(EHRequest.parseRedirectTagSetNo(headers), 4);
      expect(EHRequest.parseRedirectTagSetNo(Headers()), isNull);
    });
  });

  group('Creator vs Other vs TagSet gallery matching', () {
    test('treats only artist and group as creators and excludes cosplayer', () {
      expect(isCreatorTagNamespace('artist'), isTrue);
      expect(isCreatorTagNamespace('group'), isTrue);
      expect(isCreatorTagNamespace('ARTIST'), isTrue);
      expect(isCreatorTagNamespace('cosplayer'), isFalse);
      expect(isCreatorTagNamespace('female'), isFalse);
      expect(isCreatorTagNamespace('character'), isFalse);
    });

    test('supports inclusive other-tags matching, tagset filtering, and ignores disabled/hidden tags', () {
      final Map<int, OnlineTagSet> tagSets = <int, OnlineTagSet>{
        1: OnlineTagSet(
          number: 1,
          name: 'Tagset #1',
          enable: true,
          tags: <WatchedTag>[
            _makeWatchedTag(1, 'artist', 'alice'),
            _makeWatchedTag(2, 'female', 'glasses'),
            _makeWatchedTag(3, 'cosplayer', 'cosp_a'),
            _makeWatchedTag(4, 'artist', 'blocked_artist', watched: false, hidden: true),
          ],
        ),
        2: OnlineTagSet(
          number: 2,
          name: 'author',
          enable: true,
          tags: <WatchedTag>[
            _makeWatchedTag(5, 'group', 'circle_b'),
          ],
        ),
        3: OnlineTagSet(
          number: 3,
          name: 'disabled_set',
          enable: false,
          tags: <WatchedTag>[
            _makeWatchedTag(6, 'artist', 'disabled_artist'),
          ],
        ),
      };

      final Gallery creatorOnly = _makeGallery(1001, [('artist', 'alice')]);
      final Gallery groupOnly = _makeGallery(1002, [('group', 'circle_b')]);
      final Gallery bothCreatorAndOther = _makeGallery(1003, [('artist', 'alice'), ('female', 'glasses')]);
      final Gallery otherOnly = _makeGallery(1004, [('female', 'glasses')]);
      final Gallery cosplayerOnly = _makeGallery(1005, [('cosplayer', 'cosp_a')]);
      final Gallery disabledOrHidden = _makeGallery(1006, [('artist', 'disabled_artist'), ('artist', 'blocked_artist')]);

      final WatchedGalleryMatch mCreatorOnly = matchWatchedGalleryWithTagSets(creatorOnly, tagSets);
      expect(mCreatorOnly.matches(const WatchedGalleryFilter.creators()), isTrue);
      expect(mCreatorOnly.matches(const WatchedGalleryFilter.other()), isFalse);
      expect(mCreatorOnly.matches(const WatchedGalleryFilter.tagSet(1)), isTrue);
      expect(mCreatorOnly.matches(const WatchedGalleryFilter.tagSet(2)), isFalse);

      final WatchedGalleryMatch mGroupOnly = matchWatchedGalleryWithTagSets(groupOnly, tagSets);
      expect(mGroupOnly.matches(const WatchedGalleryFilter.creators()), isTrue);
      expect(mGroupOnly.matches(const WatchedGalleryFilter.tagSet(2)), isTrue);

      // Inclusive matching: gallery matching both creator and other appears in BOTH views.
      final WatchedGalleryMatch mBoth = matchWatchedGalleryWithTagSets(bothCreatorAndOther, tagSets);
      expect(mBoth.matches(const WatchedGalleryFilter.creators()), isTrue);
      expect(mBoth.matches(const WatchedGalleryFilter.other()), isTrue);

      final WatchedGalleryMatch mOtherOnly = matchWatchedGalleryWithTagSets(otherOnly, tagSets);
      expect(mOtherOnly.matches(const WatchedGalleryFilter.creators()), isFalse);
      expect(mOtherOnly.matches(const WatchedGalleryFilter.other()), isTrue);

      // Cosplayer is explicitly NOT treated as creator; falls under other tags.
      final WatchedGalleryMatch mCosplayer = matchWatchedGalleryWithTagSets(cosplayerOnly, tagSets);
      expect(mCosplayer.matches(const WatchedGalleryFilter.creators()), isFalse);
      expect(mCosplayer.matches(const WatchedGalleryFilter.other()), isTrue);

      // Disabled tag sets and hidden tags do not match.
      final WatchedGalleryMatch mIgnored = matchWatchedGalleryWithTagSets(disabledOrHidden, tagSets);
      expect(mIgnored.hasAnyMatch, isFalse);
      expect(mIgnored.matches(const WatchedGalleryFilter.creators()), isFalse);
      expect(mIgnored.matches(const WatchedGalleryFilter.tagSet(3)), isFalse);
    });
  });

  group('WatchedPageLogic filtering, bounded auto-fetch, and progress protection', () {
    test('filtered view marks only seen cards without bridging across hidden galleries or overwriting lastPosition', () async {
      myTagsSetting.onlineTags = <int, OnlineTagSet>{
        1: OnlineTagSet(
          number: 1,
          name: 'Tagset #1',
          enable: true,
          tags: <WatchedTag>[
            _makeWatchedTag(1, 'artist', 'alice'),
            _makeWatchedTag(2, 'female', 'glasses'),
          ],
        ),
      };
      myTagsSetting.hasLoadedOnlineTagSets = true;

      final List<Gallery> raw = <Gallery>[
        _makeGallery(100, [('artist', 'alice')]),
        _makeGallery(95, [('female', 'glasses')]),
        _makeGallery(90, [('female', 'glasses')]),
        _makeGallery(80, [('artist', 'alice')]),
      ];

      final _FakeWatchedLogic logic = _FakeWatchedLogic(<GalleryPageInfo>[
        GalleryPageInfo(gallerys: raw),
      ]);
      await logic.loadMore();

      // Establish a baseline lastPosition in full view.
      watchedProgressService.setLastPosition(raw[0]);
      expect(watchedProgressService.lastPosition?.gid, 100);

      // Switch to creators filter: only 100 and 80 are visible.
      logic.setFilter(const WatchedGalleryFilter.creators());
      expect(logic.visibleGallerys.map((Gallery g) => g.gid).toList(), <int>[100, 80]);

      // Simulate scrolling past both visible creator cards.
      logic.onCardVisibilityChanged(raw[0], 1.0);
      logic.onCardVisibilityChanged(raw[3], 1.0);

      expect(watchedProgressService.isRead(100), isTrue);
      expect(watchedProgressService.isRead(80), isTrue);
      expect(watchedProgressService.isRead(95), isFalse);
      expect(watchedProgressService.isRead(90), isFalse);

      // Must remain two separate single-gallery stretches, NOT merged across [95, 90].
      final List<List<int>> stretches = watchedProgressService.ranges
          .map((WatchedReadRange r) => r.gallerys.map((WatchedGallery g) => g.gid).toList())
          .toList();
      expect(stretches, <List<int>>[
        <int>[100],
        <int>[80],
      ]);

      // Global lastPosition must not be overwritten while in filtered view.
      expect(watchedProgressService.lastPosition?.gid, 100);

      // Jumping to a gallery from timeline resets filter back to all.
      await logic.jumpToGallery(90);
      expect(logic.state.filter.isAll, isTrue);
    });

    test('bounded auto-fetch stops at maxAutoFetchPages and preserves raw list when switching back to all', () async {
      myTagsSetting.onlineTags = <int, OnlineTagSet>{
        1: OnlineTagSet(
          number: 1,
          name: 'Tagset #1',
          enable: true,
          tags: <WatchedTag>[
            _makeWatchedTag(1, 'artist', 'rare_artist'),
          ],
        ),
      };
      myTagsSetting.hasLoadedOnlineTagSets = true;

      // 6 pages where each page only has 1 creator match (never reaching minVisibleItemsForFilter=12).
      final List<GalleryPageInfo> pages = <GalleryPageInfo>[
        for (int p = 0; p < 6; p++)
          GalleryPageInfo(
            gallerys: <Gallery>[
              _makeGallery(5000 - p * 10, [('artist', 'rare_artist')]),
              _makeGallery(5000 - p * 10 - 1, [('female', 'other')]),
            ],
            nextGid: p < 5 ? '${5000 - p * 10 - 1}' : null,
          ),
      ];

      final _FakeWatchedLogic logic = _FakeWatchedLogic(pages);
      await logic.loadMore();
      expect(logic.fetchCount, 1);

      // Switching to creators triggers at most maxAutoFetchPages (3) additional page fetches.
      logic.setFilter(const WatchedGalleryFilter.creators());
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(logic.fetchCount, 1 + WatchedPageLogic.maxAutoFetchPages);
      expect(logic.visibleGallerys.length, 4);
      expect(logic.state.gallerys.length, 8);

      // Switching back to all requires zero network requests and reveals all 8 raw items.
      final int fetchesBefore = logic.fetchCount;
      logic.setFilter(const WatchedGalleryFilter.all());
      expect(logic.fetchCount, fetchesBefore);
      expect(logic.visibleGallerys.length, 8);
    });
  });

  test('under a filter the list asking for more each time it is rebuilt stops at maxAutoFetchPages; the button goes on', () async {
    myTagsSetting.onlineTags = <int, OnlineTagSet>{
      1: OnlineTagSet(number: 1, name: 'Tagset #1', enable: true, tags: <WatchedTag>[_makeWatchedTag(1, 'artist', 'rare_artist')]),
    };
    myTagsSetting.hasLoadedOnlineTagSets = true;

    // One match a page: the last card of the filtered list stays on screen.
    final List<GalleryPageInfo> pages = <GalleryPageInfo>[
      for (int p = 0; p < 12; p++)
        GalleryPageInfo(
          gallerys: <Gallery>[
            _makeGallery(5000 - p * 10, [('artist', 'rare_artist')]),
            _makeGallery(5000 - p * 10 - 1, [('female', 'other')]),
          ],
          nextGid: p < 11 ? '${5000 - p * 10 - 1}' : null,
        ),
    ];
    final _FakeWatchedLogic logic = _FakeWatchedLogic(pages);
    await logic.loadMore();
    logic.setFilter(const WatchedGalleryFilter.creators());
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(logic.fetchCount, 1 + WatchedPageLogic.maxAutoFetchPages);

    // Each load rebuilds the list, whose last card asks again.
    for (int i = 0; i < 5; i++) {
      await logic.loadMoreFromList();
    }
    expect(logic.fetchCount, 1 + WatchedPageLogic.maxAutoFetchPages);

    // Asked for by hand: one more round, and the list asking again adds nothing to it.
    await logic.loadMoreForFilter();
    expect(logic.fetchCount, 2 + 2 * WatchedPageLogic.maxAutoFetchPages);
    await logic.loadMoreFromList();
    expect(logic.fetchCount, 2 + 2 * WatchedPageLogic.maxAutoFetchPages);

    // With no filter the list loads a page each time, as it always did.
    logic.setFilter(const WatchedGalleryFilter.all());
    await logic.loadMoreFromList();
    await logic.loadMoreFromList();
    expect(logic.fetchCount, 4 + 2 * WatchedPageLogic.maxAutoFetchPages);
  });

  group('editing a group from the manager', () {
    late _TagSetRequests requests;
    late TagSetsLogic logic;

    setUp(() async {
      final EHRequest previousRequest = ehRequest;
      final UserSetting previousUser = userSetting;
      addTearDown(() {
        ehRequest = previousRequest;
        userSetting = previousUser;
      });
      ehRequest = requests = _TagSetRequests();
      userSetting = UserSetting()..ipbMemberId.value = 1;
      logic = _OfflineTagSetsLogic();
      await logic.getCurrentTagSet();
    });

    test('a summary alone cannot submit partial settings, a loaded group preserves the other field', () async {
      expect(logic.settingsOf(2), isNull);
      await logic.handleUpdateTagSetColor(const Color(0xff00ff00), tagSetNo: 2);
      await logic.handleToggleTagSetEnable(2, true);
      expect(requests.updates, isEmpty);

      await myTagsSetting.refreshOnlineTagSets(2);
      await logic.handleUpdateTagSetColor(null, tagSetNo: 2);
      expect(requests.updates.single, (number: 2, enabled: false, color: null));
      await logic.handleToggleTagSetEnable(2, true);
      expect(requests.updates.last, (number: 2, enabled: true, color: '#112233'));
      await logic.handleToggleTagSetEnable(1, false);
      expect(requests.updates.last, (number: 1, enabled: false, color: null));
    });

    testWidgets('the open manager enables edits only after the other group is loaded', (tester) async {
      Get.put<TagSetsLogic>(logic);
      await tester.pumpWidget(GetMaterialApp(home: TagSetsPage()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tagSetTitleSelector')));
      await tester.pumpAndSettle();

      Future<void> showSecondGroupMenu() async {
        await tester.tap(find.byIcon(Icons.more_horiz).last);
        await tester.pumpAndSettle();
      }

      bool canEditColor() => tester.widget<PopupMenuItem<String>>(find.widgetWithText(PopupMenuItem<String>, 'tagSetDefaultColor')).enabled;

      await showSecondGroupMenu();
      expect(find.text('disable'), findsNothing);
      expect(find.text('enable'), findsNothing);
      expect(canEditColor(), isFalse);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      await myTagsSetting.refreshOnlineTagSets(2);
      await tester.pumpAndSettle();
      await showSecondGroupMenu();
      expect(find.text('enable'), findsOneWidget);
      expect(canEditColor(), isTrue);
    });

    test('deleting the remembered group also clears the saved shortcut', () async {
      await userSetting.saveDefaultTagSetNo(2);
      await logic.handleDeleteTagSet(2);
      expect(userSetting.defaultTagSetNo.value, isNull);
      expect(myTagsSetting.hasTagSet(2), isFalse);
      final String? saved = await localConfigService.read(configKey: ConfigEnum.userSetting);
      final UserSetting reloaded = UserSetting()..applyBeanConfig(saved!);
      expect(reloaded.defaultTagSetNo.value, isNull);
    });

    test('a refresh preserves a valid default and forgets a group removed on another device', () async {
      await userSetting.saveDefaultTagSetNo(2);
      await myTagsSetting.refreshAllOnlineTagSets();
      expect(userSetting.defaultTagSetNo.value, 2);
      requests.groups.remove(2);
      await myTagsSetting.refreshAllOnlineTagSets();
      expect(userSetting.defaultTagSetNo.value, isNull);
    });
  });

  group('TagSetsLogic category filter and multi-select', () {
    test('separates creators (artist/group) from other (including cosplayer) and selects filtered subset', () {
      final _OfflineTagSetsLogic logic = _OfflineTagSetsLogic();
      logic.state.tags = <WatchedTag>[
        _makeWatchedTag(1, 'artist', 'a1'),
        _makeWatchedTag(2, 'group', 'g1'),
        _makeWatchedTag(3, 'cosplayer', 'c1'),
        _makeWatchedTag(4, 'female', 'f1'),
      ];

      expect(logic.creatorTagCount, 2);
      expect(logic.otherTagCount, 2);

      logic.setCategoryFilter(TagSetCategoryFilter.creators);
      expect(logic.filteredTags.map((WatchedTag t) => t.tagId).toList(), <int>[1, 2]);

      logic.setCategoryFilter(TagSetCategoryFilter.other);
      expect(logic.filteredTags.map((WatchedTag t) => t.tagId).toList(), <int>[3, 4]);

      logic.enterSelectionMode();
      logic.selectAllFiltered();
      expect(logic.state.selectedTagIds, <int>{3, 4});
    });

    testWidgets('leaving search rebuilds the app bar action that search hides', (WidgetTester tester) async {
      final _OfflineTagSetsLogic logic = _OfflineTagSetsLogic();
      int rebuilt = 0;
      logic.addListenerId(TagSetsLogic.tagSetId, () => rebuilt++);

      logic.enterSearchMode();
      final int before = rebuilt;
      logic.exitSearchMode();
      expect(logic.state.searchMode, isFalse);
      expect(rebuilt, before + 1);
    });

    testWidgets('EHTagEditDialog shows move-to-tag-set picker and invokes callback for non-full set', (WidgetTester tester) async {
      int? movedTarget;
      final WatchedTag tag = _makeWatchedTag(101, 'artist', 'alice');
      final List<TagSetSummary> tagSets = <TagSetSummary>[
        const TagSetSummary(number: 1, name: 'Tagset #1', count: 99),
        const TagSetSummary(number: 2, name: 'author', count: 98),
        const TagSetSummary(number: 3, name: 'Tagset #3', count: 100),
      ];

      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            body: EHTagEditDialog(
              tag: tag,
              currentTagSetNo: 1,
              availableTagSets: tagSets,
              isDialog: true,
              onMoveTagSet: (WatchedTag _, int target) => movedTarget = target,
            ),
          ),
        ),
      );

      expect(find.text('moveToTagSet'), findsOneWidget);
      await tester.tap(find.text('moveToTagSet'));
      await tester.pumpAndSettle();

      // Tagset #3 is full (100/100) so tapping it should be disabled; Tagset #2 (author) is enabled.
      expect(find.text('author'), findsOneWidget);
      expect(find.text('Tagset #3'), findsOneWidget);

      await tester.tap(find.text('Tagset #3'));
      await tester.pumpAndSettle();
      expect(movedTarget, isNull);

      await tester.tap(find.text('author'));
      await tester.pumpAndSettle();
      expect(movedTarget, 2);
    });
  });

  group('l18n parity', () {
    test('all new tag-set and watched-filter keys exist in every locale', () {
      const List<String> requiredKeys = <String>[
        'all',
        'enable',
        'disable',
        'disabled',
        'selectedCount',
        'batchManage',
        'tagSet',
        'tagSetManagement',
        'newTagSet',
        'renameTagSet',
        'deleteTagSet',
        'deleteTagSetConfirm',
        'createTagSetSuccess',
        'createTagSetFailed',
        'deleteTagSetSuccess',
        'deleteTagSetFailed',
        'tagSetCreateLimitReached',
        'tagSetNameHint',
        'tagSetFull',
        'tagSetFullChooseAnother',
        'tagSetCapacityExceeded',
        'tagSetDisabledHint',
        'creatorTags',
        'otherTags',
        'moveToTagSet',
        'moveTagsToTagSetTitle',
        'moveTagsSuccess',
        'moveTagsFailed',
        'deleteSelectedTagsConfirm',
        'watchedFilterExtendedModeHint',
        'watchedFilterScanning',
        'watchedFilterNoMatches',
        'loadMoreOlder',
        'showAll',
      ];

      final Map<String, Map<String, String>> locales = <String, Map<String, String>>{
        'en_US': en_US.keys(),
        'zh_CN': zh_CN.keys(),
        'zh_TW': zh_TW.keys(),
        'ko_KR': ko_KR.keys(),
        'pt_BR': pt_BR.keys(),
        'ru_RU': ru_RU.keys(),
      };

      for (final MapEntry<String, Map<String, String>> entry in locales.entries) {
        for (final String key in requiredKeys) {
          expect(
            entry.value[key],
            isNotNull,
            reason: 'Missing key "$key" in ${entry.key}',
          );
          expect(
            entry.value[key]!.trim(),
            isNotEmpty,
            reason: 'Empty key "$key" in ${entry.key}',
          );
        }
      }
    });
  });
}
