import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/media/reader_media_source.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../narration_studio/data/narration_providers.dart';
import 'offline_book_store.dart';

/// Saved books on this device, or null where there is no file storage (web,
/// widget tests without the path_provider plugin). UI hides itself on null.
final offlineBookStoreProvider = FutureProvider<OfflineBookStore?>((ref) async {
  if (kIsWeb) return null;
  try {
    // Application Support, not Caches: iOS may purge Caches, and saved books
    // must never vanish on their own.
    final support = await getApplicationSupportDirectory();
    final root = Directory(p.join(support.path, kOfflineBooksDirName));
    await root.create(recursive: true);
    await excludeFromBackup(root);
    return OfflineBookStore(root);
  } catch (error) {
    debugPrint('[offline] no file storage: $error');
    return null;
  }
});

const _backupChannel = MethodChannel('loratone/backup');

/// Keeps re-downloadable books out of iCloud backups, as Apple's storage
/// guidelines require (App Review 2.23). Marking the folder covers everything
/// inside it. Best effort: a failure must never stop a book from saving.
// ponytail: iOS only; Android Auto Backup still includes the folder (it skips
// backups over 25 MB), add backup rules if Android ships offline books.
Future<void> excludeFromBackup(Directory dir) async {
  if (defaultTargetPlatform != TargetPlatform.iOS) return;
  try {
    await _backupChannel.invokeMethod<void>('excludeFromBackup', dir.path);
  } catch (error) {
    debugPrint('[offline] backup exclusion failed: $error');
  }
}

enum OfflineState { none, saving, saved, failed }

@immutable
class OfflineDownload {
  const OfflineDownload(this.state, [this.progress = 0]);

  static const saved = OfflineDownload(OfflineState.saved, 1);

  final OfflineState state;

  /// 0..1 while [OfflineState.saving].
  final double progress;
}

/// Metadata fetches give up after this; a dead venue wifi must not leave the
/// save ring spinning forever.
const _kMetadataTimeout = Duration(seconds: 20);

/// Per-book save state, seeded from disk. Device-wide: siblings on the same
/// iPad share saved books.
class OfflineDownloadsController
    extends StateNotifier<Map<String, OfflineDownload>> {
  OfflineDownloadsController(this._ref) : super(const {}) {
    unawaited(_seed());
  }

  final Ref _ref;

  Future<OfflineBookStore?> get _store =>
      _ref.read(offlineBookStoreProvider.future);

  Future<void> _seed() async {
    final store = await _store;
    if (store == null) return;
    final ids = await store.savedIds();
    if (!mounted) return;
    // In-flight states (a save tapped during seeding) win over disk.
    state = {for (final id in ids) id: OfflineDownload.saved, ...state};
  }

  void _set(String bookId, OfflineDownload download) {
    if (!mounted) return;
    state = {...state, bookId: download};
  }

  /// Downloads [bookId] with everything it plays. No-op while saving or once
  /// saved, so double taps start one download.
  Future<void> save(String bookId) async {
    final current = state[bookId]?.state;
    if (current == OfflineState.saving || current == OfflineState.saved) return;
    // Set before the first await so a second tap sees it.
    _set(bookId, const OfflineDownload(OfflineState.saving));

    try {
      final store = await _store;
      if (store == null) throw StateError('No offline storage');
      final book = await _ref
          .read(bookRepositoryProvider)
          .getBookJson(bookId)
          .timeout(_kMetadataTimeout);
      if (book == null) throw StateError('Book $bookId not found');
      final pronunciations = await _ref
          .read(pronunciationRepositoryProvider)
          .fetchRows(bookId)
          .timeout(_kMetadataTimeout);
      // Recorded narration is a bonus: its API being down must not block
      // saving the book itself.
      final tracks = await _ref
          .read(narrationRepositoryProvider)
          .getTracksJson(bookId)
          .timeout(_kMetadataTimeout)
          .catchError((Object _) => const <Map<String, dynamic>>[]);

      await store.save(
        bookId,
        (book: book, tracks: tracks, pronunciations: pronunciations),
        onProgress: (progress) =>
            _set(bookId, OfflineDownload(OfflineState.saving, progress)),
      );
      _set(bookId, OfflineDownload.saved);
    } catch (error) {
      debugPrint('[offline] saving $bookId failed: $error');
      _set(bookId, const OfflineDownload(OfflineState.failed));
    }
  }

  /// Saves each book in turn (one at a time keeps a slow wifi usable).
  Future<void> saveAll(Iterable<String> bookIds) async {
    for (final id in bookIds) {
      await save(id);
    }
  }

  /// Deletes a saved book. Ignored mid-save so files aren't pulled out from
  /// under the download.
  Future<void> remove(String bookId) async {
    if (state[bookId]?.state == OfflineState.saving) return;
    final store = await _store;
    await store?.remove(bookId);
    if (!mounted) return;
    state = {...state}..remove(bookId);
  }

  /// Resumes every save that stopped (already-downloaded files are skipped).
  void retryFailed() {
    for (final entry in state.entries.toList()) {
      if (entry.value.state == OfflineState.failed) unawaited(save(entry.key));
    }
  }
}

final offlineDownloadsProvider =
    StateNotifierProvider<
      OfflineDownloadsController,
      Map<String, OfflineDownload>
    >((ref) => OfflineDownloadsController(ref));

/// One saved book's payloads with local `file://` media, or null when the
/// book isn't saved. Re-read when that book's save state changes.
final savedBookDataProvider = FutureProvider.family<OfflineBookData?, String>((
  ref,
  bookId,
) async {
  ref.watch(offlineDownloadsProvider.select((m) => m[bookId]?.state));
  final store = await ref.watch(offlineBookStoreProvider.future);
  return store?.load(bookId);
});

typedef SavedBookSummary = ({Book book, int bytes});

/// Every saved book, newest saved first, read straight from disk.
Future<List<SavedBookSummary>> loadSavedBooks(OfflineBookStore store) async {
  final saved = <SavedBookSummary>[];
  for (final id in await store.savedIds()) {
    final data = await store.load(id);
    if (data == null) continue;
    saved.add((
      book: Book.fromJson(data.book),
      bytes: await store.sizeBytes(id),
    ));
  }
  return saved;
}

/// Saved books for My shelf and Settings. Re-read only when the set of saved
/// books changes, not on every progress tick.
final savedBooksProvider = FutureProvider<List<SavedBookSummary>>((ref) async {
  ref.watch(
    offlineDownloadsProvider.select(
      (m) => ([
        for (final e in m.entries)
          if (e.value.state == OfflineState.saved) e.key,
      ]..sort()).join(','),
    ),
  );
  final store = await ref.watch(offlineBookStoreProvider.future);
  return store == null ? const [] : loadSavedBooks(store);
});

final connectivityProvider = StreamProvider<List<ConnectivityResult>>(
  (ref) => Connectivity().onConnectivityChanged,
);
