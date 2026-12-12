import 'package:collection/collection.dart';
import 'package:get/get.dart';

import '../database/database.dart';
import '../enum/config_enum.dart';
import '../model/gallery_image.dart';
import '../model/gallery_url.dart';
import '../model/read_page_info.dart';
import '../pages/read/read_page_logic.dart';
import '../routes/routes.dart';
import '../service/archive_download_service.dart';
import '../service/gallery_download_service.dart';
import '../service/local_config_service.dart';
import '../service/local_gallery_service.dart';
import '../service/read_progress_service.dart';
import '../service/super_resolution_service.dart';
import '../setting/read_setting.dart';
import 'convert_util.dart';
import 'route_util.dart';

/// Reading what the download page lists: gallery downloads, archives and
/// local galleries. With [ReadSetting.enableAutoSwitchGallery] the gallery
/// before and the one after in the list are the reader's previous and next
/// book. A downloaded gallery can not follow another within one reader, so
/// the reader closes with it as its result ([SiblingApart]) and
/// [openReaderInTurn] opens it.

/// Opens the reader on [info], and after it each book the reader closed
/// with as its result.
Future<void> openReaderInTurn(ReadPageInfo info) async {
  ReadPageInfo? book = info;
  while (book != null) {
    final dynamic result = await toRoute<dynamic>(Routes.read, arguments: book);
    book = result is ReadPageInfo ? result : null;
    if (book != null) {
      await waitForReaderDisposed();
    }
  }
}

Future<ReadPageInfo?> Function({required bool next})? _siblings(Future<ReadPageInfo?> Function(bool next) load) {
  return readSetting.enableAutoSwitchGallery.isTrue ? ({required bool next}) => load(next) : null;
}

/// [initialIndex]: where it was read to, unless given.
Future<ReadPageInfo> readPageInfoOfDownloadedGallery(GalleryDownloadedData gallery, {int? initialIndex}) async {
  final ({String key, String? legacy}) progress = GalleryUrl.keysOf(gallery.galleryUrl, gallery.gid);

  return ReadPageInfo(
    mode: ReadMode.downloaded,
    gid: gallery.gid,
    token: gallery.token,
    galleryTitle: gallery.title,
    galleryUrl: gallery.galleryUrl,
    initialIndex: initialIndex ?? await readProgressService.getReadProgressOfKeys(progress.key, progress.legacy),
    readProgressRecordStorageKey: progress.key,
    legacyProgressKey: progress.legacy,
    pageCount: gallery.pageCount,
    useSuperResolution: superResolutionService.get(gallery.gid, SuperResolutionType.gallery) != null,
    readDirection: isWebtoonGalleryFromTagString(gallery.tags) ? ReadDirection.top2bottomList : null,
    loadSiblingBook: _siblings((bool next) async {
      final GalleryDownloadedData? adjacent = adjacentDownloadedGallery(gallery.gid, next: next);
      return adjacent == null ? null : readPageInfoOfDownloadedGallery(adjacent, initialIndex: 0);
    }),
  );
}

/// [initialIndex]: where it was read to, unless given.
Future<ReadPageInfo> readPageInfoOfArchive(ArchiveDownloadedData archive, {int? initialIndex}) async {
  final ({String key, String? legacy}) progress = GalleryUrl.keysOf(archive.galleryUrl, archive.gid);
  initialIndex ??= await readProgressService.getReadProgressOfKeys(progress.key, progress.legacy);

  final List<GalleryImage> images = await archiveDownloadService.getUnpackedImages(archive.gid);

  return ReadPageInfo(
    mode: ReadMode.archive,
    gid: archive.gid,
    galleryTitle: archive.title,
    galleryUrl: archive.galleryUrl,
    initialIndex: initialIndex,
    pageCount: images.length,
    isOriginal: archive.isOriginal,
    readProgressRecordStorageKey: progress.key,
    legacyProgressKey: progress.legacy,
    images: images,
    useSuperResolution: superResolutionService.get(archive.gid, SuperResolutionType.archive) != null,
    readDirection: isWebtoonGalleryFromTagString(archive.tags) ? ReadDirection.top2bottomList : null,
    loadSiblingBook: _siblings((bool next) async {
      final ArchiveDownloadedData? adjacent = adjacentArchive(archive.gid, next: next);
      return adjacent == null ? null : readPageInfoOfArchive(adjacent, initialIndex: 0);
    }),
  );
}

/// [initialIndex]: where it was read to, unless given. Throws what reading
/// the directory throws.
Future<ReadPageInfo> readPageInfoOfLocalGallery(LocalGallery gallery, {int? initialIndex}) async {
  if (initialIndex == null) {
    final String? recorded = await localConfigService.read(configKey: ConfigEnum.readIndexRecord, subConfigKey: gallery.cover.path!);
    initialIndex = recorded == null ? 0 : (int.tryParse(recorded) ?? 0);
  }

  final List<GalleryImage> images = await localGalleryService.getGalleryImages(gallery);

  return ReadPageInfo(
    mode: ReadMode.local,
    galleryTitle: gallery.title,
    initialIndex: initialIndex,
    pageCount: images.length,
    readProgressRecordStorageKey: gallery.cover.path!,
    images: images,
    useSuperResolution: false,
    loadSiblingBook: _siblings((bool next) async {
      final LocalGallery? adjacent = adjacentLocalGallery(gallery.path, next: next);
      return adjacent == null ? null : readPageInfoOfLocalGallery(adjacent, initialIndex: 0);
    }),
  );
}

/// The gallery before or after [gid] as the download page lists them: group
/// by group, going on with the group beside at either end of a group.
GalleryDownloadedData? adjacentDownloadedGallery(int gid, {required bool next}) {
  final Map<String, List<GalleryDownloadedData>> byGroup = galleryDownloadService.gallerys.groupListsBy(
    (GalleryDownloadedData gallery) => galleryDownloadService.galleryDownloadInfos[gallery.gid]?.group ?? gallery.groupName,
  );
  final List<GalleryDownloadedData> listed = [
    for (final String group in galleryDownloadService.allGroups) ...?byGroup.remove(group),
    ...byGroup.values.flattened,
  ];
  return _adjacent(listed, (GalleryDownloadedData gallery) => gallery.gid == gid, next);
}

/// As [adjacentDownloadedGallery]. Archives not unpacked yet can not be
/// read and are passed over.
ArchiveDownloadedData? adjacentArchive(int gid, {required bool next}) {
  final Map<String, List<ArchiveDownloadedData>> byGroup = archiveDownloadService.archives
      .where(
        (ArchiveDownloadedData archive) =>
            archive.gid == gid || archiveDownloadService.archiveDownloadInfos[archive.gid]?.archiveStatus == ArchiveStatus.completed,
      )
      .groupListsBy((ArchiveDownloadedData archive) => archiveDownloadService.archiveDownloadInfos[archive.gid]?.group ?? archive.groupName);
  final List<ArchiveDownloadedData> listed = [
    for (final String group in archiveDownloadService.allGroups) ...?byGroup.remove(group),
    ...byGroup.values.flattened,
  ];
  return _adjacent(listed, (ArchiveDownloadedData archive) => archive.gid == gid, next);
}

/// The local gallery before or after the one at [galleryPath] as the
/// download page lists them: the sub directories of a directory first, then
/// its own galleries.
LocalGallery? adjacentLocalGallery(String galleryPath, {required bool next}) {
  final List<LocalGallery> listed = [];
  final Set<String> visited = {};

  void visit(String directory) {
    if (!visited.add(directory)) {
      return;
    }
    for (final String subDirectory in localGalleryService.path2SubDir[directory] ?? const <String>[]) {
      visit(subDirectory);
    }
    listed.addAll(localGalleryService.path2GalleryDir[directory] ?? const <LocalGallery>[]);
  }

  visit(LocalGalleryService.rootPath);
  return _adjacent(listed, (LocalGallery gallery) => gallery.path == galleryPath, next);
}

T? _adjacent<T>(List<T> items, bool Function(T) isCurrent, bool next) {
  final int index = items.indexWhere(isCurrent);
  if (index == -1) {
    return null;
  }
  final int adjacent = next ? index + 1 : index - 1;
  return adjacent < 0 || adjacent >= items.length ? null : items[adjacent];
}
