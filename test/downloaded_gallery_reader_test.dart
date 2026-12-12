import 'dart:collection';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhentai/src/database/database.dart';
import 'package:jhentai/src/model/gallery_detail.dart';
import 'package:jhentai/src/model/gallery_image.dart';
import 'package:jhentai/src/model/gallery_url.dart';
import 'package:jhentai/src/model/read_page_info.dart';
import 'package:jhentai/src/network/eh_request.dart';
import 'package:jhentai/src/service/archive_download_service.dart';
import 'package:jhentai/src/service/cloud/pending_sync_tracker.dart';
import 'package:jhentai/src/service/gallery_download_service.dart';
import 'package:jhentai/src/service/local_gallery_service.dart';
import 'package:jhentai/src/service/log.dart';
import 'package:jhentai/src/service/read_progress_service.dart';
import 'package:jhentai/src/setting/read_setting.dart';
import 'package:jhentai/src/utils/downloaded_gallery_reader.dart';
import 'package:jhentai/src/utils/eh_spider_parser.dart';
import 'package:jhentai/src/utils/speed_computer.dart';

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

class _ShorterEdition extends EHRequest {
  @override
  Future<T> requestDetailPage<T>({
    required String galleryUrl,
    int thumbnailsPageIndex = 0,
    bool useCacheIfAvailable = true,
    CancelToken? cancelToken,
    required HtmlParser<T> parser,
  }) async {
    final details = GalleryDetail(
      galleryUrl: GalleryUrl.parse(galleryUrl),
      rawTitle: 'Shorter edition',
      category: 'Manga',
      cover: GalleryImage(url: ''),
      pageCount: 20,
      rating: 0,
      realRating: 0,
      hasRated: false,
      ratingCount: 0,
      favoriteCount: 0,
      language: '',
      publishTime: '',
      isExpunged: false,
      tags: LinkedHashMap(),
      size: '',
      torrentCount: '0',
      torrentPageUrl: '',
      archivePageUrl: '',
      comments: [],
      thumbnails: [],
      thumbnailsPageCount: 1,
    );
    return (galleryDetails: details, apikey: '') as T;
  }
}

class _OldDownload extends Fake implements GalleryDownloadInfo {
  @override
  String get group => 'first';
}

class _DownloadQueue extends GalleryDownloadService {
  late GalleryDownloadedData queued;

  @override
  Future<void> downloadGallery(GalleryDownloadedData gallery, {bool resume = false}) async {
    queued = gallery;
  }
}

GalleryDownloadedData _gallery(int gid, String group) => GalleryDownloadedData(
      gid: gid,
      token: 'token$gid',
      title: 'gallery $gid',
      category: 'Manga',
      pageCount: 10,
      galleryUrl: 'https://e-hentai.org/g/$gid/token$gid/',
      publishTime: '',
      downloadStatusIndex: 0,
      insertTime: '',
      downloadOriginalImage: false,
      priority: 0,
      sortOrder: 0,
      groupName: group,
      tags: '',
    );

ArchiveDownloadedData _archive(int gid, String group) => ArchiveDownloadedData(
      gid: gid,
      token: 'token$gid',
      title: 'archive $gid',
      category: 'Manga',
      pageCount: 10,
      galleryUrl: 'https://e-hentai.org/g/$gid/token$gid/',
      coverUrl: '',
      size: 0,
      publishTime: '',
      archiveStatusCode: 0,
      archivePageUrl: '',
      isOriginal: false,
      insertTime: '',
      sortOrder: 0,
      groupName: group,
      tags: '',
      parseSource: 0,
    );

ArchiveDownloadInfo _archiveInfo(ArchiveStatus status, String group) => ArchiveDownloadInfo(
      size: 0,
      parseSource: 0,
      archiveStatus: status,
      cancelToken: CancelToken(),
      speedComputer: SpeedComputer(),
      sortOrder: 0,
      group: group,
    );

LocalGallery _local(String path) => LocalGallery(title: path, path: path, cover: GalleryImage(url: '', path: '$path/1.jpg'));

void main() {
  setUp(() {
    log = _SilentLogService();
    readSetting.enableAutoSwitchGallery.value = true;

    galleryDownloadService.allGroups = <String>['second', 'first'];
    galleryDownloadService.gallerys = <GalleryDownloadedData>[
      _gallery(1, 'first'),
      _gallery(2, 'second'),
      _gallery(3, 'first'),
      _gallery(4, 'second'),
    ];
    galleryDownloadService.galleryDownloadInfos.clear();
  });

  tearDown(() {
    readSetting.enableAutoSwitchGallery.value = false;
    galleryDownloadService.allGroups = <String>[];
    galleryDownloadService.gallerys = <GalleryDownloadedData>[];
    archiveDownloadService.allGroups = <String>[];
    archiveDownloadService.archives = <ArchiveDownloadedData>[];
    archiveDownloadService.archiveDownloadInfos.clear();
    localGalleryService.path2SubDir.clear();
    localGalleryService.path2GalleryDir.clear();
  });

  group('the gallery beside, as the download page lists them', () {
    // Listed: group "second" (2, 4), then group "first" (1, 3).
    test('within a group, and on into the group beside at its end', () {
      expect(adjacentDownloadedGallery(2, next: true)?.gid, 4);
      expect(adjacentDownloadedGallery(4, next: true)?.gid, 1);
      expect(adjacentDownloadedGallery(1, next: false)?.gid, 4);
      expect(adjacentDownloadedGallery(3, next: false)?.gid, 1);
    });

    test('there is none before the first, after the last, or beside one that is gone', () {
      expect(adjacentDownloadedGallery(2, next: false), isNull);
      expect(adjacentDownloadedGallery(3, next: true), isNull);
      expect(adjacentDownloadedGallery(99, next: true), isNull);
    });

    test('archives not unpacked yet are passed over', () {
      archiveDownloadService.allGroups = <String>['default'];
      archiveDownloadService.archives = <ArchiveDownloadedData>[_archive(1, 'default'), _archive(2, 'default'), _archive(3, 'default')];
      archiveDownloadService.archiveDownloadInfos
        ..[1] = _archiveInfo(ArchiveStatus.completed, 'default')
        ..[2] = _archiveInfo(ArchiveStatus.downloading, 'default')
        ..[3] = _archiveInfo(ArchiveStatus.completed, 'default');

      expect(adjacentArchive(1, next: true)?.gid, 3);
      expect(adjacentArchive(3, next: false)?.gid, 1);
      expect(adjacentArchive(3, next: true), isNull);
    });

    test('local galleries: the sub directories of a directory first, then its own', () {
      localGalleryService.path2SubDir[LocalGalleryService.rootPath] = <String>['/books'];
      localGalleryService.path2SubDir['/books'] = <String>['/books/series'];
      localGalleryService.path2GalleryDir['/books/series'] = <LocalGallery>[_local('/books/series/1'), _local('/books/series/2')];
      localGalleryService.path2GalleryDir['/books'] = <LocalGallery>[_local('/books/single')];

      expect(adjacentLocalGallery('/books/series/1', next: true)?.path, '/books/series/2');
      expect(adjacentLocalGallery('/books/series/2', next: true)?.path, '/books/single');
      expect(adjacentLocalGallery('/books/single', next: false)?.path, '/books/series/2');
      expect(adjacentLocalGallery('/books/single', next: true), isNull);
    });
  });

  group('what the reader is given for a downloaded gallery', () {
    test('updating a download corrects pre-mapped progress even if the new details page was never opened', () async {
      appDb = AppDb.forTesting(NativeDatabase.memory());
      addTearDown(appDb.close);
      final originalRequest = ehRequest;
      final originalTracker = pendingSyncTracker;
      final originalProgress = readProgressService;
      addTearDown(() {
        ehRequest = originalRequest;
        pendingSyncTracker = originalTracker;
        readProgressService = originalProgress;
      });
      ehRequest = _ShorterEdition();
      pendingSyncTracker = PendingSyncTracker();
      readProgressService = ReadProgressService();
      final old = _gallery(12345, 'first').copyWith(pageCount: 30);
      final older = GalleryUrl.parse(old.galleryUrl);
      final newer = GalleryUrl.parse(_gallery(12346, 'first').galleryUrl);
      await readProgressService.updateReadProgress(older.contentKey, 29);
      await readProgressService.takeOverFromOlderVersion(url: newer, older: older, pageCount: 0);
      expect(await readProgressService.getReadProgressOf(newer), 29);

      final queue = _DownloadQueue();
      queue.galleryDownloadInfos[old.gid] = _OldDownload();
      await queue.updateGallery(old, newer);
      expect(await readProgressService.getReadProgressOf(newer), 19);
      expect(await readProgressService.getReadProgressOf(older), 29);
      expect((await readPageInfoOfDownloadedGallery(queue.queued)).initialIndex, 19);
    });

    test('positions inherited from a longer edition stay inside the opened book', () async {
      final GalleryDownloadedData gallery = galleryDownloadService.gallerys.first;
      expect((await readPageInfoOfDownloadedGallery(gallery, initialIndex: 29)).initialIndex, gallery.pageCount - 1);
      expect((await readPageInfoOfDownloadedGallery(gallery, initialIndex: -1)).initialIndex, 0);
      expect((await readPageInfoOfDownloadedGallery(gallery, initialIndex: 4)).initialIndex, 4);
    });

    test('with the setting on, its previous and next book are the galleries beside it, opened on their first page', () async {
      final ReadPageInfo info = await readPageInfoOfDownloadedGallery(galleryDownloadService.gallerys[3], initialIndex: 6);
      expect(info.gid, 4);
      expect(info.initialIndex, 6);

      final ReadPageInfo? next = await info.loadSiblingBook!(next: true);
      expect(next?.mode, ReadMode.downloaded);
      expect(next?.gid, 1);
      expect(next?.initialIndex, 0);
      expect(next?.readProgressRecordStorageKey, isNot(info.readProgressRecordStorageKey));

      final ReadPageInfo? previous = await info.loadSiblingBook!(next: false);
      expect(previous?.gid, 2);
      expect(await previous?.loadSiblingBook!(next: false), isNull, reason: 'the first of the list');
    });

    test('with the setting off, it is read by itself as before', () async {
      readSetting.enableAutoSwitchGallery.value = false;
      final ReadPageInfo info = await readPageInfoOfDownloadedGallery(galleryDownloadService.gallerys[3], initialIndex: 6);
      expect(info.loadSiblingBook, isNull);
    });
  });
}
