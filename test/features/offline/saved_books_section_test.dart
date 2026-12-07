import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loratone/src/data/models.dart';
import 'package:loratone/src/data/providers.dart';
import 'package:loratone/src/features/offline/offline_book_store.dart';
import 'package:loratone/src/features/offline/offline_providers.dart';
import 'package:loratone/src/features/offline/saved_books_section.dart';

Book _book(String id, String title) =>
    Book(id: id, title: title, pageCount: 4, pages: const []);

/// Records calls instead of touching disk or network.
class _RecordingDownloads extends OfflineDownloadsController {
  _RecordingDownloads(super.ref, Map<String, OfflineDownload> preset) {
    state = preset;
  }

  final removed = <String>[];
  final savedAll = <String>[];

  @override
  Future<void> remove(String bookId) async => removed.add(bookId);

  @override
  Future<void> saveAll(Iterable<String> bookIds) async =>
      savedAll.addAll(bookIds);
}

Future<_RecordingDownloads?> _pump(
  WidgetTester tester, {
  OfflineBookStore? store,
  bool offline = false,
}) async {
  _RecordingDownloads? downloads;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        offlineBookStoreProvider.overrideWith((ref) async => store),
        savedBooksProvider.overrideWith(
          (ref) async => [(book: _book('a', 'Rain'), bytes: 48 * 1024 * 1024)],
        ),
        libraryCatalogProvider.overrideWith(
          (ref) async => LibraryCatalog([
            _book('a', 'Rain'),
            _book('b', 'Snow'),
          ], offline: offline),
        ),
        offlineDownloadsProvider.overrideWith(
          (ref) => downloads = _RecordingDownloads(ref, {
            'a': OfflineDownload.saved,
          }),
        ),
      ],
      child: const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: SavedBooksSection())),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return downloads;
}

void main() {
  final store = OfflineBookStore(Directory('/nonexistent-offline-test'));

  testWidgets('lists saved books with sizes and removes one', (tester) async {
    final downloads = await _pump(tester, store: store);

    expect(find.text('Saved books'), findsOneWidget);
    expect(find.text('Ready to read with no wifi · 48 MB'), findsOneWidget);
    expect(find.text('Rain'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove Rain'));
    await tester.pump();

    expect(downloads!.removed, ['a']);
  });

  testWidgets('save all saves the books not saved yet', (tester) async {
    final downloads = await _pump(tester, store: store);

    await tester.tap(find.text('Save all books'));
    await tester.pump();

    expect(downloads!.savedAll, ['b']);
  });

  testWidgets('save all waits for a connection when offline', (tester) async {
    final downloads = await _pump(tester, store: store, offline: true);

    await tester.tap(find.text('Save all books'));
    await tester.pump();

    expect(downloads!.savedAll, isEmpty);
  });

  testWidgets('hidden without file storage', (tester) async {
    await _pump(tester);

    expect(find.text('Saved books'), findsNothing);
  });
}
