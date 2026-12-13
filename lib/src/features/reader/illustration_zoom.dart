import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Scales the illustration and its tappable text in the same coordinate space.
class IllustrationZoom extends StatefulWidget {
  const IllustrationZoom({
    super.key,
    required this.active,
    required this.child,
  });

  final bool active;
  final Widget child;

  @override
  State<IllustrationZoom> createState() => _IllustrationZoomState();
}

class _IllustrationZoomState extends State<IllustrationZoom> {
  double _scale = 1;
  // Keep the same region visible across rotation and browser resizing.
  Offset _relativeOffset = Offset.zero;
  Offset _tap = Offset.zero;
  double _startScale = 1;
  Offset _anchor = Offset.zero;

  @override
  void didUpdateWidget(IllustrationZoom oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) {
      _scale = 1;
      _relativeOffset = Offset.zero;
    }
  }

  Offset _offset(Size size) => _relativeOffset.scale(size.width, size.height);

  Offset _scene(Offset point) => (point - _offset(context.size!)) / _scale;

  void _move(double scale, Offset focus, Offset anchor) {
    if (!widget.active) return;
    final size = context.size!;
    if (size.isEmpty) return;
    setState(() {
      _scale = scale.clamp(1.0, 5.0);
      final offset = focus - anchor * _scale;
      _relativeOffset = Offset(
        (offset.dx / size.width).clamp(1 - _scale, 0.0),
        (offset.dy / size.height).clamp(1 - _scale, 0.0),
      );
    });
  }

  void _signal(PointerSignalEvent event) {
    if (!widget.active) return;
    final point = event.localPosition;
    final resolver = GestureBinding.instance.pointerSignalResolver;
    if (event is PointerScaleEvent) {
      resolver.register(
        event,
        (_) => _move(_scale * event.scale, point, _scene(point)),
      );
    } else if (event is PointerScrollEvent) {
      if (HardwareKeyboard.instance.isControlPressed) {
        final factor = math.exp(-event.scrollDelta.dy / 200);
        resolver.register(
          event,
          (_) => _move(_scale * factor, point, _scene(point)),
        );
      } else if (_scale > 1) {
        resolver.register(
          event,
          (_) => _move(_scale, point - event.scrollDelta, _scene(point)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: _signal,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onDoubleTapDown: (details) => _tap = details.localPosition,
        onDoubleTap: () => _move(_scale > 1 ? 1 : 2, _tap, _scene(_tap)),
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: {
            _PageScaleRecognizer:
                GestureRecognizerFactoryWithHandlers<_PageScaleRecognizer>(
                  _PageScaleRecognizer.new,
                  (recognizer) {
                    recognizer
                      ..zoomed = _scale > 1
                      ..onStart = (details) {
                        _startScale = _scale;
                        _anchor = _scene(details.localFocalPoint);
                      }
                      ..onUpdate = (details) => _move(
                        _startScale * details.scale,
                        details.localFocalPoint,
                        _anchor,
                      );
                  },
                ),
          },
          child: ClipRect(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final offset = _offset(constraints.biggest);
                return Transform(
                  transform: Matrix4.identity()
                    ..translateByDouble(offset.dx, offset.dy, 0, 1)
                    ..scaleByDouble(_scale, _scale, 1, 1),
                  child: widget.child,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

// Leave single-finger swipes to the enclosing PageView until magnified.
// Claim two fingers before either can start a vertical page turn.
class _PageScaleRecognizer extends ScaleGestureRecognizer {
  bool zoomed = false;
  Offset _down = Offset.zero;

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerDownEvent) _down = event.position;
    if (event is PointerMoveEvent && pointerCount == 1) {
      if (!zoomed) return;
      if ((event.position - _down).distance >
          computeHitSlop(event.kind, gestureSettings)) {
        resolve(GestureDisposition.accepted);
      }
    }
    if (event is PointerPanZoomUpdateEvent) {
      if (!zoomed && event.scale == 1) return;
      resolve(GestureDisposition.accepted);
    }
    super.handleEvent(event);
    if (event is PointerDownEvent && pointerCount == 2) {
      resolve(GestureDisposition.accepted);
    }
  }
}
