import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'analytics_repository.dart';
import 'book_repository.dart';
import 'models.dart';
import 'pronunciation_models.dart';
import 'pronunciation_repository.dart';
import '../features/offline/offline_providers.dart';

final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

final apiBaseUrlProvider = Provider<String>((ref) {
  // Deployed web calls /api on its own origin and the Cloudflare worker
  // (cloudflare/book-share-worker.mjs) forwards it. School filters block the
  // API host but not the app host. Local `flutter run -d chrome` is plain http
  // with no worker, so it keeps the .env.client URL.
  if (kIsWeb && Uri.base.scheme == 'https') return Uri.base.origin;
  return dotenv.env['API_BASE_URL'] ?? 'https://www.loratone.com';
});

/// Current child profile used by backend analytics routes.
///
/// Defaults to null for tests and non-app containers. `main.dart` overrides this
/// with the shared-preferences backed active child profile selection.
final currentChildProfileIdProvider = Provider<String?>((ref) => null);

/// Per-install anonymous id for reading analytics while signed out. `main.dart`
/// overrides it with [loadAnonId]; null (tests) turns the guest path off.
final anonIdProvider = Provider<String?>((ref) => null);

final analyticsHttpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

final analyticsTransportProvider = Provider<AnalyticsTransport>((ref) {
  return HttpAnalyticsTransport(
    client: ref.watch(analyticsHttpClientProvider),
    apiBaseUrl: ref.watch(apiBaseUrlProvider),
  );
});

final analyticsRepositoryProvider = Provider<AnalyticsRepository>((ref) {
  final supabase = ref.watch(supabaseClientProvider);
  return AnalyticsRepository(
    transport: ref.watch(analyticsTransportProvider),
    currentUserId: () => supabase.auth.currentSession?.user.id,
    currentAccessToken: () => supabase.auth.currentSession?.accessToken,
    currentChildProfileId: () => ref.read(currentChildProfileIdProvider),
    currentAnonId: () => ref.read(anonIdProvider),
  );
});

/// Fires funnel events the backend cannot infer from reader activity:
/// `app_opened` once per launch with a restored session, and
/// `signup_completed` / `signin_completed` on each sign-in. Watched from the
/// app root so it lives for the whole process.
final authAnalyticsListenerProvider = Provider<void>((ref) {
  final supabase = ref.watch(supabaseClientProvider);
  final analytics = ref.watch(analyticsRepositoryProvider);

  if (supabase.auth.currentSession != null) {
    unawaited(analytics.track(AnalyticsEventType.appOpened));
  }

  final subscription = supabase.auth.onAuthStateChange.listen((data) {
    if (data.event != AuthChangeEvent.signedIn) return;
    final user = data.session?.user;
    if (user == null) return;
    // ponytail: "new user" = account created within the last two minutes.
    // Good enough to split sign-ups from returning sign-ins without a flag.
    final createdAt = DateTime.tryParse(user.createdAt);
    final isNew =
        createdAt != null &&
        DateTime.now().toUtc().difference(createdAt.toUtc()) <
            const Duration(minutes: 2);
    unawaited(
      analytics.track(
        isNew
            ? AnalyticsEventType.signupCompleted
            : AnalyticsEventType.signinCompleted,
        metadata: {'provider': user.appMetadata['provider']?.toString()},
      ),
    );
  });
  ref.onDispose(subscription.cancel);
});

final bookRepositoryProvider = Provider<BookRepository>((ref) {
  final supabase = ref.watch(supabaseClientProvider);
  return BookRepository(supabase);
});

/// The library's books, and whether they came from the network or (offline)
/// from saved books only.
class LibraryCatalog {
  const LibraryCatalog(this.books, {this.offline = false});

  final List<Book> books;
  final bool offline;
}

/// Venue wifi can connect yet never answer; give up and show saved books.
final catalogTimeoutProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 10),
);

final libraryCatalogProvider = FutureProvider<LibraryCatalog>((ref) async {
  final repo = ref.watch(bookRepositoryProvider);
  try {
    final books = await repo.getPublishedBooks().timeout(
      ref.watch(catalogTimeoutProvider),
    );
    return LibraryCatalog(books);
  } catch (_) {
    final store = await ref.read(offlineBookStoreProvider.future);
    final saved = store == null ? const [] : await loadSavedBooks(store);
    if (saved.isEmpty) rethrow;
    return LibraryCatalog([for (final s in saved) s.book], offline: true);
  }
});

final currentBookProvider = FutureProvider.family<Book?, String>((
  ref,
  bookId,
) async {
  if (bookId.isEmpty) {
    return null;
  }
  // Saved books open from disk, so they never wait on the network.
  final saved = await ref.watch(savedBookDataProvider(bookId).future);
  if (saved != null) return Book.fromJson(saved.book);
  final repo = ref.watch(bookRepositoryProvider);
  return repo.getBookById(bookId);
});

final pronunciationRepositoryProvider = Provider<PronunciationRepository>((
  ref,
) {
  final supabase = ref.watch(supabaseClientProvider);
  return PronunciationRepository(
    supabase,
    savedRows: (bookId) async =>
        (await ref.read(savedBookDataProvider(bookId).future))?.pronunciations,
  );
});

final bookManifestProvider =
    FutureProvider.family<BookPronunciationManifest?, String>((
      ref,
      bookId,
    ) async {
      if (bookId.isEmpty) {
        return null;
      }
      final repo = ref.watch(pronunciationRepositoryProvider);
      return repo.getManifestForBook(bookId);
    });

/// Automatic (follows the device), light or dark. Saved on this device.
final themeModeProvider = StateNotifierProvider<ThemeModePreference, ThemeMode>(
  (ref) => ThemeModePreference(),
);

class ThemeModePreference extends StateNotifier<ThemeMode> {
  // ponytail: restores async, so a saved manual mode can flash the device
  // mode for one frame at launch; preload prefs in main() if it shows.
  ThemeModePreference() : super(ThemeMode.system) {
    _restore();
  }

  static const key = 'app_theme_mode';
  bool _chosen = false;

  Future<void> _restore() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(key);
      if (!mounted || _chosen) return;
      state = ThemeMode.values.asNameMap()[saved] ?? state;
    } catch (_) {
      // No local storage: follow the device.
    }
  }

  Future<void> choose(ThemeMode mode) async {
    _chosen = true;
    state = mode;
    try {
      await (await SharedPreferences.getInstance()).setString(key, mode.name);
    } catch (_) {
      // Keep the choice for this session.
    }
  }
}
