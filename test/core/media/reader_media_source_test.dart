import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loratone/src/core/media/reader_media_source.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ReaderMediaSource.parse', () {
    test('parses a bundled asset URI into an asset path', () {
      final source = ReaderMediaSource.parse(
        'asset:///assets/onboarding/sample/pages/page-1.png',
      );
      expect(source, isA<AssetReaderMediaSource>());
      expect(source.assetPath, 'assets/onboarding/sample/pages/page-1.png');
    });

    test('passes an HTTP(S) resource through as a network source', () {
      final source = ReaderMediaSource.parse(
        'https://cdn.example.com/books/42/pages/1.png',
      );
      expect(source, isA<NetworkReaderMediaSource>());
      expect(
        source.uri,
        Uri.parse('https://cdn.example.com/books/42/pages/1.png'),
      );
    });

    test('empty and null sources resolve to nothing', () {
      expect(ReaderMediaSource.parse(null), isA<EmptyReaderMediaSource>());
      expect(ReaderMediaSource.parse(''), isA<EmptyReaderMediaSource>());
    });

    test('rejects non-asset, non-http schemes instead of guessing', () {
      expect(
        () => ReaderMediaSource.parse('file:///etc/passwd'),
        throwsArgumentError,
      );
      expect(
        () => ReaderMediaSource.parse('asset://relative.png'),
        throwsArgumentError,
      );
    });

    test('parses a saved-book file URI into a file source', () {
      const raw = 'file:///data/app/offline_books/b1/cdn.test/p1.png';
      final source = ReaderMediaSource.parse(raw);
      expect(source, isA<FileReaderMediaSource>());
      expect(source.rawValue, raw);
    });

    test('rejects a file URI that climbs out of the saved books folder', () {
      expect(
        () =>
            ReaderMediaSource.parse('file:///data/offline_books/../etc/passwd'),
        throwsArgumentError,
      );
    });

    test('rejects an asset path escaping the sample bundle', () {
      expect(
        () => ReaderMediaSource.parse('asset:///../secrets/.env'),
        throwsArgumentError,
      );
    });
  });

  group('imageProviderForReaderSource', () {
    test('asset sources map to AssetImage', () {
      final provider = imageProviderForReaderSource(
        'asset:///assets/onboarding/sample/pages/page-1.png',
      );
      expect(provider, isA<AssetImage>());
    });

    test('network sources map to the shared cache provider', () {
      final provider = imageProviderForReaderSource(
        'https://cdn.example.com/pages/1.png',
        cacheManager: _NoopCacheManager(),
      );
      expect(provider, isA<CachedNetworkImageProvider>());
    });

    test('saved-book file sources map to FileImage', () {
      final provider = imageProviderForReaderSource(
        'file:///data/app/offline_books/b1/cdn.test/p1.png',
      );
      expect(provider, isA<FileImage>());
    });

    // Offline books are native-only; web has no files to read.
    test('readerPageImageProvider decodes saved files from disk', () {
      final provider = readerPageImageProvider(
        'file:///data/app/offline_books/b1/cdn.test/p1.png',
      );
      expect(provider, isA<ResizeImage>());
      expect((provider as ResizeImage).imageProvider, isA<FileImage>());
    }, testOn: 'vm');

    // Black pages on web after swiping back. Run: flutter test --platform chrome
    test('readerPageImageProvider never uses <img>-backed decode on web', () {
      final provider = readerPageImageProvider(
        'https://cdn.example.com/pages/1.png',
      );
      expect(provider, isA<ResizeImage>());
      expect((provider as ResizeImage).imageProvider, isA<NetworkImage>());
    }, testOn: 'browser');

    test('empty sources map to nothing', () {
      expect(imageProviderForReaderSource(null), isNull);
      expect(imageProviderForReaderSource(''), isNull);
    });
  });
}

class _NoopCacheManager implements BaseCacheManager {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
