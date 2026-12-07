# Offline Book Downloads Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A kid can save a book (art, audio, word help, recorded narration) and read it, plus see the library and My shelf, with no network, from a cold start.

**Architecture:** Save each raw JSON payload as fetched and mirror every `*url` value to `offline_books/<bookId>/<host>/<url path>`. On load, rewrite URLs whose mirror file exists to `file://` and reuse the existing parsers. Saved books are read local-first. The catalog falls back to saved books when the network fails or times out.

**Tech Stack:** Flutter, Riverpod 2.6 (hand-written providers, no codegen), `http` (+ `package:http/testing.dart` MockClient), `path_provider`, `path`, `connectivity_plus` 6.x, `just_audio`.

**Spec:** `specs/2026-12-03-offline-book-downloads-design.md`

## Global Constraints

- No codegen. `flutter analyze` zero warnings. Theme tokens (`LoratoneLibraryColors`, `libraryDisplay`, `libraryBody`), no inline hex.
- Never persist absolute file paths. Storage root: `getApplicationSupportDirectory()/offline_books`.
- Saved books never expire. Kids cannot delete; removal only in Settings (behind the parental gate).
- Web: no offline storage. `offlineBookStoreProvider` yields `null` on web or when `path_provider` throws; every UI piece hides itself then.
- Copy (exact): banner `No wifi. Your saved books are ready.`; footer `More books when you're back online.`; shelf section `Ready offline`, `Still reading`; Settings section `Saved books`, button `Save all books`. Never "episodes".
- Timeouts: catalog 10 s, narration tracks 5 s.
- Commits only when the user asks; work on branch `feat/offline-books`.

## Review Focus

1. Venue wifi connected but dead (requests hang): catalog must give up at 10 s and show saved books. Test in Task 2 (`catalog falls back when network hangs`).
2. iOS app update moves the container: a book saved under one root loads from another. Test in Task 1 (`loads after the store root moves`).
3. Interrupted download leaves a `.part` file: never counted as done. Test in Task 1 (`leftover part file is re-downloaded`).
4. Kid double-taps save: one download, not two. Test in Task 2 (`save twice runs one download`).
5. Remove pressed while a book is saving: remove is disabled for `saving` rows in Settings, and `remove()` ignores saving books. Test in Task 2 (`remove ignores a saving book`).

---

### Task 1: Offline book store

**Files:**
- Create: `lib/src/features/offline/offline_book_store.dart`
- Test: `test/features/offline/offline_book_store_test.dart`

**Interfaces:**
- Produces:
  - `typedef OfflineBookData = ({Map<String, dynamic> book, List<Map<String, dynamic>> tracks, List<Map<String, dynamic>> pronunciations});`
  - `Set<Uri> collectMediaUrls(Object? json)`: http(s) string values whose map key ends in `url` (case-insensitive), deduped, recursive through maps and lists.
  - `Object? rewriteMediaUrls(Object? json, String? Function(Uri url) localFor)`: deep copy that replaces those values when `localFor` returns non-null.
  - `String? mirrorPath(String bookDirPath, Uri url)`: `p.joinAll([bookDirPath, url.host, ...url.pathSegments])`; null if any segment is empty, `.`, `..`, or contains `/` or `\`, or the result is not within `bookDirPath`.
  - `class OfflineBookStore { OfflineBookStore(Directory root, {http.Client? client}); bool isSaved(String id); Future<List<String>> savedIds(); Future<OfflineBookData?> load(String id); Future<void> save(String id, OfflineBookData data, {void Function(double progress)? onProgress}); Future<void> remove(String id); Future<int> sizeBytes(String id); }`
  - `String formatBytes(int bytes)`: `"312 MB"`; below 1 MB → `"<1 MB"`.

- [ ] **Step 1: Write failing tests** (temp dir via `Directory.systemTemp.createTemp`, `MockClient` from `package:http/testing.dart` that counts requests per URL)
  - `collectMediaUrls finds nested media urls`: input with `cover_url`, `pages[0].image_url`, `pages[0].page_audio_assignments[0].audio_url`, track `pages[0].audioUrl`, plus `text_content: 'https://not-a-key.com'` and `image_url: 'asset:///x.png'` → exactly the 4 http URLs.
  - `mirrorPath keeps url path segments`: `https://x.supabase.co/storage/v1/object/public/pronunciations/full-word/cat.mp3` → ends with `x.supabase.co/storage/v1/object/public/pronunciations/full-word/cat.mp3`.
  - `mirrorPath rejects traversal`: `https://h/a/%2E%2E%2F%2E%2E/x.mp3` → null or `p.isWithin(bookDir, result)`.
  - `save then load rewrites urls to files`: after `save`, `isSaved('b1')` is true, `savedIds()` is `['b1']`. `load('b1')!.book['pages'][0]['image_url']` starts with `file://` and `File.fromUri(...)` exists with the served bytes. `onProgress` last value is `1.0`.
  - `failed file keeps book unsaved and resume fetches only the rest`: client returns 500 for one URL → `save` throws, `isSaved` false. A second `save` with a healthy client requests only that URL (counter is 1 for it, 0 for the others).
  - `leftover part file is re-downloaded`: pre-create `<mirror>.part` for one URL → `save` requests that URL.
  - `loads after the store root moves`: save under root A, `rename` A → B, `OfflineBookStore(B).load('b1')` gives `file://` URIs under B that exist.
  - `remove deletes the book`: after `remove`, `isSaved` false and the dir is gone.
  - `formatBytes`: `0 → '<1 MB'`, `312 * 1024 * 1024 → '312 MB'`.

- [ ] **Step 2: Run** `flutter test test/features/offline/offline_book_store_test.dart`. Expected: FAIL (file missing).

- [ ] **Step 3: Implement** `offline_book_store.dart`. Save algorithm:

```text
dir = root/<id>; urls = collectMediaUrls of book + tracks + pronunciations
for each url (pool of 4): path = mirrorPath(dir, url) ?? skip
  if File(path) exists → done
  else GET → non-2xx throws → write path.part → rename to path
  report done/total
write book.json.tmp {savedAt: ISO-8601 UTC, book, tracks, pronunciations} → rename to book.json
```

`load` reads `book.json` and rewrites each part with `localFor = (u) => mirror exists ? Uri.file(path).toString() : null`. `savedIds` sorts by `savedAt`, newest first. `sizeBytes` sums files recursively.

- [ ] **Step 4: Run** the same command. Expected: all PASS.

### Task 2: Offline providers and local-first data

**Files:**
- Create: `lib/src/features/offline/offline_providers.dart`
- Modify: `lib/src/data/book_repository.dart` (add raw fetch), `lib/src/data/pronunciation_repository.dart` (split fetch/parse), `lib/src/features/narration_studio/data/narration_repository.dart` (raw tracks), `lib/src/features/narration_studio/data/narration_providers.dart` (`bookNarrationTracksProvider`), `lib/src/data/providers.dart` (`currentBookProvider`, `bookManifestProvider`, replace `bookLibraryProvider` with `libraryCatalogProvider`)
- Test: `test/features/offline/offline_providers_test.dart`

**Interfaces:**
- Consumes: Task 1 `OfflineBookStore`, `OfflineBookData`.
- Produces:
  - `BookRepository.getBookJson(String id) → Future<Map<String, dynamic>?>` (same select as today; `_getBookById` parses it).
  - `NarrationRepository.getTracksJson(String bookId) → Future<List<Map<String, dynamic>>>` (`getTracksForBook` maps it).
  - `PronunciationRepository.fetchRows(String bookId) → Future<List<Map<String, dynamic>>>` (throws on error) and `static BookPronunciationManifest manifestFromRows(String bookId, List<Map<String, dynamic>> rows)`. `_fetch` keeps its cache, cooldown and logging.
  - `offlineBookStoreProvider: FutureProvider<OfflineBookStore?>`.
  - `enum OfflineState { none, saving, saved, failed }`; `class OfflineDownload { final OfflineState state; final double progress; }`.
  - `offlineDownloadsProvider: StateNotifierProvider<OfflineDownloadsController, Map<String, OfflineDownload>>`. Methods: `Future<void> save(String bookId)`, `Future<void> saveAll(Iterable<String> ids)` (sequential), `Future<void> remove(String bookId)`, `void retryFailed()`. Seeds `saved` from `store.savedIds()`. Save fetches book JSON + pronunciation rows (errors fail the save) + tracks (errors → `[]`).
  - `savedBookDataProvider: FutureProvider.family<OfflineBookData?, String>`, re-evaluated when that book's state changes (watch with `select`).
  - `typedef SavedBookSummary = ({Book book, int bytes});` and `savedBooksProvider: FutureProvider<List<SavedBookSummary>>` (newest saved first; re-evaluated when the set of saved ids changes).
  - `class LibraryCatalog { const LibraryCatalog(this.books, {this.offline = false}); final List<Book> books; final bool offline; }`
  - `catalogTimeoutProvider = Provider<Duration>((_) => const Duration(seconds: 10))`
  - `libraryCatalogProvider: FutureProvider<LibraryCatalog>`: network with timeout → online; on any error → saved books → `offline: true`; none saved → rethrow.
  - `connectivityProvider: StreamProvider<List<ConnectivityResult>>`.
  - Read path: `currentBookProvider` uses saved data first. `bookManifestProvider` uses `manifestFromRows` on saved rows first. `bookNarrationTracksProvider` tries network with a 5 s timeout, then saved tracks, then `[]`.

- [ ] **Step 1: Write failing tests** (`ProviderContainer` with overrides: `offlineBookStoreProvider` → a store over a temp dir with a `MockClient`, fake `BookRepository`/`PronunciationRepository`/`NarrationRepository` subclasses)
  - `catalog is online when the network answers`: `offline == false`.
  - `catalog falls back to saved books when the network fails`: repo throws, one saved book → `offline == true`, one book with `file://` cover.
  - `catalog falls back when network hangs`: repo returns a never-completing future, `catalogTimeoutProvider` overridden to 10 ms → `offline == true`.
  - `catalog rethrows when offline with nothing saved`.
  - `currentBookProvider reads a saved book without the network`: book repo throws; `currentBookProvider('b1')` returns pages whose `imageUrl` starts with `file://`.
  - `save twice runs one download`: two concurrent `save('b1')` → `getBookJson` called once; final state `saved`.
  - `remove ignores a saving book`: `remove` during `save` leaves the book saved afterwards.

- [ ] **Step 2: Run** `flutter test test/features/offline/offline_providers_test.dart`. Expected: FAIL.

- [ ] **Step 3: Implement** the repository splits, `offline_providers.dart`, and the provider changes. `offlineBookStoreProvider` returns null when `kIsWeb` and catches `path_provider` errors (widget tests). Update the one `bookLibraryProvider` use in `library_screen.dart` to `libraryCatalogProvider` (`.books`). Update the `test/features/library/library_screen_test.dart` override to `libraryCatalogProvider.overrideWith((ref) async => failLoad ? throw Exception('offline') : LibraryCatalog(books ?? _books))`.

- [ ] **Step 4: Run** `flutter test test/features/offline/ test/features/library/ test/features/reader/ test/data/`. Expected: all PASS.

### Task 3: Render `file://` media

**Files:**
- Modify: `lib/src/core/media/reader_media_source.dart`, `lib/src/features/library/library_screen.dart` (`_CoverArt`), `lib/src/features/reader/celebration/book_celebration_screen.dart` (cover), `lib/src/features/narration_studio/presentation/narration_record_pass.dart` (page art)
- Test: `test/core/media/reader_media_source_test.dart`

**Interfaces:**
- Produces: `final class FileReaderMediaSource extends ReaderMediaSource { final Uri uri; }`; `parse('file:///…')` returns it; `imageProviderForReaderSource` → `FileImage`. `readerPageImageProvider(url)` wraps `FileImage` in the same `ResizeImage` for `file://`. `bool isFileMedia(String url)` and `File fileForMedia(String url)` helpers for the direct `Image.network`/`CachedNetworkImage` call sites, which branch to `Image.file` with the same decode size and error fallback.

- [ ] **Step 1: Write failing tests**: `parse accepts file uris` (type is `FileReaderMediaSource`, `rawValue` round-trips); `imageProviderForReaderSource returns FileImage for file uris`.
- [ ] **Step 2: Run** `flutter test test/core/media/reader_media_source_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement.** Audio needs no change (`just_audio.setUrl` accepts `file://`).
- [ ] **Step 4: Run** the same command. Expected: PASS.

### Task 4: Cached child profiles

**Files:**
- Modify: `lib/src/features/child/data/child_profile_providers.dart` (`childProfilesProvider`)
- Test: `test/features/child/child_profiles_cache_test.dart`

**Interfaces:**
- Produces: on success, writes `jsonEncode(profiles.map((p) => p.toJson()))` to SharedPreferences key `child_profiles_cache.<userId>`; on any fetch error, returns the cached list, or rethrows when there is no cache.

- [ ] **Step 1: Write failing test** `profiles come from cache when the fetch fails`: first container with a healthy fake repo loads `[Maya]`; second container with a throwing repo (same `SharedPreferences.setMockInitialValues` store, same authenticated user) returns `[Maya]`.
- [ ] **Step 2: Run** `flutter test test/features/child/child_profiles_cache_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `flutter test test/features/child/`. Expected: PASS.

### Task 5: Save chip, library offline mode, My shelf, Settings

**Files:**
- Create: `lib/src/features/offline/offline_save_chip.dart`
- Modify: `lib/src/features/library/library_screen.dart`, `lib/src/features/settings/settings_screen.dart`
- Test: `test/features/library/library_screen_test.dart`

**Interfaces:**
- Consumes: Task 2 providers.
- Produces: `class OfflineSaveChip extends ConsumerWidget { const OfflineSaveChip({required Book book}); }`, a 40 px circle with a ≥48 px tap target, `LoratoneLibraryColors.surface` background and `cardShadow`. States: `none` → `Icons.download_rounded`, tap saves; `saving` → `CircularProgressIndicator(value: progress)`; `saved` → `Icons.check_rounded` on `LoratoneLibraryColors.blue`, no tap action; `failed` → `Icons.refresh_rounded`, tap retries. Semantics labels: `Save <title> for offline`, `Saving <title>, <n> percent`, `<title> is saved for offline`, `Saving <title> stopped. Tap to try again.` Renders `SizedBox.shrink()` when the store is null.

Library changes:
- `_BookTile` and `_Hero`: wrap in a `Stack` with the chip at `top: 4, right: 4` (hero: `top: 8, right: 8`), outside the tile's `Semantics(excludeSemantics: true)`.
- `_LibraryHome` takes `offline`. When true: banner under `_Header` (`No wifi. Your saved books are ready.`, `Icons.wifi_off_rounded`, surface card) and a footer `More books when you're back online.` after `All books`. Hide `_ComicsBanner` (its button opens the web).
- `LibraryScreen.build`: `ref.listen(connectivityProvider, …)`: when any result is not `none`, invalidate `libraryCatalogProvider` if the catalog is offline, and call `retryFailed()`.
- `_ShelfView`: `Ready offline` grid from `savedBooksProvider` (subtitle `Ready offline`), then `Still reading` from checkpoints. Empty state only when both are empty.

Settings:
- Section `Saved books`, subtitle `Ready to read with no wifi · <formatBytes(total)>`. One `ListTile` per saved book (title, size, trailing delete `IconButton`, tooltip `Remove <title>`, disabled while `saving`). `ListTile` `Save all books`, with subtitle `Saving <done> of <total>…` while running. It saves catalog books that aren't saved yet. Hidden when the store is null.

- [ ] **Step 1: Write failing tests** in `library_screen_test.dart`: `offline catalog shows the no-wifi banner and footer` (override with `LibraryCatalog(_books, offline: true)`; finds both exact strings; `_ComicsBanner` copy absent); `online catalog shows no banner`.
- [ ] **Step 2: Run** `flutter test test/features/library/`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `flutter test test/features/library/`. Expected: PASS.

### Task 6: Verify on device

- [ ] **Step 1:** `./bin/verify.sh`. Expected: analyze clean, all tests pass.
- [ ] **Step 2:** Run on the iOS simulator (`flutter run -d <ios-sim>`). Save two books and watch ring → ✓; check `Ready offline` on My shelf; check Settings size, remove, and `Save all books`.
- [ ] **Step 3:** Offline check: turn off the Mac's wifi (the simulator shares the host network), kill and relaunch the app. Expected: library with the saved books only, banner, greeting keeps the child's name, saved book reads with art, narration, soundscape and word help. Capture screenshots with `xcrun simctl io booted screenshot`. Playwright web proof doesn't apply (no offline storage on web); say so in the handoff.
- [ ] **Step 4:** Log learnings to `.wolf/cerebrum.md`, append to `.wolf/memory.md`.
