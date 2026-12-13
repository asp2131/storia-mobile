# Loratone Aqua design guide

The intro, parent challenge, account and library use the Crayon Box colors from the Loratone landing page. Shared surfaces and actions live in [aqua.dart](../lib/src/core/widgets/aqua.dart). The reader retains its reading typography and controls.

## Identity

Use `CoralHead` with the transparent [head artwork](../assets/images/coral_head.webp). On the 366-point intro canvas the visible head spans about 47 points, with an 8–10 point optical gap before the Inter Bold wordmark. Keep the yellow stroke below the letters and the small clockwise cat face at the right. Only the wordmark has fixed text scaling. The library header uses the head alone.

The [launcher master](../assets/icon/icon.png) centers the coral artwork on opaque paper. Regenerate iOS and Android icons with `dart run flutter_launcher_icons -f pubspec.yaml`. Android uses the resource name `launcher_icon`.

## Color roles

Use [LoratoneEntryColors](../lib/src/core/theme/loratone_entry_colors.dart) for surfaces, controls and type. Library-specific aliases live in [LoratoneLibraryColors](../lib/src/core/theme/loratone_library_colors.dart).

| Role | Token | Value | Use |
| --- | --- | --- | --- |
| Ink | ink | #161A2E | Headings and body. Secondary text uses 72% opacity. |
| Paper | paper | #F7F8FC | Pinstripes and neutral surfaces |
| Primary | blue / bluePressed | #3451E0 / #2439B0 | Glossy actions, links and selected tabs |
| Coral | coral | #E8432F | Preview, mail and decorative marks |
| Sun | sun / butter | #FFC83D / #FFF1C7 | Underline, tape and word highlighting |
| Mint | mint / deepMint | #1FA88A / #0F7A63 | Parent shield, progress and cat face |
| Tints | foam / blush / lilac / sky | #D4F4EA / #FFE0D9 / #EBE3FF / #DFE7FF | Account background, featured book and fallback covers |

## Type and controls

Use bundled Inter Regular and Bold through `aquaText`. Intro headings use 34 points, window headings 28, section titles 22, action labels 17, prose 15–16 and supporting labels 12–14. Keep regular copy at 1.3–1.45 line height. Let long labels wrap at large text sizes.

Use `AquaPaper` for four-point pinstripes and its dotted variant under the collage. `AquaWindow` caps content at 420 points and keeps the title centered. Use a back chevron for navigation and a close icon for previews. Leave the header clear of decorative dots. `AquaButton` gives primary actions blue gloss and secondary actions silver gloss with a minimum height of 48 points. Use Cupertino symbols with text or semantic labels. Active tabs use both a filled symbol and blue ink.

## Screen behavior

- **Intro.** Scale the six-piece collage as one composition, up to 480 points wide. Open artwork in a zoomable window. The audio player switches to the book illustration and synchronized words during playback. Keep Try a story available on preview failure.
- **Parent check.** Dim and blur the previous screen. Show the real randomized challenge, countdown and lockout. Cancel or back must never authorize entry. Allow scrolling above the keyboard.
- **Account.** Use a mint-to-lilac background and a coral envelope. Keep platform sign-in, email codes, legal links, retry and back within the window.
- **Library.** Use a blush-to-butter featured card, 3:4 covers, a horizontal new-books shelf and a wrapping catalog. Leave the offline control independently tappable. The bottom tabs stay outside the scroll view.

## Review

Check a 320-point phone, a 390-point phone and a tablet. Verify the six previews, gate pass and cancellation, keyboard access, text scaling, email retry, shelf switching, saved status and fallback covers. Run `flutter analyze` and `flutter test` before handoff.
