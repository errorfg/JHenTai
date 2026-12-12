import 'package:drift/drift.dart' as drift show Value;
import 'package:get/get.dart';
import 'package:jhentai/src/database/database.dart' show LocalConfigCompanion;
import 'package:jhentai/src/enum/config_enum.dart';
import 'package:jhentai/src/extension/get_logic_extension.dart';
import 'package:jhentai/src/model/gallery_url.dart';
import 'package:jhentai/src/service/jh_service.dart';
import 'package:jhentai/src/service/local_config_service.dart';
import 'package:jhentai/src/utils/sync_time_util.dart';

import 'cloud/pending_sync_tracker.dart';

ReadProgressService readProgressService = ReadProgressService();

class ReadProgressEntry {
  const ReadProgressEntry({
    required this.key,
    required this.pageIndex,
    required this.lastReadAt,
  });

  final String key;
  final int pageIndex;
  final DateTime lastReadAt;
}

/// A raw stored progress value. An empty [value] is the unread marker: it
/// replaces deletion so that "unread" propagates through cloud sync by its
/// timestamp instead of being restored by another device's older row.
class ReadProgressRecord {
  const ReadProgressRecord({
    required this.key,
    required this.value,
    required this.utime,
  });

  final String key;
  final String value;
  final String utime;
}

class ReadProgressService extends GetxController
    with JHLifeCircleBeanErrorCatch
    implements JHLifeCircleBean {
  static const String readProgressUpdateId = 'readProgress';

  @override
  List<JHLifeCircleBean> get initDependencies =>
      super.initDependencies..addAll([localConfigService]);

  /// A cached null means the key has no persisted progress record. Keeping
  /// that distinction is important because page index 0 is valid progress.
  final Map<String, ReadProgressEntry?> _progressCache = {};

  @override
  Future<void> doInitBean() async {
    Get.put(this, permanent: true);
  }

  @override
  Future<void> doAfterBeanReady() async {}

  /// The progress of the gallery at [url]: under its own key, else, as
  /// long as it has no record there (the unread marker is one), what
  /// versions up to 8.1.1 kept under its bare number, which may be another
  /// site's gallery of that number. That is not moved: it stays for each
  /// gallery it may be, until each has its own.
  Future<ReadProgressEntry?> getReadProgressEntryOf(GalleryUrl url) => getReadProgressEntryOfKeys(url.contentKey, url.legacyKey);

  Future<int> getReadProgressOf(GalleryUrl url) async => (await getReadProgressEntryOf(url))?.pageIndex ?? 0;

  /// [getReadProgressEntryOf] by [key] and [legacy] (GalleryUrl.keysOf).
  Future<ReadProgressEntry?> getReadProgressEntryOfKeys(String key, String? legacy) async {
    final ReadProgressEntry? own = await getReadProgressEntryByKey(key);
    if (own != null || legacy == null || (await getProgressRecords({key})).isNotEmpty) {
      return own;
    }
    return getReadProgressEntryByKey(legacy);
  }

  Future<int> getReadProgressOfKeys(String key, String? legacy) async => (await getReadProgressEntryOfKeys(key, legacy))?.pageIndex ?? 0;

  /// A gallery that replaces an older version of itself ([older]; an
  /// E-Hentai update gets another gid) and has no progress of its own
  /// starts where the older one was read, within its [pageCount]: 15 of 20
  /// read, the new version with 25 pages starts at 15. Completes with
  /// whether it took over. Progress cleared on the new version (the unread
  /// marker) is a record of its own: the older version's is not taken again.
  Future<bool> takeOverFromOlderVersion({required GalleryUrl url, required GalleryUrl older, required int pageCount}) async {
    if (url.gid == older.gid || (await getReadProgressEntryOf(url)) != null || (await getProgressRecords({url.contentKey})).isNotEmpty) {
      return false;
    }
    final ReadProgressEntry? olderEntry = await getReadProgressEntryOf(older);
    if (olderEntry == null) {
      return false;
    }
    final int index = pageCount > 0 ? olderEntry.pageIndex.clamp(0, pageCount - 1) : olderEntry.pageIndex;
    await updateReadProgress(url.contentKey, index);
    return true;
  }

  /// Get read progress for a namespaced reader-source record.
  Future<int> getReadProgressByKey(String recordKey) async {
    return (await getReadProgressEntryByKey(recordKey))?.pageIndex ?? 0;
  }

  /// Get the complete persisted progress record. A null result means the item
  /// has never been read; an entry with [ReadProgressEntry.pageIndex] 0 means
  /// it has been opened and is currently on its first page.
  Future<ReadProgressEntry?> getReadProgressEntryByKey(String recordKey) async {
    if (_progressCache.containsKey(recordKey)) {
      return _progressCache[recordKey];
    }

    final LocalConfig? record = await localConfigService.readRecord(
      configKey: ConfigEnum.readIndexRecord,
      subConfigKey: recordKey,
    );
    final ReadProgressEntry? entry = _entryFromRecord(record);
    _progressCache[recordKey] = entry;
    return entry;
  }

  /// Load progress for multiple record keys in one database query. Missing
  /// keys are omitted from the returned map and cached as absent.
  Future<Map<String, ReadProgressEntry>> getReadProgressEntriesByKeys(
    Set<String> recordKeys,
  ) async {
    if (recordKeys.isEmpty) {
      return {};
    }

    final Map<String, ReadProgressEntry> result = {};
    final Set<String> uncachedKeys = {};
    for (final String key in recordKeys) {
      if (_progressCache.containsKey(key)) {
        final ReadProgressEntry? cached = _progressCache[key];
        if (cached != null) {
          result[key] = cached;
        }
      } else {
        uncachedKeys.add(key);
      }
    }

    if (uncachedKeys.isEmpty) {
      return result;
    }

    final List<LocalConfig> records = await localConfigService.readBySubKeys(
      configKey: ConfigEnum.readIndexRecord,
      subConfigKeys: uncachedKeys,
    );
    final Set<String> foundKeys = {};
    for (final LocalConfig record in records) {
      foundKeys.add(record.subConfigKey);
      final ReadProgressEntry? entry = _entryFromRecord(record);
      _progressCache[record.subConfigKey] = entry;
      if (entry != null) {
        result[record.subConfigKey] = entry;
      }
    }
    for (final String key in uncachedKeys.difference(foundKeys)) {
      _progressCache[key] = null;
    }
    return result;
  }

  /// Raw stored values, unread markers included, loaded in one query.
  Future<Map<String, ReadProgressRecord>> getProgressRecords(
    Set<String> recordKeys,
  ) async {
    if (recordKeys.isEmpty) {
      return {};
    }
    final List<LocalConfig> records = await localConfigService.readBySubKeys(
      configKey: ConfigEnum.readIndexRecord,
      subConfigKeys: recordKeys,
    );
    return {
      for (final LocalConfig record in records)
        record.subConfigKey: ReadProgressRecord(
          key: record.subConfigKey,
          value: record.value,
          utime: record.utime,
        ),
    };
  }

  /// Clamps an already-stored progress entry for [url] to `[0, pageCount - 1]`
  /// when the gallery's actual [pageCount] is smaller (e.g., when progress was
  /// pre-mapped from an older version before the new version's page count was known).
  Future<bool> clampProgressToPageCount({required GalleryUrl url, required int pageCount}) async {
    if (pageCount <= 0) {
      return false;
    }
    final ReadProgressEntry? entry = await getReadProgressEntryOf(url);
    if (entry == null || entry.pageIndex < pageCount) {
      return false;
    }
    await updateReadProgress(url.contentKey, pageCount - 1);
    return true;
  }

  /// Clear cache and notify all listeners to rebuild (e.g. after cloud sync)
  void clearCacheAndRefresh() {
    final List<String> cachedKeys = _progressCache.keys.toList(growable: false);
    _progressCache.clear();
    if (cachedKeys.isNotEmpty) {
      updateSafely(<Object>[for (final String key in cachedKeys) '$readProgressUpdateId::$key']);
    }
    updateSafely();
  }

  /// Reset read progress by writing the unread marker, and notify listeners
  Future<void> deleteReadProgress(String recordKey) {
    return writeProgressValue(recordKey, '');
  }

  /// Update read progress and notify listeners
  Future<void> updateReadProgress(String recordKey, int index) {
    return writeProgressValue(recordKey, index.toString());
  }

  /// Write a page index or the unread marker ('') with the current time,
  /// mark it for cloud sync and notify listeners.
  Future<void> writeProgressValue(String recordKey, String value) async {
    await localConfigService.write(
      configKey: ConfigEnum.readIndexRecord,
      subConfigKey: recordKey,
      value: value,
    );
    final LocalConfig? record = await localConfigService.readRecord(
      configKey: ConfigEnum.readIndexRecord,
      subConfigKey: recordKey,
    );
    _progressCache[recordKey] = _entryFromRecord(record);
    await pendingSyncTracker.markProgressPending(recordKey);
    _notifyProgressChanged(recordKey);
  }

  /// Batch form of [writeProgressValue]: one write, one sync mark and one
  /// notification. Returns the stored records.
  Future<Map<String, ReadProgressRecord>> writeProgressValues(
    Map<String, String> valuesByKey,
  ) async {
    if (valuesByKey.isEmpty) {
      return {};
    }
    final String utime = SyncTimeUtil.nowIso();
    await localConfigService.batchWrite(
      valuesByKey.entries
          .map(
            (MapEntry<String, String> entry) => LocalConfigCompanion(
              configKey: drift.Value(ConfigEnum.readIndexRecord.key),
              subConfigKey: drift.Value(entry.key),
              value: drift.Value(entry.value),
              utime: drift.Value(utime),
            ),
          )
          .toList(growable: false),
    );
    await pendingSyncTracker.markProgressPendingAll(valuesByKey.keys);
    clearCacheAndRefresh();
    return {
      for (final MapEntry<String, String> entry in valuesByKey.entries)
        entry.key: ReadProgressRecord(
          key: entry.key,
          value: entry.value,
          utime: utime,
        ),
    };
  }

  void _notifyProgressChanged(String recordKey) {
    // Keep the targeted notification used by per-gallery GetBuilders, while
    // also waking aggregate consumers such as the Komga browse page. GetX
    // group updates do not notify listeners registered without an id.
    updateSafely(['$readProgressUpdateId::$recordKey']);
    updateSafely();
  }

  ReadProgressEntry? _entryFromRecord(LocalConfig? record) {
    if (record == null || record.value.isEmpty) {
      return null;
    }
    return ReadProgressEntry(
      key: record.subConfigKey,
      pageIndex: int.tryParse(record.value) ?? 0,
      lastReadAt:
          SyncTimeUtil.tryParse(record.utime) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}
