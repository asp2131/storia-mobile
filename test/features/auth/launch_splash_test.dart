import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loratone/src/audio/launch_chime.dart'
    if (dart.library.js_interop) 'package:loratone/src/audio/launch_chime_web.dart';
import 'package:loratone/src/core/widgets/launch_splash.dart';
import 'package:lottie/lottie.dart';

void main() {
  Future<void> frames(WidgetTester tester, int count) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  const destination = SizedBox(key: ValueKey('destination'));

  for (final blocked in [false, true]) {
    testWidgets('cues the sound once after the first frame, blocked=$blocked', (
      tester,
    ) async {
      await tester.runAsync(() => AssetLottie(LaunchSplash.asset).load());
      final first = Completer<void>();
      final sound = _Chime()..blocked = blocked;
      await tester.pumpWidget(
        LaunchSplash(
          app: Future.value(destination),
          firstFrame: first.future,
          chime: sound,
        ),
      );
      await frames(tester, 30);
      expect(sound.asset, LaunchSplash.sound);
      expect(sound.plays, 0);
      first.complete();
      await frames(tester, 10);
      expect(sound.plays, 0);
      await frames(tester, 15);
      expect(sound.plays, 1);
      await frames(tester, 190);
      expect(sound.plays, 1);
      expect(sound.closes, 1);
      expect(find.byWidget(destination), findsOneWidget);
    });
  }

  testWidgets('backgrounding stops the chime without a restart', (
    tester,
  ) async {
    await tester.runAsync(() => AssetLottie(LaunchSplash.asset).load());
    final sound = _Chime();
    await tester.pumpWidget(
      LaunchSplash(app: Future.value(destination), chime: sound),
    );
    await frames(tester, 50);
    expect(sound.plays, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(sound.closes, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await frames(tester, 180);
    expect(sound.plays, 1);
    expect(sound.closes, 1);
  });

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
      expect(logo!.duration, LaunchSplash.playback);
      final start = tester.binding.clock.now();
      await frames(tester, 90);
      await tester.tapAt(const Offset(100, 100));
      expect(taps, 0);
      expect(find.byWidget(destination), findsNothing);
      expect(find.byWidget(destination, skipOffstage: false), findsOneWidget);
      await frames(tester, 68);
      expect(find.byWidget(destination), findsOneWidget);
      expect(find.byType(Lottie), findsOneWidget);
      // A timer holds the still pose without scheduling more animation frames.
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pump(const Duration(milliseconds: 340));
      // With services ready the splash should release input within 3.3s.
      await tester.pumpAndSettle(const Duration(milliseconds: 16));
      expect(
        tester.binding.clock.now().difference(start),
        lessThanOrEqualTo(const Duration(milliseconds: 3300)),
      );
      expect(find.byType(Lottie), findsNothing);
      expect(tagline, findsNothing);
      await tester.tapAt(const Offset(100, 100));
      expect(taps, 1);
    },
  );

  testWidgets('high refresh screens only publish distinct logo frames', (
    tester,
  ) async {
    await tester.runAsync(() => AssetLottie(LaunchSplash.asset).load());
    await tester.pumpWidget(LaunchSplash(app: Future.value(destination)));
    await tester.pump();
    await tester.pump();
    final animation = tester.widget<Lottie>(find.byType(Lottie)).controller!;
    var updates = 0;
    animation.addListener(() => updates++);
    for (var i = 0; i < 300; i++) {
      await tester.pump(const Duration(milliseconds: 8));
    }
    expect(updates, inInclusiveRange(123, 125));
    expect(animation.value, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.byType(Lottie), findsNothing);
  });

  testWidgets('native launch and a stalled frame cannot skip the reveal', (
    tester,
  ) async {
    await tester.runAsync(() => AssetLottie(LaunchSplash.asset).load());
    final first = Completer<void>();
    await tester.pumpWidget(
      LaunchSplash(app: Future.value(destination), firstFrame: first.future),
    );
    await tester.pump();
    await tester.pump();
    double progress() =>
        tester.widget<Lottie>(find.byType(Lottie)).controller!.value;
    await frames(tester, 75);
    expect(progress(), 0);
    first.complete();
    await frames(tester, 40);
    expect(progress(), inExclusiveRange(0, .25));
    final before = progress();
    await tester.pump(const Duration(seconds: 3));
    expect(progress() - before, lessThan(.02));
    await frames(tester, 145);
    await tester.pumpAndSettle(const Duration(milliseconds: 16));
    expect(find.byType(Lottie), findsNothing);
  });

  for (final timeout in [false, true]) {
    testWidgets(
      'holds finished logo until ${timeout ? "timeout" : "library ready"}',
      (tester) async {
        await tester.runAsync(() => AssetLottie(LaunchSplash.asset).load());
        final loading = ValueNotifier(true);
        addTearDown(loading.dispose);
        await tester.pumpWidget(
          LaunchSplash(
            app: Future.value(
              ValueListenableBuilder<bool>(
                valueListenable: loading,
                builder: (_, pending, _) => pending
                    ? const LaunchPending(child: SizedBox())
                    : destination,
              ),
            ),
          ),
        );
        await frames(tester, 210);
        expect(tester.widget<Lottie>(find.byType(Lottie)).controller!.value, 1);
        if (timeout) {
          await tester.pump(const Duration(seconds: 2));
        } else {
          loading.value = false;
        }
        await tester.pumpAndSettle(const Duration(milliseconds: 16));
        expect(find.byType(Lottie), findsNothing);
      },
    );
  }

  testWidgets('holds the final pose while the app is still loading', (
    tester,
  ) async {
    await tester.runAsync(() => AssetLottie(LaunchSplash.asset).load());
    final app = Completer<Widget>();
    await tester.pumpWidget(LaunchSplash(app: app.future));
    await frames(tester, 185);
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

class _Chime implements LaunchChime {
  String? asset;
  bool blocked = false;
  int plays = 0;
  int closes = 0;

  @override
  Future<void> prepare(String path) async {
    asset = path;
  }

  @override
  Future<void> play() async {
    plays++;
    if (blocked) throw StateError('Autoplay blocked');
  }

  @override
  Future<void> dispose() async {
    closes++;
  }
}
