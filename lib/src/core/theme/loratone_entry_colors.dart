import 'package:flutter/material.dart';

/// Crayon Box palette shared by entry, parent verification and library.
abstract final class LoratoneEntryColors {
  static const paper = Color(0xFFF7F8FC);
  static const desktop = Color(0xFFFAF9F6);
  static const surface = Colors.white;
  static const launchText = Colors.black;
  static const ink = Color(0xFF161A2E);
  static const inkMuted = Color.fromRGBO(22, 26, 46, 0.72);
  static const blue = Color(0xFF3451E0);
  static const bluePressed = Color(0xFF2439B0);
  static const coral = Color(0xFFE8432F);
  static const sky = Color(0xFFDFE7FF);
  static const line = Color.fromRGBO(22, 26, 46, 0.12);
  static const edge = Color(0xff9297a4);
  static const sun = Color(0xffffc83d);
  static const mint = Color(0xff1fa88a);
  static const deepMint = Color(0xff0f7a63);
  static const blush = Color(0xffffe0d9);
  static const butter = Color(0xfffff1c7);
  static const foam = Color(0xffd4f4ea);
  static const lilac = Color(0xffebe3ff);
  static const backdrop = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [foam, Color(0xff8ee0cd), foam, lilac],
  );
  static const gloss = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      sky,
      Color(0xff7084fa),
      blue,
      bluePressed,
      blue,
      Color(0xff839dff),
    ],
    stops: [0, .14, .46, .52, .83, 1],
  );
  static const silver = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [surface, paper, Color(0xffdadee6), surface],
    stops: [0, .46, .52, 1],
  );
  static const shadow = [
    BoxShadow(color: Color(0x30161a2e), blurRadius: 5, offset: Offset(0, 2)),
  ];
}

TextStyle aquaText({
  double size = 16,
  FontWeight weight = FontWeight.w400,
  // Passing null inherits the DefaultTextStyle color.
  Color? color = LoratoneEntryColors.ink,
  double height = 1.3,
}) => TextStyle(
  fontFamily: 'Inter',
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
  letterSpacing: size >= 20 ? -size * .03 : 0,
);
