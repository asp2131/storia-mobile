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

  Future<void> open(
    WidgetTester tester, {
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
          currentBookProvider(_book.id).overrideWith((ref) async => _book),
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
              bookId: _book.id,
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
  }

  Future<void> settle(WidgetTester tester) async {
    // Reader chrome has its own animations, independent of the page snap.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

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
