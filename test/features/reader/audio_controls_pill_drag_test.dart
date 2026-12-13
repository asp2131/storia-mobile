import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gooey/gooey.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:loratone/src/features/reader/reader_screen.dart';

Future<void> _noop() async {}

Widget _harness() {
  return MaterialApp(
    home: Scaffold(
      body: Stack(
        children: [
          // Sibling that fills the screen — represents the PageView area
          // that the original bug routed taps to when the pill missed hits.
          const Positioned.fill(child: ColoredBox(color: Color(0xFF111111))),
          AudioControlsPill(
            hasNarration: true,
            hasSoundscape: true,
            isNarrationPlaying: false,
            isSoundscapePlaying: false,
            isPracticeActive: false,
            isListening: false,
            isVisible: true,
            showGrip: true,
            onToggleNarration: _noop,
            onToggleSoundscape: _noop,
            onTogglePractice: _noop,
          ),
        ],
      ),
    ),
  );
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Open audio controls'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('idle pill does not mount a gooey wobble overlay', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    expect(find.byType(GooeyZone), findsNothing);
  });

  testWidgets(
    'dragging the pill mounts a gooey wobble overlay while in motion',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_harness());
      await tester.pumpAndSettle();

      await _open(tester);
      final pillFinder = find.byKey(const ValueKey('reader-dial'));
      final pillCenter = tester.getCenter(pillFinder);

      final gesture = await tester.startGesture(pillCenter);
      // Allow the pointer down to register, then move clearly past the
      // pan-slop threshold so onPanStart fires before we assert.
      await tester.pump(const Duration(milliseconds: 16));
      await gesture.moveBy(const Offset(0, -50));
      await tester.pump();
      await gesture.moveBy(const Offset(0, -30));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));

      // During an active drag the gooey wobble overlay should be mounted.
      expect(find.byType(GooeyZone), findsAtLeastNWidgets(1));
      expect(find.byType(GooeyBlob), findsAtLeastNWidgets(2));

      // Regression: the trail blob must protrude beyond the pill radius.
      // Otherwise the gooey overlay is mounted but completely hidden under
      // the opaque pill body.
      final trailBox = tester.widget<SizedBox>(
        find.byKey(const ValueKey('audio-controls-gooey-trail')),
      );
      final trailTransform = tester.widget<Transform>(
        find
            .ancestor(
              of: find.byKey(const ValueKey('audio-controls-gooey-trail')),
              matching: find.byType(Transform),
            )
            .first,
      );
      final matrix = trailTransform.transform.storage;
      final trailOffset = Offset(matrix[12], matrix[13]);
      final trailProtrusion = trailOffset.distance + (trailBox.width! / 2);
      expect(trailProtrusion, greaterThan(68.0));

      await gesture.up();
      await tester.pumpAndSettle();

      // After release the overlay unmounts.
      expect(find.byType(GooeyZone), findsNothing);
    },
  );

  testWidgets('pie can be dragged consecutively from its current position', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();

    await _open(tester);
    final pillFinder = find.byKey(const ValueKey('reader-dial'));

    final initialCenter = tester.getCenter(pillFinder);

    // Drag 1: move pill up-left by (-150, -200).
    await tester.timedDragFrom(
      initialCenter,
      const Offset(-150, -200),
      const Duration(milliseconds: 200),
    );
    await tester.pumpAndSettle();

    final centerAfterDrag1 = tester.getCenter(pillFinder);
    expect(
      centerAfterDrag1,
      isNot(equals(initialCenter)),
      reason: 'Drag 1 should move the pill',
    );

    // Drag 2: from new pill center, move right by (250, 100).
    await tester.timedDragFrom(
      centerAfterDrag1,
      const Offset(250, 100),
      const Duration(milliseconds: 200),
    );
    await tester.pumpAndSettle();

    final centerAfterDrag2 = tester.getCenter(pillFinder);
    expect(
      centerAfterDrag2,
      isNot(equals(centerAfterDrag1)),
      reason: 'Drag 2 should move the pill from its new position',
    );
  });

  testWidgets('tab fades, docks on either edge and remembers the drop height', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    final tab = find.bySemanticsLabel('Open audio controls');
    final initial = tester.getRect(tab);
    expect(initial.right, 390);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    final fade = find.byType(AnimatedOpacity);
    expect(tester.widget<AnimatedOpacity>(fade).opacity, .55);

    await tester.timedDrag(
      tab,
      const Offset(-270, -300),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();
    final dropped = tester.getRect(tab);
    expect(dropped.left, 0);
    expect(dropped.top, closeTo(initial.top - 300, 1));
    await _open(tester);
    await tester.tap(find.byTooltip('Hide audio controls'));
    await tester.pumpAndSettle();
    expect(tester.getRect(tab), dropped);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_harness());
    await tester.pumpAndSettle();
    expect(tester.getRect(tab), dropped);
    await tester.drag(tab, const Offset(260, -500));
    await tester.pumpAndSettle();
    expect(tester.getRect(tab).right, 390);
    await _open(tester);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('reader-dial'))).dy,
      greaterThanOrEqualTo(56),
    );
  });
}
