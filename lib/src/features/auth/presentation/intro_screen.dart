import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/loratone_entry_colors.dart';
import '../../../core/theme/storia_spacing.dart';
import '../../../core/widgets/aqua.dart';
import '../../../core/widgets/parental_gate.dart';
import '../../../routing/journey/journey_actions.dart';
import '../../onboarding/data/entry_flow_provider.dart';
import '../../onboarding/domain/entry_flow_state.dart';
import '../data/intro_books_provider.dart';
import 'widgets/intro_collage.dart';
import 'widgets/intro_story_preview.dart';

class IntroScreen extends ConsumerStatefulWidget {
  const IntroScreen({super.key});
  @override
  ConsumerState<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends ConsumerState<IntroScreen> {
  final _previewKey = GlobalKey<IntroStoryPreviewState>();

  Future<void> _signIn() async {
    await _previewKey.currentState?.stop();
    if (!mounted) return;
    final entry = ref.read(entryFlowNotifierProvider);
    await entry.ready;
    if (!mounted) return;
    entry.beginParentEntry(EntryAuthIntent.signIn);
    final passed = await ParentalGate.verify(context);
    if (!mounted) return;
    if (!passed) {
      entry.endAuthRoundTrip(cancelled: true);
      return;
    }
    if (entry.authorizeParentAfterPassedGate()) {
      enterAuth(context, AuthEntry.signIn);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(introBooksProvider);
    final book = catalog.valueOrNull?.firstOrNull;
    return Scaffold(
      backgroundColor: LoratoneEntryColors.paper,
      body: AquaPaper(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, bounds) {
              final width = bounds.maxWidth.clamp(0.0, 480.0);
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: bounds.maxHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AquaPaper(
                        dotted: true,
                        child: SizedBox(
                          width: double.infinity,
                          child: Column(
                            children: [
                              if (book == null)
                                SizedBox(
                                  width: width,
                                  child: const IntroCollage(),
                                ),
                              if (book != null)
                                IntroStoryPreview(
                                  key: _previewKey,
                                  bookId: book.id,
                                  collage: SizedBox(
                                    width: width,
                                    child: const IntroCollage(),
                                  ),
                                )
                              else if (catalog.isLoading)
                                const SizedBox.square(
                                  dimension: 44,
                                  child: Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                )
                              else
                                TextButton(
                                  onPressed: () =>
                                      ref.invalidate(introBooksProvider),
                                  child: const Text(
                                    'Preview unavailable. Try again',
                                  ),
                                ),
                              const SizedBox(height: StoriaSpacing.lg),
                            ],
                          ),
                        ),
                      ),
                      const Divider(height: 1, color: LoratoneEntryColors.edge),
                      SizedBox(
                        width: width,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
                          child: Column(
                            children: [
                              Text(
                                'Stories that read\nto you',
                                textAlign: TextAlign.center,
                                style: aquaText(
                                  size: 34,
                                  height: 1.05,
                                  weight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: StoriaSpacing.md),
                              Text(
                                'Words light up as they’re read, with sound from inside the story.',
                                textAlign: TextAlign.center,
                                style: aquaText(
                                  size: 15,
                                  height: 1.45,
                                  color: LoratoneEntryColors.inkMuted,
                                ),
                              ),
                              const SizedBox(height: 20),
                              AquaButton(
                                label: 'Try a story',
                                onPressed: () async {
                                  await _previewKey.currentState?.stop();
                                  if (context.mounted) tryStory(context);
                                },
                              ),
                              const SizedBox(height: StoriaSpacing.xs),
                              TextButton(
                                onPressed: _signIn,
                                child: Text.rich(
                                  TextSpan(
                                    text: 'Have an account? ',
                                    style: aquaText(size: 14),
                                    children: [
                                      TextSpan(
                                        text: 'Sign in',
                                        style:
                                            aquaText(
                                              size: 14,
                                              weight: FontWeight.bold,
                                              color: LoratoneEntryColors.blue,
                                            ).copyWith(
                                              decoration:
                                                  TextDecoration.underline,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
