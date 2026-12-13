import 'package:flutter/material.dart';
import 'loratone_entry_colors.dart';

abstract final class LoratoneLibraryColors {
  static const paper = Colors.white;
  static const surface = Colors.white;
  static const ink = LoratoneEntryColors.ink;
  static const inkMuted = LoratoneEntryColors.inkMuted;
  static const orange = LoratoneEntryColors.coral;
  static const yellow = LoratoneEntryColors.sun;
  static const blue = LoratoneEntryColors.blue;
  static const navy = LoratoneEntryColors.ink;
  static const track = LoratoneEntryColors.paper;
  static const line = LoratoneEntryColors.line;
  static const coverTints = [
    yellow,
    LoratoneEntryColors.blush,
    LoratoneEntryColors.sky,
    LoratoneEntryColors.foam,
    LoratoneEntryColors.lilac,
  ];
  static const cardShadow = LoratoneEntryColors.shadow;
}

/// Library chrome that follows light/dark mode. Cards with their own art
/// colors (hero, covers, comics banner, save chips) keep the fixed palette.
class LibraryShade {
  const LibraryShade._({
    required this.paper,
    required this.surface,
    required this.ink,
    required this.inkMuted,
    required this.accent,
    required this.button,
  });

  final Color paper;
  final Color surface;
  final Color ink;
  final Color inkMuted;
  final Color accent;
  final Gradient button;

  static const light = LibraryShade._(
    paper: LoratoneLibraryColors.paper,
    surface: LoratoneLibraryColors.surface,
    ink: LoratoneLibraryColors.ink,
    inkMuted: LoratoneLibraryColors.inkMuted,
    accent: LoratoneLibraryColors.blue,
    button: LoratoneEntryColors.silver,
  );

  static const dark = LibraryShade._(
    paper: Color(0xFF0D0F1A),
    surface: Color(0xFF1C2033),
    ink: Color(0xFFF3F4FA),
    inkMuted: Color(0xB8F3F4FA),
    accent: Color(0xFF8FA2FF),
    button: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0xFF3B4160),
        Color(0xFF262A40),
        Color(0xFF1C2033),
        Color(0xFF2A2F48),
      ],
      stops: [0, .46, .52, 1],
    ),
  );

  static LibraryShade of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

/// Without [color], text takes the surrounding DefaultTextStyle color, so it
/// follows light/dark mode.
TextStyle libraryDisplay({
  double size = 22,
  FontWeight weight = FontWeight.bold,
  Color? color,
  double height = 1.1,
}) => aquaText(size: size, weight: weight, color: color, height: height);

TextStyle libraryBody({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color? color,
  double height = 1.35,
}) => aquaText(size: size, weight: weight, color: color, height: height);
