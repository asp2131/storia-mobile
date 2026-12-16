import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:loratone/src/core/widgets/aqua.dart';
import 'package:loratone/src/core/widgets/parental_gate.dart';
import 'package:loratone/src/data/models.dart';
import 'package:loratone/src/data/providers.dart';
import 'package:loratone/src/features/auth/data/intro_books_provider.dart';
import 'package:loratone/src/features/auth/presentation/account_screen.dart';
import 'package:loratone/src/features/auth/presentation/intro_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const book = Book(
  id: '68',
  title: 'Hat Trickster',
  pageCount: 1,
  pages: [
    PageData(
      id: 'one',
      pageNumber: 1,
      imageUrl: 'page.jpg',
      narrationUrl: 'page.mp3',
      narrationTimestamps: [WordTimestamp(word: 'Hello', start: 0, end: 1)],
    ),
  ],
);

Future<void> pumpIntro(WidgetTester tester, Size size) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/intro',
    routes: [
      GoRoute(path: '/intro', builder: (_, _) => const IntroScreen()),
      GoRoute(path: '/sign-in', builder: (_, _) => const AccountScreen()),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        introBooksProvider.overrideWith((_) async => [book]),
        currentBookProvider(book.id).overrideWith((_) async => book),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('artwork opens and closes on a compact phone', (tester) async {
    await pumpIntro(tester, const Size(320, 568));
    expect(find.byType(CoralHead), findsOneWidget);
    expect(find.text('Tap play to hear it'), findsOneWidget);
    final cloud = find.bySemanticsLabel('Preview Reading on a cloud');
    final thumbnail = tester.widget<Image>(
      find.descendant(of: cloud, matching: find.byType(Image)),
    );
    expect(thumbnail.image, isA<ResizeImage>());
    await tester.tap(cloud);
    await tester.pumpAndSettle();
    expect(find.text('Preview'), findsOneWidget);
    final fullSize = tester.widget<Image>(
      find.descendant(
        of: find.byType(InteractiveViewer),
        matching: find.byType(Image),
      ),
    );
    expect(fullSize.image, const AssetImage('assets/images/intro/cloud.png'));
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Preview'), findsNothing);
    await tester.ensureVisible(find.text('Try a story'));
    expect(find.text('Try a story').hitTestable(), findsOneWidget);
  });
  testWidgets(
    'tablet artwork stays bounded and the gate can scroll above a keyboard',
    (tester) async {
      await pumpIntro(tester, const Size(1024, 1024));
      final art = find.bySemanticsLabel('Preview Reading on a cloud');
      expect(tester.getRect(art).right, lessThan(760));
      final signIn = find
          .textContaining('Have an account?', findRichText: true)
          .first;
      await tester.tap(signIn);
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(320, 568);
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Cancel'));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountScreen), findsNothing);
      expect(find.byType(GateChallengeCard), findsNothing);
    },
  );

  testWidgets('sign in opens the account only after the puzzle passes', (
    tester,
  ) async {
    await pumpIntro(tester, const Size(390, 844));
    final signIn = find.textContaining('Have an account?', findRichText: true);

    await tester.tap(signIn.first);
    await tester.pumpAndSettle();
    final gate = tester.widget<GateChallengeCard>(
      find.byType(GateChallengeCard),
    );
    final state = gate.controller.value as GateChallenging;
    await tester.enterText(find.byType(TextField), state.answer.toString());
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountScreen), findsOneWidget);
    expect(find.text('Email me a code'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(IntroScreen), findsOneWidget);
  });
}
