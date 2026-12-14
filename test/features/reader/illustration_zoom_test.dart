import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loratone/src/features/reader/illustration_zoom.dart';

void main() {
  final page = find.byKey(const Key('page'));
  late Rect initial;
  late int taps;
  Future<void> open(WidgetTester tester) async {
    taps = 0;
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: PageView(
          scrollDirection: Axis.vertical,
          children: [
            IllustrationZoom(
              active: true,
              child: ColoredBox(
                key: const Key('page'),
                color: Colors.blue,
                child: Center(
                  child: GestureDetector(
                    onTap: () => taps++,
                    child: const Text('word'),
                  ),
                ),
              ),
            ),
            const Center(child: Text('next')),
          ],
        ),
      ),
    );
    initial = tester.getRect(page);
  }

  Future<void> twice(
    WidgetTester tester,
    Offset point, {
    PointerDeviceKind kind = PointerDeviceKind.touch,
  }) async {
    for (var i = 0; i < 2; i++) {
      await tester.tapAt(point, kind: kind);
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets(
    'portrait art stays centered in a wide strip until it overflows',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final controller = PageController(viewportFraction: .9);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: IllustrationZoom(
            active: true,
            strip: controller,
            imageAspectRatio: () => .6,
            child: PageView(
              controller: controller,
              scrollDirection: Axis.vertical,
              padEnds: false,
              children: const [SizedBox(key: Key('page'))],
            ),
          ),
        ),
      );
      await twice(tester, const Offset(850, 300));
      expect(tester.getCenter(page).dx, 600);
      expect(tester.getSize(page).width, 1200);
      expect(tester.getRect(page).width, 2400);
    },
  );

  testWidgets('double tap zooms, drag pans, reset restores page swipes', (
    tester,
  ) async {
    await open(tester);
    await twice(tester, initial.center);
    expect(tester.getRect(page).width, initial.width * 2);
    await tester.drag(page, const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(tester.getRect(page).center.dy, lessThan(initial.center.dy));
    expect(tester.getTopLeft(find.byType(IllustrationZoom)), Offset.zero);
    await tester.tap(find.text('word'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(taps, 1);
    await twice(tester, initial.center);
    expect(tester.getRect(page), initial);
    await tester.drag(page, const Offset(0, -450));
    await tester.pumpAndSettle();
    expect(find.text('next').hitTestable(), findsOneWidget);
  });

  testWidgets('vertical pinch takes priority over page turns', (tester) async {
    await open(tester);
    final center = initial.center;
    final a = await tester.startGesture(center - const Offset(0, 40));
    final b = await tester.startGesture(center + const Offset(0, 40));
    for (final dy in [90.0, 120.0]) {
      await a.moveTo(center - Offset(0, dy));
      await b.moveTo(center + Offset(0, dy));
      await tester.pump();
    }
    expect(tester.getRect(page).width, initial.width * 3);
    await a.moveTo(center - const Offset(0, 30));
    await b.moveTo(center + const Offset(0, 30));
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(tester.getRect(page), initial);
  });

  testWidgets(
    'mouse double click, trackpad scale, Ctrl-wheel and plain wheel',
    (tester) async {
      await open(tester);
      final point = initial.center / 2;
      await twice(tester, point, kind: PointerDeviceKind.mouse);
      expect(tester.getRect(page).topLeft, -point);
      await tester.sendEventToBinding(
        PointerScaleEvent(position: point, scale: 1.5),
      );
      await tester.pump();
      expect(tester.getRect(page).width, initial.width * 3);
      Future<void> wheel(double dy) async {
        await tester.sendEventToBinding(
          PointerScrollEvent(position: point, scrollDelta: Offset(0, dy)),
        );
        await tester.pumpAndSettle();
      }

      await wheel(80);
      expect(tester.getTopLeft(page).dy, -point.dy * 2 - 80);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await wheel(-500);
      expect(tester.getRect(page).width, initial.width * 5);
      await wheel(500);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(tester.getRect(page), initial);
      await wheel(450);
      expect(find.text('next').hitTestable(), findsOneWidget);
    },
  );
}
