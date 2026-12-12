import 'package:jhentai/src/model/gallery_thumbnail.dart';
import 'package:jhentai/src/model/gallery_url.dart';
import 'package:jhentai/src/model/series.dart';
import 'package:jhentai/src/network/eh_request.dart';
import 'package:jhentai/src/service/series_reading_service.dart';

/// wnacg collections (合集, on the site since September 2026): a collection
/// has no pages of its own but lists chapters, each of which is an ordinary
/// gallery with its own number, page, tags and downloads. A gallery's own
/// page does not say which collection lists it; only the collection does.
///
/// The rules follow the wnacg extension of keiyoushi/extensions-source
/// (`src/zh/wnacg`), which is maintained: where the site changes, look there.

GalleryUrl wnacgGalleryUrl(int aid) => GalleryUrl(isEH: true, isWN: true, gid: aid, token: 'wnacg');

/// A chapter as its collection lists it.
class WnacgChapterRef {
  const WnacgChapterRef({required this.aid, required this.name, this.date});

  /// The number of the gallery that is this chapter.
  final int aid;

  /// As listed: `第1話` and the gallery's title.
  final String name;
  final DateTime? date;
}

class WnacgCollection {
  const WnacgCollection({required this.id, required this.title, required this.chapters, this.uploader});

  final int id;
  final String title;
  final String? uploader;

  /// In reading order.
  final List<WnacgChapterRef> chapters;

  GalleryUrl get url => wnacgGalleryUrl(id);
}

/// A gallery as far as reading a chapter needs it.
class WnacgGalleryPages {
  const WnacgGalleryPages({required this.title, required this.thumbnails});

  final String title;

  /// One for each page.
  final List<GalleryThumbnail> thumbnails;
}

SeriesReadingService wnacgReadingService = WnacgReadingService();

/// Reading state of wnacg collections. A chapter's progress is that of the
/// gallery it is, so reading it from the collection or by itself is the same
/// record; the collection's own records are `wnc:pages:`, `wnc:album:` and
/// `wnc:chapters:` (not `wn:`, which is a gallery's key).
class WnacgReadingService extends SeriesReadingService {
  WnacgReadingService() : super(prefix: 'wnc', gidOf: (int aid) => wnacgGalleryUrl(aid).storageGid);

  @override
  String keyOfChapter(int chapterId) => wnacgGalleryUrl(chapterId).contentKey;
}

/// A chapter of a collection with the collection.
class WnacgChapterBundle implements SeriesBundle {
  WnacgChapterBundle({required this.collection, required this.aid, required this.pages});

  final WnacgCollection collection;

  /// The chapter open.
  final int aid;
  final WnacgGalleryPages pages;

  @override
  int get seriesId => collection.id;

  @override
  GalleryUrl get seriesUrl => collection.url;

  @override
  String get seriesTitle => collection.title;

  @override
  late final List<SeriesChapter> chapters = <SeriesChapter>[
    for (final WnacgChapterRef ref in collection.chapters)
      SeriesChapter(id: ref.aid, url: wnacgGalleryUrl(ref.aid), name: ref.name, date: ref.date),
  ];

  @override
  int get chapterIndex => collection.chapters.indexWhere((WnacgChapterRef ref) => ref.aid == aid);

  @override
  bool get isMultiChapter => collection.chapters.length > 1;

  @override
  GalleryUrl get galleryUrl => wnacgGalleryUrl(aid);

  @override
  int get chapterId => aid;

  @override
  String get title => pages.title;

  @override
  int get pageCount => pages.thumbnails.length;

  /// The collection page does not give it.
  @override
  int get seriesPageCount => 0;

  @override
  String? get author => collection.uploader;

  @override
  List<GalleryThumbnail> pageThumbnails() => pages.thumbnails;
}

/// wnacg galleries that were reached from a collection, as chapters of it.
class WnacgSeriesSource implements SeriesSource {
  @override
  SeriesReadingService get reading => wnacgReadingService;

  /// Whether [url] is a chapter of a collection opened in this run. Only
  /// then is a wnacg gallery handled as a chapter; otherwise it is a gallery
  /// of its own, as on the site.
  bool isChapter(GalleryUrl url) => url.isWN && ehRequest.wnacgCollectionOfChapter(url.gid) != null;

  @override
  Future<SeriesBundle> bundle(GalleryUrl chapter, {bool refresh = false}) async {
    WnacgCollection? collection = ehRequest.wnacgCollectionOfChapter(chapter.gid);
    if (refresh && collection != null) {
      await ehRequest.wnacgCollection(collection.id, refresh: true);
      collection = ehRequest.wnacgCollectionOfChapter(chapter.gid);
    }
    if (collection == null) {
      throw StateError('wnacg gallery ${chapter.gid} was not opened from a collection');
    }
    return WnacgChapterBundle(collection: collection, aid: chapter.gid, pages: await ehRequest.wnacgGalleryPages(chapter.gid));
  }

  @override
  Future<int> chapterPageCount(GalleryUrl chapter) async => (await ehRequest.wnacgGalleryPages(chapter.gid)).thumbnails.length;

  @override
  String chapterTitle(SeriesBundle bundle, int index) => '${bundle.seriesTitle} ${bundle.chapters[index].name}';
}
