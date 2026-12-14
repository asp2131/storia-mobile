import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loratone/src/data/models.dart';
import 'package:loratone/src/data/providers.dart';
import 'package:loratone/src/features/reader/application/reader_experience_controller.dart';
import 'package:loratone/src/features/reader/application/reader_experience_effects.dart';
import 'package:loratone/src/features/reader/domain/reader_capabilities.dart';
import 'package:loratone/src/features/reader/liquid_page_clipper.dart';
import 'package:loratone/src/features/reader/page_renderer.dart';
import 'package:loratone/src/features/reader/reader_screen.dart';
import 'package:loratone/src/features/reader/runtime/providers/reader_capabilities_provider.dart';
import 'package:loratone/src/features/reader/runtime/providers/reader_session_provider.dart';
import 'package:loratone/src/features/reader/runtime/reader_session.dart';
import 'package:loratone/src/features/reader/swipe_up_hint.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'application/reader_experience_fakes.dart';

const _book = Book(
  id: 'preview',
  title: 'The Last Light',
  pageCount: 3,
  pages: [
    PageData(id: 'a', pageNumber: 1),
    PageData(id: 'b', pageNumber: 2),
    PageData(id: 'c', pageNumber: 3),
  ],
);

void main() {
  final pages = find.byType(PageView);
  final wave = find.byWidgetPredicate(
    (widget) => widget is ClipPath && widget.clipper is LiquidPageClipper,
  );

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<FakeReaderSession> open(
    WidgetTester tester, {
    Book book = _book,
    bool reduceMotion = false,
    VoidCallback? onFinished,
  }) async {
    await tester.binding.setSurfaceSize(const Size(360, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final session = FakeReaderSession();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          readerCapabilitiesProvider.overrideWithValue(
            const ReaderCapabilities(access: ReaderAccess.guest),
          ),
          currentBookProvider(book.id).overrideWith((ref) async => book),
          readerSessionProvider.overrideWithValue(session),
          readerExperienceEffectsProvider.overrideWithValue(
            const NoopReaderExperienceEffects(),
          ),
        ],
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(360, 720),
              disableAnimations: reduceMotion,
            ),
            child: ReaderScreen(
              bookId: book.id,
              onPageChanged: (page) => session.emitState(
                const ReaderViewState.initial().copyWith(
                  activePageIndex: page,
                  isReady: true,
                ),
              ),
              onFinished: onFinished,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    return session;
  }

  Future<void> settle(WidgetTester tester) async {
    // Reader chrome has its own animations, independent of the page snap.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('prepares page two after the opening picture resolves', (
    tester,
  ) async {
    await open(
      tester,
      book: const Book(
        id: 'illustrated',
        title: 'The Last Light',
        pageCount: 2,
        pages: [
          PageData(
            id: 'a',
            pageNumber: 1,
            imageUrl: 'https://example.test/cover.png',
          ),
          PageData(id: 'b', pageNumber: 2),
        ],
      ),
    );
    final renderers = find.byType(PageRenderer, skipOffstage: false);
    expect(renderers, findsOneWidget);
    tester.widget<PageRenderer>(renderers).onImageResolved!();
    await tester.pump();
    expect(renderers, findsNWidgets(2));
  });

  testWidgets('reduced motion keeps the swipe guide visible and still', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SwipeUpHint(),
        ),
      ),
    );

    final finger = find.byIcon(Icons.pan_tool_alt);
    final guide = find.byType(CustomPaint);
    expect(tester.getRect(guide).top, lessThan(tester.getRect(finger).top));
    final start = tester.getCenter(finger);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getCenter(finger), start);
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 1);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('swipe hint waits for narration completion, ignoring pauses', (
    tester,
  ) async {
    final session = await open(tester);
    final ready = const ReaderViewState.initial().copyWith(isReady: true);
    session.emitState(ready.copyWith(isNarrationPlaying: true));
    await tester.pump();
    session.emitState(ready);
    await tester.pump();
    expect(find.byType(SwipeUpHint), findsNothing);
    session.emitState(ready.copyWith(narrationCompleted: true));
    await tester.pump(); // Deliver the asynchronous session event.
    await tester.pump(); // Render the updated reader.
    expect(find.byType(SwipeUpHint), findsOneWidget);
  });

  testWidgets('an early swipe suppresses both hint triggers', (tester) async {
    final session = await open(tester);
    final drag = await tester.startGesture(const Offset(180, 500));
    await drag.moveBy(const Offset(0, -40));
    await drag.cancel();
    await settle(tester);
    session.emitState(
      const ReaderViewState.initial().copyWith(
        isReady: true,
        narrationCompleted: true,
      ),
    );
    await tester.pump(const Duration(seconds: 21));
    expect(find.byType(SwipeUpHint), findsNothing);
  });

  testWidgets('swipe-up hand appears after 20 seconds until the first drag', (
    tester,
  ) async {
    await open(tester);
    expect(find.byType(SwipeUpHint), findsNothing);
    await tester.pump(const Duration(seconds: 19));
    expect(find.byType(SwipeUpHint), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(SwipeUpHint), findsOneWidget);

    final drag = await tester.startGesture(const Offset(180, 500));
    await drag.moveBy(const Offset(0, -40));
    await tester.pump();
    expect(find.byType(SwipeUpHint), findsNothing);

    // Coming back to the first page does not replay it.
    await drag.moveBy(const Offset(0, 40));
    await drag.up();
    await settle(tester);
    expect(find.byType(SwipeUpHint), findsNothing);
  });

  testWidgets('toolbar jumps to the chosen page', (tester) async {
    await open(tester);
    await tester.tap(find.text('The Last Light'));
    await settle(tester);
    await tester.tap(find.text('2'));
    await settle(tester);
    expect(find.text('Page 2 of 3'), findsOneWidget);
    expect(tester.widget<PageView>(pages).controller!.page, 1);
  });

  testWidgets('one curved edge follows the finger over two stationary pages', (
    tester,
  ) async {
    await open(tester);
    expect(tester.widget<PageView>(pages).scrollDirection, Axis.vertical);
    if (kIsWeb) {
      await tester.tap(find.byTooltip('Reader settings'));
      await settle(tester);
      await tester.tap(find.text('Liquid page turns'));
      await tester.tapAt(const Offset(40, 100));
      await settle(tester);
    }
    final drag = await tester.startGesture(const Offset(80, 590));
    await drag.moveBy(const Offset(0, -40));
    await drag.moveBy(const Offset(10, -190));
    await tester.pump();
    expect(wave, findsOneWidget);
    final clipper = tester.widget<ClipPath>(wave).clipper as LiquidPageClipper;
    expect(clipper.touch?.dx, 90);
    final path = clipper.getClip(const Size(360, 720));
    expect(path.contains(const Offset(90, 520)), isTrue);
    expect(path.contains(const Offset(340, 520)), isFalse);
    final art = find.byType(PageRenderer);
    expect(art, findsNWidgets(2));
    expect(tester.getRect(art.first), tester.getRect(art.last));

    await drag.moveBy(const Offset(0, 180));
    await drag.up();
    await settle(tester);
    expect(wave, findsNothing);
    expect(find.text('Page 1 of 3'), findsOneWidget);
  });

  testWidgets('changing direction keeps the page and persists across readers', (
    tester,
  ) async {
    var finishes = 0;
    await open(tester, onFinished: () => finishes++);
    await tester.fling(pages, const Offset(0, -460), 1400);
    await settle(tester);
    expect(find.text('Page 2 of 3'), findsOneWidget);
    await tester.tap(find.byTooltip('Reader settings'));
    await settle(tester);
    expect(find.text('Swipe direction'), findsOneWidget);
    if (kIsWeb) await tester.tap(find.text('Liquid page turns'));
    await tester.tap(find.text('Horizontal'));
    await tester.pump();
    await tester.tapAt(const Offset(40, 100));
    await settle(tester);
    expect(tester.widget<PageView>(pages).scrollDirection, Axis.horizontal);
    expect(tester.widget<PageView>(pages).controller!.page, 1);
    expect(find.text('Page 2 of 3'), findsOneWidget);
    await tester.fling(pages, const Offset(0, -360), 1200);
    await settle(tester);
    expect(find.text('Page 2 of 3'), findsOneWidget);

    final drag = await tester.startGesture(const Offset(30, 310));
    await drag.moveBy(const Offset(30, 0));
    await drag.moveBy(const Offset(210, 0));
    await tester.pump();
    final clipper = tester.widget<ClipPath>(wave).clipper as LiquidPageClipper;
    expect(clipper.direction, AxisDirection.right);
    expect(clipper.turningBack, isTrue);
    expect(clipper.touch?.dy, 310);
    await drag.up();
    await settle(tester);
    expect(find.text('Page 1 of 3'), findsOneWidget);
    for (var i = 0; i < 2; i++) {
      await tester.fling(pages, const Offset(-240, 0), 1000);
      await settle(tester);
    }
    expect(find.text('Page 3 of 3'), findsOneWidget);
    expect(finishes, 0);
    await tester.drag(pages, const Offset(-240, 0));
    await tester.pump();
    expect(finishes, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    await open(tester);
    expect(tester.widget<PageView>(pages).scrollDirection, Axis.horizontal);
    expect(find.text('Page 1 of 3'), findsOneWidget);
  });

  testWidgets('liquid turns can be disabled independently and stay off', (
    tester,
  ) async {
    await open(tester);
    final liquid = find.byType(LiquidPageTransition);
    expect(liquid, kIsWeb ? findsNothing : findsWidgets);
    await tester.tap(find.byTooltip('Reader settings'));
    await settle(tester);
    final toggle = find.text('Liquid page turns');
    if (kIsWeb) {
      await tester.tap(toggle);
      await settle(tester);
    }
    await tester.tap(toggle);
    await settle(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await open(tester);
    expect(liquid, findsNothing);
    await tester.fling(pages, const Offset(0, -450), 1400);
    await settle(tester);
    expect(find.text('Page 2 of 3'), findsOneWidget);
  });

  testWidgets('reduced motion retains ordinary page swipes', (tester) async {
    await open(tester, reduceMotion: true);
    final drag = await tester.startGesture(const Offset(80, 535));
    await drag.moveBy(const Offset(0, -40));
    await drag.moveBy(const Offset(0, -420));
    await tester.pump();
    expect(wave, findsNothing);
    final art = find.byType(PageRenderer);
    expect(tester.getTopLeft(art.first).dy, lessThan(0));
    await drag.up();
    await settle(tester);
    expect(find.text('Page 2 of 3'), findsOneWidget);
  });
}
