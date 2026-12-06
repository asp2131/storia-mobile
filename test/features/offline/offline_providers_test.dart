import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:loratone/src/data/book_repository.dart';
import 'package:loratone/src/data/models.dart';
import 'package:loratone/src/data/pronunciation_repository.dart';
import 'package:loratone/src/data/providers.dart';
import 'package:loratone/src/features/narration_studio/data/narration_providers.dart';
import 'package:loratone/src/features/narration_studio/data/narration_repository.dart';
import 'package:loratone/src/features/offline/offline_book_store.dart';
import 'package:loratone/src/features/offline/offline_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

Map<String, dynamic> _bookJson() => {
  'id': 'b1',
  'title': 'Rain',
  'cover_url': 'https://cdn.test/covers/b1.png',
  'pages': [
    {'id': 'p1', 'page_number': 1, 'image_url': 'https://cdn.test/p1.png'},
  ],
};

final _wordRows = [
  {
    'normalized_word': 'cat',
    'status': 'generated',
    'full_word_url':
        'https://cdn.test/storage/v1/object/public/pronunciations/full-word/cat.mp3',
  },
];

OfflineBookData _data() =>
    (book: _bookJson(), tracks: const [], pronunciations: _wordRows);

/// Network stand-in. Members a test doesn't stub throw via noSuchMethod,
/// which proves the code under test never reached the network for them.
class _FakeBooks implements BookRepository {
  _FakeBooks({this.catalog = const [], this.fail = false, this.hang = false});

  final List<Book> catalog;
  final bool fail;
  final bool hang;
  Completer<void>? gate;
  int jsonCalls = 0;

  @override
  Future<List<Book>> getPublishedBooks() {
    if (hang) return Completer<List<Book>>().future;
    if (fail) return Future.error(const SocketException('offline'));
    return Future.value(catalog);
  }

  @override
  Future<Map<String, dynamic>?> getBookJson(
    String bookId, {
    bool publishedOnly = false,
  }) async {
    jsonCalls++;
    await gate?.future;
    return _bookJson();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePronunciations implements PronunciationRepository {
  @override
  Future<List<Map<String, dynamic>>> fetchRows(String bookId) async =>
      _wordRows;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNarration implements NarrationRepository {
  @override
  Future<List<Map<String, dynamic>>> getTracksJson(String bookId) async =>
      const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MockClient _bytesClient() => MockClient(
  (request) async => http.Response.bytes(request.url.toString().codeUnits, 200),
);

void main() {
  late Directory root;
  late OfflineBookStore store;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('offline_providers_test');
    store = OfflineBookStore(root, client: _bytesClient());
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  ProviderContainer container(_FakeBooks books) {
    final c = ProviderContainer(
      overrides: [
        offlineBookStoreProvider.overrideWith((ref) async => store),
        bookRepositoryProvider.overrideWithValue(books),
        pronunciationRepositoryProvider.overrideWithValue(
          _FakePronunciations(),
        ),
        narrationRepositoryProvider.overrideWithValue(_FakeNarration()),
        catalogTimeoutProvider.overrideWithValue(
          const Duration(milliseconds: 10),
        ),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  test('catalog is online when the network answers', () async {
    const book = Book(id: 'n1', title: 'New', pageCount: 3, pages: []);
    final c = container(_FakeBooks(catalog: const [book]));

    final catalog = await c.read(libraryCatalogProvider.future);

    expect(catalog.offline, isFalse);
    expect(catalog.books.single.id, 'n1');
  });

  test('catalog falls back to saved books when the network fails', () async {
    await store.save('b1', _data());
    final c = container(_FakeBooks(fail: true));

    final catalog = await c.read(libraryCatalogProvider.future);

    expect(catalog.offline, isTrue);
    expect(catalog.books.single.title, 'Rain');
    expect(catalog.books.single.coverUrl, startsWith('file://'));
  });

  test('catalog falls back when network hangs', () async {
    await store.save('b1', _data());
    final c = container(_FakeBooks(hang: true));

    final catalog = await c.read(libraryCatalogProvider.future);

    expect(catalog.offline, isTrue);
    expect(catalog.books.single.id, 'b1');
  });

  test('catalog rethrows when offline with nothing saved', () async {
    final c = container(_FakeBooks(fail: true));

    await expectLater(
      c.read(libraryCatalogProvider.future),
      throwsA(isA<SocketException>()),
    );
  });

  test('currentBookProvider reads a saved book without the network', () async {
    await store.save('b1', _data());
    final c = container(_FakeBooks(fail: true));

    final book = (await c.read(currentBookProvider('b1').future))!;

    expect(book.title, 'Rain');
    expect(book.pages.single.imageUrl, startsWith('file://'));
  });

  test('pronunciation repository prefers saved rows', () async {
    await store.save('b1', _data());
    final saved = await store.load('b1');
    final repo = PronunciationRepository(
      SupabaseClient('https://unused.test', 'anon'),
      savedRows: (bookId) async => bookId == 'b1' ? saved!.pronunciations : null,
    );

    final manifest = (await repo.getManifestForBook('b1'))!;

    final word = manifest.entries['cat']!;
    expect(word.fullWord!.url, startsWith('file://'));
    expect(word.fullWord!.url, contains('/pronunciations/full-word/'));
  });

  test('save twice runs one download', () async {
    final books = _FakeBooks()..gate = Completer<void>();
    final c = container(books);
    final downloads = c.read(offlineDownloadsProvider.notifier);

    final first = downloads.save('b1');
    final second = downloads.save('b1');
    books.gate!.complete();
    await Future.wait([first, second]);

    expect(books.jsonCalls, 1);
    expect(c.read(offlineDownloadsProvider)['b1']!.state, OfflineState.saved);
    expect(store.isSaved('b1'), isTrue);
  });

  test('remove ignores a saving book', () async {
    final books = _FakeBooks()..gate = Completer<void>();
    final c = container(books);
    final downloads = c.read(offlineDownloadsProvider.notifier);

    final saving = downloads.save('b1');
    await downloads.remove('b1');
    books.gate!.complete();
    await saving;

    expect(c.read(offlineDownloadsProvider)['b1']!.state, OfflineState.saved);
    expect(store.isSaved('b1'), isTrue);
  });
}
