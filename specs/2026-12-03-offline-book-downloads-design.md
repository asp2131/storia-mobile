# Offline book downloads — design

Status: approved in conversation 2026-12-03. Build approach is the implementer's call (user handed over the how).

## Why

1. Kids read on trips with no wifi.
2. The team demos Loratone on wifi-only iPads in venues with bad or no signal. A demo exposes everything the audience sees, so the signed-in library, My shelf and reader must all work with no network, from a cold start.

## Goals

- The kid taps a save chip on a cover. Progress ring, then ✓. A saved book carries everything it plays: cover, page art, narration, soundscapes, word timings, parent-recorded narration tracks, and word-help pronunciation clips.
- My shelf gets a "Ready offline" row on top.
- Cold start with no network: still signed in, same child, library loads from saved books only (no dimmed "broken" covers), banner "No wifi. Your saved books are ready.", footer "More books when you're back online."
- Parent area (behind the gate): "Saved books · N MB", remove one, "Save all books" (demo prep in one tap).
- A download that drops partway never shows ✓, resumes from where it stopped (on retry tap or when connectivity returns).

## Non-goals

- The pre-signup intro demo (separate later work; it could later bundle a saved book via the existing sample-manifest pipeline).
- Web. `dart:io` file storage only; the save chip is hidden on web.
- A "wifi only" setting, auto-saving in-progress books, a "Save for offline" item in the reader sheet.
- Download size shown before saving.

## Anti-goals

- Saved books that expire or need a periodic online check (breaks the "nothing that expires" parent promise).
- Kids deleting saved books.
- Error pop-ups mid-demo from analytics/likes failing offline (already silent today: analytics catches, likes are local).

## Constraints found in the code

- Auth: supabase_flutter 2.12 / gotrue 2.18 already restore the persisted session at launch and keep it when refresh fails with a network error. No token work needed.
- Routing uses only local state (session + active child id in SharedPreferences), so a cold start offline reaches the library already.
- Reading progress and likes are already device-local.
- Page art goes through `ResilientCacheManager` (14-day / 200-file eviction); audio streams via `just_audio.setUrl`. Neither is durable, so saved books need their own storage.
- Word help infers "full word" vs "breakdown" from the URL path (`/pronunciations/full-word/`, `/pronunciations/breakdown/`). Local paths must keep the URL's path segments.
- iOS changes the app container path across updates, so absolute file paths must never be persisted.
- Poor-signal wifi makes requests hang rather than fail; network calls on these paths need timeouts.

## Approaches considered

1. **Mirror-and-rewrite (picked).** Save each source JSON payload exactly as fetched (book row with pages, narration tracks, pronunciation rows). Download every `*url`/`*Url` value to `<support>/offline_books/<bookId>/<host>/<url path>`. On load, rewrite each URL whose mirror file exists to a `file://` URI, then run the existing parsers. Reader, audio engine and word help barely change: they just learn `file://`. Keeps URL path segments (word help keeps working), stores no absolute paths, and resume is "skip files that exist".
2. **Durable cache manager.** A second `CacheManager` with no eviction, prefetching every URL, and making every consumer (images, three audio players) resolve through it. Less parsing code, but every playback site has to change, storage is opaque (hard to size/delete per book), and offline metadata still needs separate saving.
3. **Bundle format = sample manifest.** Convert saved books to the onboarding sample manifest schema. Attractive for the future intro demo, but that schema drops fields (soundscape assignments, overlays, tracks) and would need a second parser path now.

## Design

### Storage (`lib/src/features/offline/offline_book_store.dart`)

`<applicationSupportDirectory>/offline_books/<bookId>/`
- `book.json` = `{savedAt, book: <raw Supabase row>, tracks: <raw API tracks list>, pronunciations: <raw rows>}`. Written last, via temp file + rename: its presence is the "complete" marker.
- Media at `<host>/<decoded path segments>`. Segments `.`/`..`/empty are rejected (server data crossing into the filesystem). Downloads go to `<file>.part`, then rename.
- Media URLs = string values whose key ends in `url` (case-insensitive) and that parse as http(s). Deduped. 4 concurrent downloads. A media URL that fails permanently (non-2xx) fails the save, so ✓ always means complete.

### Read path (local-first for saved books)

- `currentBookProvider`: saved → parse saved book; else network.
- `bookManifestProvider`: saved → parse saved rows; else network.
- `bookNarrationTracksProvider`: network with a 5 s timeout first (parents may record new tracks after saving), saved tracks on failure.
- `libraryCatalogProvider` (replaces `bookLibraryProvider`): network with a 10 s timeout → `LibraryCatalog(books, offline: false)`; on failure, saved books → `offline: true`; no saved books → rethrow (existing "could not load" screen).
- `childProfilesProvider`: on success caches the list in SharedPreferences; on failure serves the cache (greeting keeps the child's name offline).
- Connectivity regained (`connectivity_plus`, already a dependency): refetch the catalog if offline, retry failed downloads.

### Rendering `file://`

- `ReaderMediaSource.parse` gains `FileReaderMediaSource` → `FileImage`. `readerPageImageProvider` handles file URIs.
- Cover/page-art call sites that use `Image.network`/`CachedNetworkImage` directly (library cover, celebration cover, narration record pass) branch to `Image.file` for `file://`.
- Audio: `just_audio.setUrl` already accepts `file://`.

### UI

- `OfflineSaveChip(book)`: top-right of each cover tile and the hero card, outside the tile's excluded semantics so screen readers reach it. States: save (⤓) → saving (progress ring) → saved (✓, tap does nothing) → failed (↻, tap retries). Hidden when storage is unavailable (web, tests).
- My shelf: "Ready offline" grid on top, then "Still reading". Empty only when both are empty.
- Library offline: banner under the header, footer line at the end.
- Settings: "Saved books" section with total size, per-book remove, "Save all books".

## Builder's calls

- Saved books are device-wide (siblings share them).
- Local-first means a content edit to an already-saved book shows after remove + re-save.
- Storage lives in Application Support (not Caches, which iOS may purge). Not excluded from iCloud backup; revisit if backup size complaints appear.
- Fonts come from `google_fonts` runtime fetch and are cached after the first online launch; bundling them is out of scope.
