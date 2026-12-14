import 'package:flutter/material.dart';

import '../../core/theme/storia_colors.dart';
import '../../core/theme/storia_spacing.dart';

/// Pointer-style hand that presses and drags upward on a loop to teach the
/// vertical page swipe. Purely visual: it never takes touches.
class SwipeUpHint extends StatefulWidget {
  const SwipeUpHint({super.key});

  @override
  State<SwipeUpHint> createState() => _SwipeUpHintState();
}

class _SwipeUpHintState extends State<SwipeUpHint>
    with SingleTickerProviderStateMixin {
  static const double _travel = 140;
  static const double _pressed = 0.88;

  // One loop: fade in, press, drag up, release + fade, rest.
  static const _fadeIn = Interval(0, 0.12, curve: Curves.easeOut);
  static const _press = Interval(0.12, 0.18, curve: Curves.easeOut);
  static const _drag = Interval(0.18, 0.5, curve: Curves.easeInOutCubic);
  static const _release = Interval(0.5, 0.56, curve: Curves.easeOut);
  static const _fadeOut = Interval(0.5, 0.62, curve: Curves.easeIn);

  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reduced motion: hold the hand still instead of looping.
    if (MediaQuery.disableAnimationsOf(context)) {
      _loop
        ..stop()
        ..value = _press.end;
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // White glove with an ink outline reads on any illustration.
    const hand = Stack(
      children: [
        Icon(
          Icons.pan_tool_alt,
          size: 64,
          color: StoriaColors.paperRaised,
          shadows: [
            Shadow(color: Colors.black38, blurRadius: 10, offset: Offset(0, 3)),
          ],
        ),
        Icon(Icons.pan_tool_alt_outlined, size: 64, color: StoriaColors.ink),
      ],
    );

    return IgnorePointer(
      child: Semantics(
        label: 'Swipe up to turn the page',
        child: Align(
          alignment: const Alignment(0, 0.45),
          child: AnimatedBuilder(
            animation: _loop,
            child: hand,
            builder: (context, child) {
              final t = _loop.value;
              final drag = _drag.transform(t);
              final press =
                  _press.transform(t) - _release.transform(t); // 0..1..0
              return Opacity(
                opacity: _fadeIn.transform(t) * (1 - _fadeOut.transform(t)),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Anchor the guide to the resting fingertip.
                    Positioned(
                      left: -StoriaSpacing.xs,
                      right: StoriaSpacing.xs,
                      top: -_travel / 2 - StoriaSpacing.xxl,
                      height: _travel + StoriaSpacing.xxl,
                      child: CustomPaint(painter: _SwipeArrow(drag)),
                    ),
                    Transform.translate(
                      offset: Offset(0, _travel / 2 - drag * _travel),
                      child: Transform.rotate(
                        angle: -0.06 * drag,
                        child: Transform.scale(
                          scale: 1 - (1 - _pressed) * press,
                          child: child,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Keep the tip ahead of the finger and clear each dash as it passes.
class _SwipeArrow extends CustomPainter {
  const _SwipeArrow(this.drag);

  final double drag;

  @override
  void paint(Canvas canvas, Size size) {
    const unit = StoriaSpacing.xs;
    canvas.translate(size.width / 2, 2 * unit);
    final arrow = Path()
      ..moveTo(-3 * unit, 3 * unit)
      ..lineTo(0, 0)
      ..lineTo(3 * unit, 3 * unit);

    final remaining = (size.height - StoriaSpacing.xxl) * (1 - drag) + 4 * unit;
    for (var y = 6 * unit; y < remaining; y += 5 * unit) {
      arrow
        ..moveTo(0, y)
        ..lineTo(0, (y + 2 * unit).clamp(y, remaining));
    }

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2.5 * unit
      ..color = StoriaColors.ink;
    canvas.drawPath(arrow, stroke);
    stroke
      ..strokeWidth = 1.5 * unit
      ..color = StoriaColors.paperRaised;
    canvas.drawPath(arrow, stroke);
  }

  @override
  bool shouldRepaint(_SwipeArrow oldDelegate) => drag != oldDelegate.drag;
}
