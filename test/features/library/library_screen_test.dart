import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:loratone/src/data/models.dart';
import 'package:loratone/src/data/analytics_repository.dart';
import 'package:loratone/src/data/providers.dart';
import 'package:loratone/src/features/child/data/child_profile_providers.dart';
import 'package:loratone/src/features/child/domain/child_profile.dart';
import 'package:loratone/src/features/library/library_providers.dart';
import 'package:loratone/src/features/library/library_screen.dart';
import 'package:loratone/src/features/offline/offline_book_store.dart';
import 'package:loratone/src/features/offline/offline_providers.dart';
import 'package:loratone/src/features/reader/data/reading_checkpoint_provider.dart';
import 'package:loratone/src/features/reader/domain/reading_checkpoint.dart';
import 'package:shared_preferences/shared_preferences.dart';

Book _book(String id, String title, {int pages = 10}) =>
    Book(id: id, title: title, pageCount: pages, pages: const []);

ReadingCheckpoint _checkpoint(
  String bookId, {
  int pageIndex = 2,
  bool completed = false,
}) => ReadingCheckpoint(
  bookId: bookId,
  contentRevision: 'r1',
  pageId: 'p$pageIndex',
  pageIndex: pageIndex,
  completed: completed,
  updatedAt: DateTime(2026, 10, 29),
);

// Newest first, like getPublishedBooks.
final _books = [
  _book('c', 'Newest Nap'),
  _book('b', 'Middle Moon'),
  _book('a', 'Oldest Owl'),
];

Future<List<String>> _pump(
  WidgetTester tester, {
  bool failLoad = false,
  bool offline = false,
  List<SavedBookSummary> saved = const [],
  OfflineBookStore? store,
  Map<String, OfflineDownload> downloads = const {},
  ReadingCheckpoint? continuation,
  List<ReadingCheckpoint> shelf = const [],
  DateTime? now,
  bool dated = true,
  List<Book>? books,
}) async {
  SharedPreferences.setMockInitialValues({});
  final clock = now ?? DateTime(2026, 11, 5, 21, 30);
  final launch = dated ? DateTime(2026, 11, 8) : null;
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final opened = <String>[];
  final router = GoRouter(
    initialLocation: '/library',
    routes: [
      GoRoute(path: '/library', builder: (_, __) => const LibraryScreen()),
      GoRoute(
        path: '/reader/:bookId',
        builder: (_, state) {
          opened.add(state.pathParameters['bookId']!);
          return const Scaffold(body: Text('Reader'));
        },
      ),
    ],
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        // Opening a book fires a funnel event; keep Supabase out of the test.
        analyticsRepositoryProvider.overrideWithValue(
          AnalyticsRepository(transport: _NoopAnalyticsTransport()),
        ),
        // Plugin and file IO never complete under fake async.
        offlineBookStoreProvider.overrideWith((ref) async => store),
        connectivityProvider.overrideWith((ref) => const Stream.empty()),
        savedBooksProvider.overrideWith((ref) async => saved),
        offlineDownloadsProvider.overrideWith(
          (ref) => _PresetDownloads(ref, downloads),
        ),
        libraryCatalogProvider.overrideWith(
          (ref) async => failLoad
              ? throw Exception('offline')
              : LibraryCatalog(books ?? _books, offline: offline),
        ),
        readingContinuationProvider.overrideWith((ref) async => continuation),
        libraryShelfProvider.overrideWith((ref) async => shelf),
        libraryClockProvider.overrideWithValue(() => clock),
        comicsLaunchProvider.overrideWithValue(launch),
        activeChildProfileProvider.overrideWithValue(
          const AsyncData(
            ChildProfile(
              id: 'kid',
              displayName: 'Jo',
              ageBand: '6-8',
              isDefault: true,
            ),
          ),
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );

  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return opened;
}

void main() {
  testWidgets('appearance menu saves a manual dark mode', (tester) async {
    await _pump(tester);

    await tester.tap(find.byTooltip('Appearance'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Dark'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final container = ProviderScope.containerOf(
      tester.element(find.byType(LibraryScreen)),
    );
    expect(container.read(themeModeProvider), ThemeMode.dark);
    expect(find.byIcon(CupertinoIcons.moon), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(ThemeModePreference.key), 'dark');
  });

  test('theme mode restores the saved choice', () async {
    SharedPreferences.setMockInitialValues({ThemeModePreference.key: 'light'});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(themeModeProvider), ThemeMode.system);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(themeModeProvider), ThemeMode.light);
  });

  testWidgets('greets the child and features the newest book', (tester) async {
    await _pump(tester);

    expect(find.text('Hi, Jo!'), findsOneWidget);
    // An empty cover still occupies the full tile, including in the carousel.
    final icons = find.byIcon(CupertinoIcons.book);
    expect(icons, findsWidgets);
    final cover = find
        .ancestor(of: icons.first, matching: find.byType(ColoredBox))
        .first;
    expect(tester.getSize(cover).width, greaterThan(90));
    expect(find.text('Start listening'), findsOneWidget);
    expect(find.bySemanticsLabel('Start listening: Newest Nap'), findsOne);
    expect(find.text('New books'), findsOneWidget);
    expect(find.text('All books'), findsOneWidget);
    expect(find.text('Comics are coming'), findsOneWidget);
    expect(find.text('Newest Nap'), findsWidgets);
  });

  testWidgets('hero resumes an unfinished book at its page', (tester) async {
    final opened = await _pump(tester, continuation: _checkpoint('b'));

    expect(find.text('Keep listening'), findsOneWidget);
    expect(find.text('Page 3 of 10'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Keep listening: Middle Moon'));
    await tester.pump();
    await tester.pump();
    expect(opened, ['b']);
  });

  testWidgets('new book tiles fit two-line titles at a large font size', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    // A RenderFlex overflow is reported as an exception and fails the test.
    await _pump(
      tester,
      books: [
        _book('x', "My Day at Granny's House"),
        _book('y', 'The Wizard of Oz and Friends'),
      ],
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('search narrows the books', (tester) async {
    await _pump(tester);

    await tester.tap(find.byTooltip('Search books'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'owl');
    await tester.pump();

    expect(find.text('Oldest Owl'), findsWidgets);
    expect(find.text('Middle Moon'), findsNothing);
    expect(find.text('New books'), findsNothing);
  });

  testWidgets('my shelf lists started books with progress', (tester) async {
    await _pump(
      tester,
      shelf: [
        _checkpoint('a', pageIndex: 4),
        _checkpoint('c', completed: true),
      ],
    );

    await tester.tap(find.text('My shelf'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Page 5 of 10'), findsOneWidget);
    expect(find.text('Finished'), findsOneWidget);
    expect(find.text('Middle Moon'), findsNothing);
  });

  testWidgets('empty shelf explains how to fill it', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('My shelf'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Your shelf is empty'), findsOneWidget);
  });

  testWidgets('comics banner counts down to Nov 8', (tester) async {
    await _pump(tester);

    expect(find.text('Coming Nov 8'), findsOneWidget);
    expect(
      find.bySemanticsLabel('2 days, 2 hours, 30 minutes to go'),
      findsOneWidget,
    );
    expect(find.text('Learn more'), findsOneWidget);
  });

  testWidgets('comics banner drops the countdown after launch', (tester) async {
    await _pump(tester, now: DateTime(2026, 11, 8, 9));

    expect(find.text('Out now'), findsOneWidget);
    expect(find.text('Comics are here'), findsOneWidget);
    expect(find.textContaining('to go'), findsNothing);
    expect(find.text('Learn more'), findsOneWidget);
  });

  testWidgets('comics banner skips the countdown without a date', (
    tester,
  ) async {
    await _pump(tester, dated: false);

    expect(find.text('In the works'), findsOneWidget);
    expect(find.text('Comics are coming'), findsOneWidget);
    expect(find.textContaining('to go'), findsNothing);
    expect(find.text('Learn more'), findsOneWidget);
  });

  testWidgets('offline catalog shows the no-wifi banner and footer', (
    tester,
  ) async {
    await _pump(tester, offline: true);

    expect(find.text('No wifi. Your saved books are ready.'), findsOneWidget);
    expect(find.text('Comics are coming'), findsNothing);
    await tester.scrollUntilVisible(
      find.text("More books when you're back online."),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text("More books when you're back online."), findsOneWidget);
  });

  testWidgets('online catalog shows no banner', (tester) async {
    await _pump(tester);

    expect(find.text('No wifi. Your saved books are ready.'), findsNothing);
  });

  testWidgets('my shelf puts saved books on top, ready offline', (
    tester,
  ) async {
    await _pump(
      tester,
      saved: [(book: _books[1], bytes: 1)],
      shelf: [_checkpoint('a', pageIndex: 4)],
    );

    await tester.tap(find.text('My shelf'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Ready offline'), findsWidgets);
    expect(find.text('Still reading'), findsOneWidget);
    expect(find.text('Middle Moon'), findsOneWidget);
    expect(find.text('Page 5 of 10'), findsOneWidget);
    expect(find.text('Your shelf is empty'), findsNothing);
  });

  testWidgets('covers show save, progress and saved states', (tester) async {
    await _pump(
      tester,
      store: OfflineBookStore(Directory('/nonexistent-offline-test')),
      downloads: const {
        'b': OfflineDownload(OfflineState.saving, 0.4),
        'a': OfflineDownload.saved,
      },
    );

    expect(find.bySemanticsLabel('Save Newest Nap for offline'), findsWidgets);
    expect(
      find.bySemanticsLabel('Saving Middle Moon, 40 percent'),
      findsWidgets,
    );
    await tester.scrollUntilVisible(
      find.bySemanticsLabel('Oldest Owl is saved for offline'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
  });

  testWidgets('covers hide the save chip without file storage', (tester) async {
    await _pump(tester);

    expect(find.bySemanticsLabel('Save Newest Nap for offline'), findsNothing);
  });

  testWidgets('load failure offers a retry', (tester) async {
    await _pump(tester, failLoad: true);

    expect(find.text('Our books could not load'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}

/// Fixed save states; the real seed never finishes under fake async.
class _PresetDownloads extends OfflineDownloadsController {
  _PresetDownloads(super.ref, Map<String, OfflineDownload> preset) {
    state = preset;
  }
}

class _NoopAnalyticsTransport implements AnalyticsTransport {
  @override
  Future<void> send(Map<String, dynamic> body, {String? accessToken}) async {}
}
