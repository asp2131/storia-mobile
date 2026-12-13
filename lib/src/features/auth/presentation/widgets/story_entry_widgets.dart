import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/loratone_entry_colors.dart';
import '../../../../core/theme/storia_spacing.dart';
import '../../../../core/widgets/aqua.dart';
import '../../../../routing/journey/journey_actions.dart';

TextStyle storyEntryText({
  double size = 16,
  FontWeight weight = FontWeight.w400,
  Color color = LoratoneEntryColors.ink,
  double height = 1.35,
}) => aquaText(size: size, weight: weight, color: color, height: height);

typedef StoryEntryButton = AquaButton;

class StoryEntryTextField extends StatelessWidget {
  const StoryEntryTextField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.semanticLabel,
    this.keyboardType,
    this.autofillHints,
    this.inputFormatters,
    this.textAlign = TextAlign.start,
    this.letterSpacing,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String hintText;
  final String semanticLabel;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final TextAlign textAlign;
  final double? letterSpacing;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(9),
      borderSide: BorderSide(color: color, width: width),
    );

    return Semantics(
      label: semanticLabel,
      textField: true,
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        autofillHints: autofillHints,
        inputFormatters: inputFormatters,
        textAlign: textAlign,
        textInputAction: TextInputAction.done,
        onSubmitted: onSubmitted,
        cursorColor: LoratoneEntryColors.blue,
        style: storyEntryText(size: 18).copyWith(letterSpacing: letterSpacing),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: storyEntryText(
            size: 18,
            weight: FontWeight.w500,
            color: LoratoneEntryColors.inkMuted,
          ).copyWith(letterSpacing: 0),
          filled: true,
          fillColor: LoratoneEntryColors.surface,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: StoriaSpacing.xl,
            vertical: StoriaSpacing.md,
          ),
          enabledBorder: border(LoratoneEntryColors.edge, 1),
          focusedBorder: border(LoratoneEntryColors.blue, 2),
        ),
      ),
    );
  }
}

class GrownUpsButton extends StatelessWidget {
  const GrownUpsButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed ?? () => enterAuth(context, AuthEntry.signUp),
    style: TextButton.styleFrom(
      foregroundColor: LoratoneEntryColors.ink,
      backgroundColor: LoratoneEntryColors.surface,
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: StoriaSpacing.lg),
      shape: const StadiumBorder(
        side: BorderSide(color: LoratoneEntryColors.line),
      ),
      textStyle: storyEntryText(size: 14, weight: FontWeight.w800),
    ),
    child: const Text('Grown-ups'),
  );
}

class StoryEntryMessage extends StatelessWidget {
  const StoryEntryMessage({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(StoriaSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center, style: storyEntryText()),
          const SizedBox(height: StoriaSpacing.lg),
          TextButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    ),
  );
}
