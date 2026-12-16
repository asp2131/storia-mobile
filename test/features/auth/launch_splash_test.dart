import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loratone/src/core/widgets/launch_splash.dart';
import 'package:lottie/lottie.dart';

void main() {
  const destination = SizedBox(key: ValueKey('destination'));

  testWidgets(
    'plays the bundled logo once and blocks taps until the fade ends',
    (tester) async {
      final logo = await tester.runAsync(
        () => AssetLottie(LaunchSplash.asset).load(),
      );
      var taps = 0;
      await tester.pumpWidget(
        LaunchSplash(
          app: Future.value(
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: destination,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byType(Lottie), findsOneWidget);
      final tagline = find.text('Books that sound amazing');
      expect(
        tester.widget<Text>(tagline).style!.color,
        const Color(0xff000000),
      );
      expect(
        tester.getTopLeft(tagline).dy,
        greaterThan(tester.getBottomLeft(find.byType(Lottie)).dy),
      );
      await tester.pump(logo!.duration ~/ 2);
      await tester.tapAt(const Offset(100, 100));
      expect(taps, 0);
      await tester.pumpAndSettle();
      expect(find.byType(Lottie), findsNothing);
      expect(tagline, findsNothing);
      await tester.tapAt(const Offset(100, 100));
      expect(taps, 1);
    },
  );

  testWidgets('holds the final pose while the app is still loading', (
    tester,
  ) async {
    await tester.runAsync(() => AssetLottie(LaunchSplash.asset).load());
    final app = Completer<Widget>();
    await tester.pumpWidget(LaunchSplash(app: app.future));
    await tester.pumpAndSettle();
    expect(tester.widget<Lottie>(find.byType(Lottie)).controller!.value, 1);
    app.complete(destination);
    await tester.pumpAndSettle();
    expect(find.byType(Lottie), findsNothing);
    expect(find.byWidget(destination), findsOneWidget);
  });

  testWidgets('reduced motion reveals a ready destination immediately', (
    tester,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: LaunchSplash(app: Future.value(destination)),
      ),
    );
    await tester.pump();
    expect(find.byWidget(destination), findsOneWidget);
    expect(find.byType(AnimatedOpacity), findsNothing);
  });
}
