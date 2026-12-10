import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:loratone/src/features/auth/presentation/widgets/guest_sign_up_prompt.dart';
import 'package:loratone/src/routing/journey/journey_policy.dart';

void main() {
  late ValueChanged<int> pageChanged;
  late VoidCallback finished;
  late int exits;

  Future<void> pump(WidgetTester tester, {bool enabled = true}) async {
    exits = 0;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => GuestSignUpPrompt(
            enabled: enabled,
            onExit: () => exits++,
            builder: (onPageChanged, onFinished) {
              pageChanged = onPageChanged;
              finished = onFinished;
              return const SizedBox.expand();
            },
          ),
        ),
        GoRoute(
          path: JourneyRoutes.signUp,
          builder: (_, _) => const Text('sign-up screen'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  }

  testWidgets('banner appears two pages in and stays dismissed', (
    tester,
  ) async {
    await pump(tester);
    pageChanged(1);
    await tester.pump();
    expect(find.text('Sign up'), findsNothing);

    pageChanged(2);
    await tester.pump();
    expect(find.text('Sign up'), findsOneWidget);

    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pump();
    pageChanged(3);
    await tester.pump();
    expect(find.text('Sign up'), findsNothing);
  });

  testWidgets('finishing shows the end card; Not now exits', (tester) async {
    await pump(tester);
    finished();
    await tester.pump();
    expect(find.text('Loved this story?'), findsOneWidget);
    expect(exits, 0);
    // Without a Material ancestor, Text gets the yellow-underline error style.
    final body = tester.renderObject<RenderParagraph>(
      find.textContaining('whole Loratone library'),
    );
    expect(body.text.style?.decoration, isNot(TextDecoration.underline));

    await tester.ensureVisible(find.text('Not now'));
    await tester.tap(find.text('Not now'));
    expect(exits, 1);
  });

  testWidgets('Sign up goes to the sign-up route', (tester) async {
    await pump(tester);
    pageChanged(2);
    await tester.pump();
    await tester.tap(find.text('Sign up'));
    await tester.pumpAndSettle();
    expect(find.text('sign-up screen'), findsOneWidget);
  });

  testWidgets('disabled: no banner, finishing exits directly', (tester) async {
    await pump(tester, enabled: false);
    pageChanged(5);
    finished();
    await tester.pump();
    expect(find.text('Sign up'), findsNothing);
    expect(find.text('Loved this story?'), findsNothing);
    expect(exits, 1);
  });
}
