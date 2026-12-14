import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../data/models.dart';
import '../../../data/providers.dart';
import '../application/narration_track_selection.dart';
import '../domain/narration_track.dart';
import 'narration_repository.dart';
import '../../offline/offline_providers.dart';

final narrationHttpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

final narrationRepositoryProvider = Provider<NarrationRepository>((ref) {
  final supabase = ref.watch(supabaseClientProvider);
  return NarrationRepository(
    client: ref.watch(narrationHttpClientProvider),
    apiBaseUrl: ref.watch(apiBaseUrlProvider),
    currentAccessToken: () => supabase.auth.currentSession?.accessToken,
  );
});

/// Tracks this account recorded for a book.
///
/// Failure is not fatal: the reader falls back to the published narration, so
/// a network hiccup must never block opening a book.
final bookNarrationTracksProvider =
    FutureProvider.family<List<NarrationTrack>, String>((ref, bookId) async {
      if (bookId.isEmpty) return const <NarrationTrack>[];

      // Network first, so a voice recorded after saving still shows up. A
      // saved book only waits briefly before using its downloaded tracks.
      final saved = await ref.watch(savedBookDataProvider(bookId).future);
      try {
        final repo = ref.watch(narrationRepositoryProvider);
        return await repo
            .getTracksForBook(bookId)
            .timeout(Duration(seconds: saved == null ? 5 : 2));
      } catch (_) {
        return [
          for (final track in saved?.tracks ?? const <Map<String, dynamic>>[])
            NarrationTrack.fromJson(track),
        ];
      }
    });

String _selectionKey(String bookId) => 'narration_track:$bookId';

/// Which narration voice the reader should use for a book.
///
/// `null` means the published Storia voice.
class NarrationTrackSelection extends StateNotifier<String?> {
  NarrationTrackSelection(this._bookId) : super(null) {
    restored = _restore();
  }

  final String _bookId;
  late final Future<void> restored;
  bool _chosen = false;

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted && !_chosen) state = prefs.getString(_selectionKey(_bookId));
    } catch (_) {
      // Keep the published voice when local preferences are unavailable.
    }
  }

  Future<void> select(String? trackId) async {
    _chosen = true;
    state = trackId;
    final prefs = await SharedPreferences.getInstance();
    if (trackId == null) {
      await prefs.remove(_selectionKey(_bookId));
    } else {
      await prefs.setString(_selectionKey(_bookId), trackId);
    }
  }
}

final narrationTrackSelectionProvider =
    StateNotifierProvider.family<NarrationTrackSelection, String?, String>(
      (ref, bookId) => NarrationTrackSelection(bookId),
    );

/// The book the reader actually renders: published pages with the selected
/// parent narration swapped in.
final readerBookProvider = FutureProvider.family<Book?, String>((
  ref,
  bookId,
) async {
  // Restore the local choice alongside the book. The default voice is
  // already in the pages and needs no parent-recordings request.
  final selection = narrationTrackSelectionProvider(bookId);
  final book = ref.watch(currentBookProvider(bookId).future);
  await ref.watch(selection.notifier).restored;
  final selectedId = ref.watch(selection);
  if (selectedId == null) return book;

  final tracks = ref.watch(bookNarrationTracksProvider(bookId).future);
  final pages = await book;
  if (pages == null) return null;
  return applyTrackToBook(
    pages,
    resolveSelectedTrack(await tracks, selectedId),
  );
});
