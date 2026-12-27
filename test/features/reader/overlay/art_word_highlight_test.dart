import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loratone/src/data/models.dart';
import 'package:loratone/src/features/reader/overlay/overlay_layout_engine.dart';
import 'package:loratone/src/features/reader/overlay/overlay_text_layer.dart';
import 'package:loratone/src/features/reader/overlay/text_overlay_utils.dart';

/// Shape saved by Studio (storia/src/lib/read-bubble.ts).
Map<String, dynamic> _json({String text = 'Scan with', num rotation = 0}) => {
  'version': 1,
  'elements': [
    {
      'id': 'a',
      'text': text,
      'x': 10,
      'y': 10,
      'width': 60,
      'fontFamily': 'Inter',
      'fontSize': 5,
      'fontWeight': 400,
      'color': '#00000000',
      'textAlign': 'center',
      'rotation': rotation,
      'artWords': [
        {'x': 10, 'y': 10, 'width': 20, 'height': 10},
        {'x': 50, 'y': 10, 'width': 20, 'height': 10},
      ],
    },
  ],
};

Future<void> _pump(
  WidgetTester tester, {
  int active = -1,
  String text = 'Scan with',
  num rotation = 0,
  void Function(String, int)? onTap,
}) async {
  final frame = const OverlayLayoutEngineImpl().build(
    overlay: TextOverlayConfig.fromJson(_json(text: text, rotation: rotation)),
    imageSize: const Size(200, 200),
    activeWordIndex: active,
    spokenWordIndices: const {},
    isActive: true,
  );
  await tester.pumpWidget(
    MaterialApp(
      home: Center(
        child: RepaintBoundary(
          key: const ValueKey('page'),
          child: SizedBox(
            width: 200,
            height: 200,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // White paper with a black "letter" inside each word's box.
                const RepaintBoundary(child: CustomPaint(painter: _FakeArt())),
                OverlayTextLayer(frame: frame, onWordTap: onTap),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _FakeArt extends CustomPainter {
  const _FakeArt();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final ink = Paint()..color = Colors.black;
    canvas.drawRect(const Rect.fromLTWH(30, 25, 10, 10), ink);
    canvas.drawRect(const Rect.fromLTWH(110, 25, 10, 10), ink);
  }

  @override
  bool shouldRepaint(_FakeArt oldDelegate) => false;
}

Future<Color Function(int, int)> _pixels(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('page')),
  );
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage();
    return image.toByteData(format: ui.ImageByteFormat.rawRgba);
  });
  return (x, y) {
    final i = (y * 200 + x) * 4;
    return Color.fromARGB(
      bytes!.getUint8(i + 3),
      bytes.getUint8(i),
      bytes.getUint8(i + 1),
      bytes.getUint8(i + 2),
    );
  };
}

void main() {
  setUp(() => debugUseSystemFontsForOverlay = true);
  tearDown(() => debugUseSystemFontsForOverlay = false);

  testWidgets('marks only the narrated word and keeps its ink black', (
    tester,
  ) async {
    await _pump(tester, active: 1);
    final at = await _pixels(tester);
    expect(at(130, 25), const Color(0xFFD4EDBC), reason: 'paper is marked');
    expect(at(115, 30), Colors.black, reason: 'ink stays readable');
    expect(at(50, 25), Colors.white, reason: 'other word untouched');
    expect(at(90, 25), Colors.white, reason: 'gap between words untouched');
  });

  testWidgets('draws no text over the picture', (tester) async {
    await _pump(tester, onTap: (_, _) {});
    expect(find.text('Scan'), findsNothing);
    final at = await _pixels(tester);
    expect(at(50, 25), Colors.white);
  });

  testWidgets('tapping a drawn word reports it, tapping beside it does not', (
    tester,
  ) async {
    final taps = <(String, int)>[];
    await _pump(tester, onTap: (word, index) => taps.add((word, index)));
    final origin = tester.getTopLeft(find.byKey(const ValueKey('page')));
    await tester.tapAt(origin + const Offset(120, 30));
    await tester.tapAt(origin + const Offset(80, 30));
    await tester.pump(const Duration(milliseconds: 500));
    expect(taps, [('with', 1)]);
  });

  testWidgets('tilts the marker around the top-left corner of the word', (
    tester,
  ) async {
    await _pump(tester, active: 0, rotation: 90);
    final at = await _pixels(tester);
    // 40x20 at (20, 20) turned 90 degrees covers x 0-20, y 20-60.
    expect(at(10, 50), const Color(0xFFD4EDBC));
    expect(at(50, 25), Colors.white);
  });

  testWidgets('a word added after reading the picture has no marker', (
    tester,
  ) async {
    await _pump(tester, active: 2, text: 'Scan with eyes');
    expect(tester.takeException(), isNull);
    final at = await _pixels(tester);
    expect(at(130, 25), Colors.white);
  });

  test('ordinary text boxes have no drawn words', () {
    final json = _json();
    ((json['elements'] as List).first as Map).remove('artWords');
    expect(TextOverlayConfig.fromJson(json).elements.single.artWords, isNull);
  });
}
