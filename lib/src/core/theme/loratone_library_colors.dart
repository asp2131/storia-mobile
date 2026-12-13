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

TextStyle libraryDisplay({
  double size = 22,
  FontWeight weight = FontWeight.bold,
  Color color = LoratoneLibraryColors.ink,
  double height = 1.1,
}) => aquaText(size: size, weight: weight, color: color, height: height);

TextStyle libraryBody({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color color = LoratoneLibraryColors.ink,
  double height = 1.35,
}) => aquaText(size: size, weight: weight, color: color, height: height);
