import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:loratone/src/features/offline/offline_book_store.dart';

const _cover = 'https://cdn.test/storage/covers/b1.png';
const _page = 'https://cdn.test/storage/pages/p1.png';
const _soundscape = 'https://cdn.test/storage/audio/rain.mp3';
const _track = 'https://api.test/narrations/t1/p1.m4a';
const _word =
    'https://cdn.test/storage/v1/object/public/pronunciations/full-word/cat.mp3';

OfflineBookData _data() => (
  book: {
    'id': 'b1',
    'title': 'Rain',
    'cover_url': _cover,
    'pages': [
      {
        'id': 'p1',
        'image_url': _page,
        'text_content': 'https://not-a-key.com',
        'page_audio_assignments': [
          {'audio_type': 'soundscape', 'audio_url': _soundscape},
        ],
      },
    ],
  },
  tracks: [
    {
      'id': 't1',
      'pages': [
        {'pageId': 'p1', 'audioUrl': _track},
      ],
    },
  ],
  pronunciations: [
    {'normalized_word': 'cat', 'full_word_url': _word},
  ],
);

/// Serves every URL with its own bytes, counting requests per URL.
/// URLs in [failing] answer 500.
MockClient _client(Map<String, int> hits, {Set<String> failing = const {}}) {
  return MockClient((request) async {
    final url = request.url.toString();
    hits[url] = (hits[url] ?? 0) + 1;
    if (failing.contains(url)) return http.Response('nope', 500);
    return http.Response.bytes(url.codeUnits, 200);
  });
}

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('offline_store_test');
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('collectMediaUrls finds nested media urls', () {
    final data = _data();
    final urls = <Uri>{
      ...collectMediaUrls(data.book),
      ...collectMediaUrls(data.tracks),
      ...collectMediaUrls({
        'image_url': 'asset:///x.png',
        'text_content': 'https://not-a-key.com',
      }),
    };

    expect(urls.map((u) => u.toString()).toSet(), {
      _cover,
      _page,
      _soundscape,
      _track,
    });
  });

  test('mirrorPath keeps url path segments', () {
    final path = mirrorPath('/books/b1', Uri.parse(_word));

    expect(
      path,
      endsWith(
        p.join(
          'cdn.test',
          'storage/v1/object/public/pronunciations/full-word/cat.mp3',
        ),
      ),
    );
  });

  test('mirrorPath rejects traversal', () {
    const bookDir = '/books/b1';
    final path = mirrorPath(
      bookDir,
      Uri.parse('https://h/a/%2E%2E%2F%2E%2E/x.mp3'),
    );

    // An encoded slash smuggles "../.." into one segment; Dart already strips
    // plain (and %2E-encoded) dot segments while parsing.
    expect(path, isNull);
    final normalized = mirrorPath(
      bookDir,
      Uri.parse('https://h/a/%2E%2E/x.mp3'),
    );
    expect(normalized != null && p.isWithin(bookDir, normalized), isTrue);
  });

  test('save then load rewrites urls to files', () async {
    final hits = <String, int>{};
    final store = OfflineBookStore(root, client: _client(hits));
    final progress = <double>[];

    await store.save('b1', _data(), onProgress: progress.add);

    expect(store.isSaved('b1'), isTrue);
    expect(await store.savedIds(), ['b1']);
    expect(progress.last, 1.0);

    final loaded = (await store.load('b1'))!;
    final pages = loaded.book['pages'] as List;
    final imageUrl = (pages.first as Map)['image_url'] as String;
    expect(imageUrl, startsWith('file://'));
    final file = File.fromUri(Uri.parse(imageUrl));
    expect(await file.readAsString(), _page);
    expect((pages.first as Map)['text_content'], 'https://not-a-key.com');

    final trackPages = (loaded.tracks.first['pages'] as List).first as Map;
    expect(trackPages['audioUrl'], startsWith('file://'));
    final wordUrl = loaded.pronunciations.first['full_word_url'] as String;
    expect(wordUrl, contains('/pronunciations/full-word/'));
  });

  test(
    'failed file keeps book unsaved and resume fetches only the rest',
    () async {
      final hits = <String, int>{};
      final broken = OfflineBookStore(
        root,
        client: _client(hits, failing: {_soundscape}),
      );

      await expectLater(broken.save('b1', _data()), throwsA(anything));
      expect(broken.isSaved('b1'), isFalse);

      final retryHits = <String, int>{};
      final healthy = OfflineBookStore(root, client: _client(retryHits));
      await healthy.save('b1', _data());

      expect(healthy.isSaved('b1'), isTrue);
      expect(retryHits, {_soundscape: 1});
    },
  );

  test('a file missing on the server does not block saving', () async {
    // Supabase storage answers 400 for a deleted object; the book is just as
    // broken online, so the rest of it should still save.
    final store = OfflineBookStore(
      root,
      client: MockClient((request) async {
        final url = request.url.toString();
        return url == _soundscape
            ? http.Response('missing', 400)
            : http.Response.bytes(url.codeUnits, 200);
      }),
    );

    await store.save('b1', _data());

    expect(store.isSaved('b1'), isTrue);
    final loaded = (await store.load('b1'))!;
    final page = (loaded.book['pages'] as List).first as Map;
    final assignment = (page['page_audio_assignments'] as List).first as Map;
    expect(assignment['audio_url'], _soundscape);
    expect(page['image_url'], startsWith('file://'));
  });

  test('rate limiting still fails the save for a retry', () async {
    final store = OfflineBookStore(
      root,
      client: _client({}, failing: {}),
    );
    final limited = OfflineBookStore(
      root,
      client: MockClient((request) async => http.Response('slow down', 429)),
    );

    await expectLater(limited.save('b1', _data()), throwsA(anything));
    expect(store.isSaved('b1'), isFalse);
  });

  test('leftover part file is re-downloaded', () async {
    final partial = File(
      '${mirrorPath(p.join(root.path, 'b1'), Uri.parse(_page))!}.part',
    );
    await partial.create(recursive: true);
    await partial.writeAsString('half');

    final hits = <String, int>{};
    await OfflineBookStore(root, client: _client(hits)).save('b1', _data());

    expect(hits[_page], 1);
  });

  test('loads after the store root moves', () async {
    await OfflineBookStore(root, client: _client({})).save('b1', _data());
    final moved = Directory('${root.path}_moved');
    root = await root.rename(moved.path);

    final loaded = (await OfflineBookStore(root).load('b1'))!;
    final cover = loaded.book['cover_url'] as String;

    expect(cover, startsWith(Uri.directory(root.path).toString()));
    expect(File.fromUri(Uri.parse(cover)).existsSync(), isTrue);
  });

  test('remove deletes the book', () async {
    final store = OfflineBookStore(root, client: _client({}));
    await store.save('b1', _data());

    await store.remove('b1');

    expect(store.isSaved('b1'), isFalse);
    expect(Directory(p.join(root.path, 'b1')).existsSync(), isFalse);
  });

  test('formatBytes', () {
    expect(formatBytes(0), '<1 MB');
    expect(formatBytes(312 * 1024 * 1024), '312 MB');
  });
}
