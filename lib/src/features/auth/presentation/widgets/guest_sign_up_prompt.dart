import 'package:flutter/material.dart';

import '../../../../core/theme/storia_colors.dart';
import '../../../../core/theme/storia_spacing.dart';
import '../../../../core/widgets/sketch_button.dart';
import '../../../../routing/journey/journey_actions.dart';

/// Builds the reader, wired to the hooks the prompt listens to.
typedef GuestReaderBuilder =
    Widget Function(ValueChanged<int> onPageChanged, VoidCallback onFinished);

/// Sign-up nudges for signed-out readers: a dismissible banner once they are
/// [bannerAfterPage] pages in, and a sign-up card when the story ends.
///
/// When [enabled] is false the reader runs untouched and finishing exits.
class GuestSignUpPrompt extends StatefulWidget {
  const GuestSignUpPrompt({
    super.key,
    required this.enabled,
    required this.onExit,
    required this.builder,
  });

  /// Page index (0-based) that reveals the banner: two swipes in.
  static const bannerAfterPage = 2;

  final bool enabled;
  final VoidCallback onExit;
  final GuestReaderBuilder builder;

  @override
  State<GuestSignUpPrompt> createState() => _GuestSignUpPromptState();
}

class _GuestSignUpPromptState extends State<GuestSignUpPrompt> {
  bool _pastThreshold = false;
  // ponytail: dismissal lasts this reading session; persist it (prefs) if
  // repeat visitors complain.
  bool _dismissed = false;
  bool _finished = false;

  void _onPageChanged(int index) {
    if (_pastThreshold || index < GuestSignUpPrompt.bannerAfterPage) return;
    setState(() => _pastThreshold = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.builder((_) {}, widget.onExit);

    return Stack(
      children: [
        widget.builder(_onPageChanged, () => setState(() => _finished = true)),
        if (_pastThreshold && !_dismissed && !_finished)
          _SignUpBanner(onDismiss: () => setState(() => _dismissed = true)),
        if (_finished) _SignUpEndCard(onNotNow: widget.onExit),
      ],
    );
  }
}

class _SignUpBanner extends StatelessWidget {
  const _SignUpBanner({required this.onDismiss});

  final VoidCallback onDismiss;

  /// Clears the reader's top bar (back button + title pill).
  static const _topBarClearance = 72.0;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: MediaQuery.paddingOf(context).top + _topBarClearance,
      left: StoriaSpacing.md,
      right: StoriaSpacing.md,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Material(
            color: StoriaColors.readerChrome,
            elevation: 6,
            borderRadius: BorderRadius.circular(StoriaSpacing.md),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                StoriaSpacing.lg,
                StoriaSpacing.xs,
                StoriaSpacing.xs,
                StoriaSpacing.xs,
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Parents: create an account to unlock every story.',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => enterAuth(context, AuthEntry.signUp),
                    style: TextButton.styleFrom(
                      foregroundColor: StoriaColors.mustard,
                    ),
                    child: const Text('Sign up'),
                  ),
                  IconButton(
                    tooltip: 'Dismiss',
                    onPressed: onDismiss,
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SignUpEndCard extends StatelessWidget {
  const _SignUpEndCard({required this.onNotNow});

  final VoidCallback onNotNow;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      // Material, not ColoredBox: this sits outside the reader's Scaffold, and
      // without a Material ancestor Text falls back to the yellow-underline
      // error style.
      child: Material(
        color: StoriaColors.readerBackground.withValues(alpha: 0.94),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              // Scrolls on short screens and with large text scaling.
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(StoriaSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Loved this story?',
                      textAlign: TextAlign.center,
                      style: Theme.of(
                        context,
                      ).textTheme.headlineSmall?.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: StoriaSpacing.md),
                    const Text(
                      'Parents: create an account to unlock the whole '
                      'Loratone library.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: StoriaSpacing.xl),
                    SketchButton(
                      label: 'Sign up',
                      expand: true,
                      onPressed: () => enterAuth(context, AuthEntry.signUp),
                    ),
                    const SizedBox(height: StoriaSpacing.sm),
                    TextButton(
                      onPressed: onNotNow,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white70,
                      ),
                      child: const Text('Not now'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
