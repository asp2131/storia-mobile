import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/storia_colors.dart';

/// PageView paints the higher index last. Cancel the slide on both pages
/// and clip just that top layer, keeping a complete page behind every pixel.
class LiquidPageTransition extends StatelessWidget {
  const LiquidPageTransition({
    super.key,
    required this.direction,
    required this.offset,
    required this.turningBack,
    required this.touch,
    required this.child,
  });

  final AxisDirection direction;
  final double offset;
  final bool turningBack;
  final Offset? touch;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final distance = offset.abs() < 1 ? offset : 0.0;
    final translation = switch (direction) {
      AxisDirection.down => Offset(0, distance),
      AxisDirection.up => Offset(0, -distance),
      AxisDirection.right => Offset(distance, 0),
      AxisDirection.left => Offset(-distance, 0),
    };
    final clipper = distance < 0
        ? LiquidPageClipper(
            direction: direction,
            progress: 1 + distance,
            turningBack: turningBack,
            touch: touch,
          )
        : null;

    // Keep the subtree stable on every frame, including the start and end
    // of the turn, so image decoders and zoom state survive the transition.
    return FractionalTranslation(
      translation: translation,
      child: CustomPaint(
        foregroundPainter: clipper == null ? null : _LiquidEdge(clipper),
        child: ClipPath(
          clipper: clipper,
          clipBehavior: clipper == null ? Clip.none : Clip.antiAlias,
          child: ColoredBox(color: StoriaColors.readerBackground, child: child),
        ),
      ),
    );
  }
}

class LiquidPageClipper extends CustomClipper<Path> {
  const LiquidPageClipper({
    required this.direction,
    required this.progress,
    required this.turningBack,
    required this.touch,
  });

  final AxisDirection direction;
  final double progress;
  final bool turningBack;
  final Offset? touch;

  // Draw in cross-axis / page-axis coordinates. A backwards turn bends
  // the same boundary in the opposite direction until the gesture settles.
  Path _path(Size size, {required bool close}) {
    final vertical = axisDirectionToAxis(direction) == Axis.vertical;
    final extent = vertical ? size.height : size.width;
    final span = vertical ? size.width : size.height;
    final finger = vertical ? touch?.dx : touch?.dy;
    final center = (finger ?? span / 2).clamp(span * .08, span * .92);
    final swell = math.sin(math.pi * progress);
    final bend =
        math.min(extent * .24, span * .40) * swell * (turningBack ? -1 : 1);
    final base = extent * (1 - progress) + bend * .28;
    final crest = base - bend;
    final radius = span * (.32 + .24 * swell);

    // Two rounded shoulders expand away from the finger. The ends may
    // extend past the viewport so a drag near a corner stays smooth.
    Offset point(double across, double along) => switch (direction) {
      AxisDirection.down => Offset(across, along),
      AxisDirection.up => Offset(across, extent - along),
      AxisDirection.right => Offset(along, across),
      AxisDirection.left => Offset(extent - along, across),
    };

    final start = point(math.min(0, center - radius), base);
    final path = Path()..moveTo(start.dx, start.dy);
    void line(Offset p) => path.lineTo(p.dx, p.dy);
    void curve(Offset a, Offset b, Offset c) =>
        path.cubicTo(a.dx, a.dy, b.dx, b.dy, c.dx, c.dy);

    line(point(center - radius, base));
    curve(
      point(center - radius * .45, base),
      point(center - radius * .44, crest),
      point(center, crest),
    );
    curve(
      point(center + radius * .44, crest),
      point(center + radius * .45, base),
      point(center + radius, base),
    );
    final end = math.max(span, center + radius);
    line(point(end, base));
    if (close) {
      line(point(end, extent));
      line(point(math.min(0, center - radius), extent));
      path.close();
    }
    return path;
  }

  @override
  Path getClip(Size size) {
    if (progress <= 0) return Path();
    if (progress >= 1) return Path()..addRect(Offset.zero & size);
    return _path(size, close: true);
  }

  @override
  bool shouldReclip(LiquidPageClipper oldClipper) =>
      progress != oldClipper.progress ||
      direction != oldClipper.direction ||
      turningBack != oldClipper.turningBack ||
      touch != oldClipper.touch;
}

/// A faint rim makes the advancing edge visible even in the dark margins
/// of a letterboxed illustration. Fade it away as the pages settle.
class _LiquidEdge extends CustomPainter {
  const _LiquidEdge(this.clipper);
  final LiquidPageClipper clipper;

  @override
  void paint(Canvas canvas, Size size) {
    final path = clipper._path(size, close: false);
    final strength = math.sin(math.pi * clipper.progress);
    final stroke = Paint()..style = PaintingStyle.stroke;
    canvas.drawPath(
      path,
      stroke
        ..color = StoriaColors.readerBackground.withValues(
          alpha: .15 * strength,
        )
        ..strokeWidth = 5 * strength,
    );
    canvas.drawPath(
      path,
      stroke
        ..color = StoriaColors.paperRaised.withValues(alpha: .65 * strength)
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_LiquidEdge oldDelegate) =>
      clipper.shouldReclip(oldDelegate.clipper);
}
