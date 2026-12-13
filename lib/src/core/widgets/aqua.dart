import 'package:flutter/material.dart';

import '../theme/loratone_entry_colors.dart';
import '../theme/storia_spacing.dart';

typedef _C = LoratoneEntryColors;

class CoralHead extends StatelessWidget {
  const CoralHead({super.key, this.size = 46});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    // The supplied transparent canvas includes whitespace around the head.
    child: ClipRect(
      child: OverflowBox(
        maxWidth: size * 1.7,
        maxHeight: size * 1.275,
        child: Transform.translate(
          offset: Offset(0, -size * .04),
          child: Image.asset(
            'assets/images/coral_head.webp',
            width: size * 1.7,
            excludeFromSemantics: true,
          ),
        ),
      ),
    ),
  );
}

class AquaPaper extends StatelessWidget {
  const AquaPaper({super.key, required this.child, this.dotted = false});
  final Widget child;
  final bool dotted;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _PaperPainter(dotted), child: child);
}

class _PaperPainter extends CustomPainter {
  const _PaperPainter(this.dotted);
  final bool dotted;
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = dotted ? _C.desktop : _C.surface;
    c.drawRect(Offset.zero & s, p);
    p.color = dotted ? _C.line : _C.line.withValues(alpha: .065);
    if (dotted) {
      for (double x = 8; x < s.width; x += 16) {
        for (double y = 8; y < s.height; y += 16) {
          c.drawCircle(Offset(x, y), .9, p);
        }
      }
    } else {
      for (double y = 2; y < s.height; y += 4) {
        c.drawRect(Rect.fromLTWH(0, y, s.width, 1), p);
      }
    }
  }

  @override
  bool shouldRepaint(_PaperPainter old) => dotted != old.dotted;
}

class AquaLights extends StatelessWidget {
  const AquaLights({super.key, this.diameter = 13});
  final double diameter;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final color in [_C.coral, _C.sun, _C.mint])
        Container(
          width: diameter,
          height: diameter,
          margin: EdgeInsets.only(right: diameter * .38),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: _C.line),
            gradient: RadialGradient(
              center: const Alignment(-.2, -.58),
              radius: .85,
              colors: [
                _C.surface,
                color,
                Color.lerp(color, _C.ink, .24)!,
                color,
              ],
              stops: const [0, .45, .68, 1],
            ),
          ),
        ),
    ],
  );
}

class AquaTitle extends StatelessWidget {
  const AquaTitle(this.title, {super.key, this.onClose});
  final String title;
  final VoidCallback? onClose;
  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: _C.edge)),
    ),
    child: Stack(
      alignment: Alignment.center,
      children: [
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 68, vertical: 12),
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: aquaText(size: 14, weight: FontWeight.bold),
            ),
          ),
        ),
        Positioned(
          left: 0,
          child: onClose == null
              ? const Padding(
                  padding: EdgeInsets.only(left: 10),
                  child: AquaLights(),
                )
              : TextButton(
                  onPressed: onClose,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.only(left: 10),
                    minimumSize: const Size(60, 44),
                  ),
                  child: Semantics(
                    label: 'Back',
                    excludeSemantics: true,
                    child: const AquaLights(),
                  ),
                ),
        ),
      ],
    ),
  );
}

class AquaWindow extends StatelessWidget {
  const AquaWindow({
    super.key,
    required this.title,
    required this.child,
    this.onClose,
  });
  final String title;
  final VoidCallback? onClose;
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 420),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _C.edge),
      boxShadow: const [
        BoxShadow(
          color: Color(0x40161a2e),
          blurRadius: 24,
          offset: Offset(0, 12),
        ),
      ],
    ),
    child: AquaPaper(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AquaTitle(title, onClose: onClose),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: StoriaSpacing.xl,
            ),
            child: child,
          ),
        ],
      ),
    ),
  );
}

class AquaButton extends StatelessWidget {
  const AquaButton({
    super.key,
    required this.label,
    this.onPressed,
    this.secondary = false,
    this.icon,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool secondary;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      shape: const StadiumBorder(),
      gradient: secondary || onPressed == null ? _C.silver : _C.gloss,
      shadows: _C.shadow,
    ),
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        disabledBackgroundColor: Colors.transparent,
        disabledForegroundColor: _C.inkMuted,
        foregroundColor: secondary ? _C.ink : _C.surface,
        minimumSize: const Size(double.infinity, 48),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        side: BorderSide(
          color: secondary || onPressed == null ? _C.edge : _C.bluePressed,
        ),
        textStyle: aquaText(size: 17, weight: FontWeight.bold),
      ),
      onPressed: onPressed,
      child: icon == null
          ? Text(label, textAlign: TextAlign.center)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 19),
                const SizedBox(width: StoriaSpacing.sm),
                Flexible(child: Text(label, textAlign: TextAlign.center)),
              ],
            ),
    ),
  );
}

class AquaEmblem extends StatelessWidget {
  const AquaEmblem(this.icon, {super.key, this.mint = false});
  final IconData icon;
  final bool mint;
  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.srcIn,
    shaderCallback: (bounds) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: mint
          ? const [_C.foam, _C.mint, _C.deepMint]
          : const [_C.blush, _C.coral, Color(0xffbd3527)],
    ).createShader(bounds),
    child: Icon(icon, size: 72),
  );
}
