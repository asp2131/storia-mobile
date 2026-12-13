import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gooey/gooey.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/loratone_entry_colors.dart';
import '../../core/theme/storia_motion.dart';
import '../../core/theme/storia_spacing.dart';
import 'reader_toolbar.dart';

typedef _C = LoratoneEntryColors;
const _tabSize = Size(48, 56);
const _dialSize = 136.0;
const _voiceSize = Size(154, 48);
const _gap = StoriaSpacing.sm;

class AudioControlsPill extends StatefulWidget {
  final Widget? voiceChip;
  final bool hasNarration;
  final bool hasSoundscape;
  final bool isNarrationPlaying;
  final bool isSoundscapePlaying;
  final bool isPracticeActive;
  final bool isListening;
  final bool isVisible;
  final bool showGrip;
  final bool allowsPractice;
  final Future<void> Function() onToggleNarration;
  final Future<void> Function() onToggleSoundscape;
  final Future<void> Function() onTogglePractice;

  const AudioControlsPill({
    super.key,
    this.voiceChip,
    required this.hasNarration,
    required this.hasSoundscape,
    required this.isNarrationPlaying,
    required this.isSoundscapePlaying,
    required this.isPracticeActive,
    required this.isListening,
    required this.isVisible,
    required this.showGrip,
    this.allowsPractice = true,
    required this.onToggleNarration,
    required this.onToggleSoundscape,
    required this.onTogglePractice,
  });

  @override
  State<AudioControlsPill> createState() => AudioControlsPillState();
}

/// The saved edge tab is separate from the open dial. Opening near a corner
/// clamps the larger controls without changing the tab's original height.
class AudioControlsPillState extends State<AudioControlsPill> {
  static const _locationKey = 'reader.audioTab.v1';
  bool _right = true, _open = false, _idle = false, _moved = false;
  bool _dialOnRight = true;
  static const _defaultHeight = .91;
  double _height = _defaultHeight;
  Offset? _drag, _expandedPosition;
  Offset _trail = Offset.zero;
  Timer? _fade;
  bool get _playing =>
      widget.isNarrationPlaying ||
      widget.isSoundscapePlaying ||
      widget.isListening;

  @override
  void initState() {
    super.initState();
    _wake();
    unawaited(_restore());
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_locationKey);
      if (!mounted ||
          _moved ||
          _open ||
          _drag != null ||
          saved == null ||
          saved.length != 2) {
        return;
      }
      final y = double.tryParse(saved.last);
      if (y == null || !y.isFinite) return;
      setState(() {
        _right = saved.first == 'right';
        _height = y.clamp(0.0, 1.0);
      });
    } catch (_) {
      /* Preferences are optional when storage is unavailable. */
    }
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_locationKey, [
        _right ? 'right' : 'left',
        _height.toString(),
      ]);
    } catch (_) {
      /* Keep the current position in memory. */
    }
  }

  void _wake() {
    _fade?.cancel();
    _idle = false;
    if (!_open) {
      _fade = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _idle = true);
      });
    }
  }

  @override
  void dispose() {
    _fade?.cancel();
    super.dispose();
  }

  void resetPosition() {
    setState(() {
      _moved = true;
      _open = false;
      _right = true;
      _height = _defaultHeight;
      _drag = _expandedPosition = null;
      _wake();
    });
    unawaited(_save());
  }

  void _toggle() {
    setState(() {
      _open = !_open;
      _dialOnRight = _right;
      _expandedPosition = null;
      _drag = null;
      _wake();
    });
  }

  void _dock(Offset center, Size area) {
    setState(() {
      _moved = true;
      _expandedPosition = null;
      _right = center.dx >= area.width / 2;
      _dialOnRight = _right;
      _height = (center.dy / area.height).clamp(0.0, 1.0);
      _drag = null;
      _wake();
    });
    unawaited(_save());
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isVisible) return const SizedBox.shrink();
    final padding = MediaQuery.paddingOf(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, box) {
          final area = box.biggest;
          final safe = Rect.fromLTRB(
            padding.left,
            padding.top + ReaderToolbar.height + _gap,
            area.width - padding.right,
            area.height - padding.bottom - _gap,
          );
          final voice = _open ? widget.voiceChip : null;
          final row =
              voice != null &&
              safe.width >= _dialSize + _voiceSize.width + 3 * _gap &&
              safe.width < 650;
          final width = !_open
              ? _tabSize.width
              : voice == null
              ? _dialSize
              : row
              ? _dialSize + _gap + _voiceSize.width
              : _voiceSize.width;
          final height = !_open
              ? _tabSize.height
              : _dialSize +
                    (voice != null && !row ? _gap + _voiceSize.height : 0);
          final inset = _open ? _gap : 0.0;
          final minX = safe.left + inset;
          final maxX = math.max(minX, safe.right - width - inset);
          final maxY = math.max(safe.top, safe.bottom - height);
          Offset limit(Offset p) =>
              Offset(p.dx.clamp(minX, maxX), p.dy.clamp(safe.top, maxY));
          final anchor = _open ? height - _dialSize / 2 : height / 2;
          final resting = _open && _expandedPosition != null
              ? limit(_expandedPosition!.scale(area.width, area.height))
              : limit(
                  Offset(_right ? maxX : minX, area.height * _height - anchor),
                );
          final pos = _drag == null ? resting : limit(_drag!);
          final moving = _drag != null;
          final dial = _open
              ? _Dial(
                  controls: widget,
                  onCollapse: _toggle,
                  trail: moving && !reduce ? _trail : null,
                )
              : null;
          final control = dial == null
              ? _AudioTab(
                  right: _right,
                  dragging: moving,
                  playing: _playing,
                  onOpen: _toggle,
                )
              : voice == null
              ? dial
              : Flex(
                  direction: row ? Axis.horizontal : Axis.vertical,
                  mainAxisSize: MainAxisSize.min,
                  textDirection: row && !_dialOnRight
                      ? TextDirection.rtl
                      : TextDirection.ltr,
                  spacing: _gap,
                  children: [
                    SizedBox.fromSize(size: _voiceSize, child: voice),
                    dial,
                  ],
                );
          // Only the control itself participates in hit testing. All remaining space
          // belongs to the existing page swipe, zoom and word gesture recognizers.
          return Stack(
            children: [
              AnimatedPositioned(
                duration: moving || reduce ? Duration.zero : StoriaMotion.quick,
                curve: StoriaMotion.emphasized,
                left: pos.dx,
                top: pos.dy,
                child: CallbackShortcuts(
                  bindings: {
                    for (final (key, offset) in [
                      (LogicalKeyboardKey.arrowLeft, Offset(-area.width, 0)),
                      (LogicalKeyboardKey.arrowRight, Offset(area.width, 0)),
                      (LogicalKeyboardKey.arrowUp, const Offset(0, -24)),
                      (LogicalKeyboardKey.arrowDown, const Offset(0, 24)),
                    ])
                      SingleActivator(key): () {
                        final point = limit(pos + offset);
                        _dock(point + Offset(width / 2, anchor), area);
                      },
                    if (_open)
                      const SingleActivator(LogicalKeyboardKey.escape): _toggle,
                  },
                  child: MouseRegion(
                    onEnter: (_) {
                      if (!_open) setState(_wake);
                    },
                    child: GestureDetector(
                      dragStartBehavior: DragStartBehavior.down,
                      onPanStart: (_) => setState(() {
                        _drag = pos;
                        _trail = Offset.zero;
                        _fade?.cancel();
                        _idle = false;
                      }),
                      onPanUpdate: (details) => setState(() {
                        _drag = limit((_drag ?? pos) + details.delta);
                        final lag = _trail * .6 - details.delta * 4.8;
                        _trail = lag.distance > 72
                            ? Offset.fromDirection(lag.direction, 72)
                            : lag;
                      }),
                      onPanCancel: () => setState(() {
                        _drag = null;
                        _wake();
                      }),
                      onPanEnd: (_) {
                        final last = limit(_drag ?? pos);
                        if (_open) {
                          // While expanded the dial can float anywhere. Collapse at its nearest edge.
                          final center =
                              last +
                              Offset(
                                row
                                    ? (_dialOnRight
                                          ? width - _dialSize / 2
                                          : _dialSize / 2)
                                    : width / 2,
                                anchor,
                              );
                          _moved = true;
                          _right = center.dx >= area.width / 2;
                          _height = center.dy / area.height;
                          _expandedPosition = Offset(
                            last.dx / area.width,
                            last.dy / area.height,
                          );
                          setState(() => _drag = null);
                          unawaited(_save());
                        } else {
                          _dock(last + Offset(width / 2, height / 2), area);
                        }
                      },
                      child: SizedBox(
                        width: width,
                        height: height,
                        child: AnimatedOpacity(
                          duration: reduce
                              ? Duration.zero
                              : StoriaMotion.medium,
                          opacity: _idle && !_open ? 0.55 : 1,
                          child: control,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AudioTab extends StatelessWidget {
  const _AudioTab({
    required this.right,
    required this.dragging,
    required this.playing,
    required this.onOpen,
  });
  final bool right, dragging, playing;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    const round = Radius.circular(28);
    final radius = dragging
        ? BorderRadius.circular(28)
        : right
        ? const BorderRadius.horizontal(left: round)
        : const BorderRadius.horizontal(right: round);
    return Semantics(
      button: true,
      label: 'Open audio controls',
      hint: 'Drag to move to either edge',
      value: playing ? 'Audio active' : null,
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: _C.silver,
              borderRadius: radius,
              border: Border.all(color: _C.edge),
              boxShadow: _C.shadow,
            ),
            padding: EdgeInsets.fromLTRB(
              right || dragging ? 3 : 0,
              3,
              !right || dragging ? 3 : 0,
              3,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: _gold, borderRadius: radius),
              child: IconButton(
                onPressed: onOpen,
                icon: const Icon(
                  CupertinoIcons.headphones,
                  color: _C.ink,
                  size: 25,
                ),
              ),
            ),
          ),
          if (playing)
            Positioned(
              bottom: -2,
              left: right ? -2 : null,
              right: right ? null : -2,
              child: IgnorePointer(
                child: Container(
                  width: 21,
                  height: 21,
                  decoration: BoxDecoration(
                    color: _C.deepMint,
                    shape: BoxShape.circle,
                    border: Border.all(color: _C.surface),
                  ),
                  child: const Icon(
                    CupertinoIcons.waveform,
                    size: 14,
                    color: _C.surface,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

const _gold = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [_C.butter, _C.surface, _C.sun, _C.sun, _C.butter],
  stops: [0, .12, .47, .6, 1],
);

class _Dial extends StatelessWidget {
  const _Dial({required this.controls, required this.onCollapse, this.trail});
  final AudioControlsPill controls;
  final VoidCallback onCollapse;
  final Offset? trail;
  @override
  Widget build(BuildContext context) {
    final practice = controls.isListening || controls.isPracticeActive;
    final play = controls.isNarrationPlaying;
    final sound = controls.isSoundscapePlaying;
    return SizedBox.square(
      key: const ValueKey('reader-dial'),
      dimension: _dialSize,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        fit: StackFit.loose,
        children: [
          if (trail != null)
            Positioned.fill(
              child: IgnorePointer(
                child: OverflowBox(
                  maxWidth: 300,
                  maxHeight: 300,
                  child: SizedBox.square(
                    dimension: 300,
                    child: GooeyZone(
                      color: _C.inkMuted,
                      gooiness: 38,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          const GooeyBlob(
                            shape: BlobShape.circle(),
                            child: SizedBox.square(dimension: _dialSize),
                          ),
                          Transform.translate(
                            offset: trail!,
                            child: const GooeyBlob(
                              shape: BlobShape.circle(),
                              child: SizedBox.square(
                                key: ValueKey('audio-controls-gooey-trail'),
                                dimension: 58,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: Container(
              padding: const EdgeInsets.all(StoriaSpacing.xs),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: _C.silver,
                border: Border.all(color: _C.edge),
                boxShadow: _C.shadow,
              ),
              child: ClipOval(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const ColoredBox(color: _C.edge),
                    _Slice(
                      zone: controls.allowsPractice
                          ? _Zone.read
                          : _Zone.guestRead,
                      label: play ? 'Pause' : 'Read',
                      icon: play
                          ? CupertinoIcons.pause_fill
                          : CupertinoIcons.play_fill,
                      gradient: _gold,
                      active: play,
                      onTap: controls.hasNarration || play
                          ? controls.onToggleNarration
                          : null,
                    ),
                    _Slice(
                      zone: controls.allowsPractice
                          ? _Zone.sounds
                          : _Zone.guestSounds,
                      label: 'Sounds',
                      icon: sound
                          ? CupertinoIcons.speaker_2_fill
                          : CupertinoIcons.music_note_2,
                      gradient: RadialGradient(
                        center: const Alignment(.42, .65),
                        radius: .64,
                        colors: sound
                            ? const [_C.foam, _C.mint]
                            : const [_C.surface, _C.foam, Color(0xff78d6c1)],
                      ),
                      active: sound,
                      onTap: controls.hasSoundscape || sound
                          ? controls.onToggleSoundscape
                          : null,
                    ),
                    if (controls.allowsPractice)
                      _Slice(
                        zone: _Zone.practice,
                        label: practice ? 'Done' : 'Practice',
                        icon: practice
                            ? CupertinoIcons.mic_fill
                            : CupertinoIcons.mic,
                        gradient: RadialGradient(
                          center: const Alignment(-.42, .65),
                          radius: .64,
                          colors: practice
                              ? const [_C.blush, _C.coral]
                              : const [_C.surface, _C.blush, Color(0xffffa99d)],
                        ),
                        active: practice,
                        onTap: controls.onTogglePractice,
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (controls.showGrip)
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: _C.silver,
                border: Border.all(color: _C.edge),
                boxShadow: _C.shadow,
              ),
              child: IconButton(
                tooltip: 'Hide audio controls',
                onPressed: onCollapse,
                icon: const Icon(CupertinoIcons.minus, size: 20, color: _C.ink),
              ),
            ),
        ],
      ),
    );
  }
}

enum _Zone { read, sounds, practice, guestRead, guestSounds }

class _Slice extends StatelessWidget {
  const _Slice({
    required this.zone,
    required this.label,
    required this.icon,
    required this.gradient,
    required this.active,
    required this.onTap,
  });
  final _Zone zone;
  final String label;
  final IconData icon;
  final Gradient gradient;
  final bool active;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final top = zone == _Zone.read || zone == _Zone.guestRead;
    return ClipPath(
      clipper: _Sector(zone),
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: gradient),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Align(
              alignment: zone == _Zone.guestSounds
                  ? const Alignment(0, .88)
                  : top
                  ? const Alignment(0, -.88)
                  : Alignment(zone == _Zone.sounds ? 0.86 : -.86, .42),
              child: Semantics(
                button: true,
                toggled: active,
                enabled: onTap != null,
                child: Opacity(
                  opacity: onTap == null ? 0.42 : 1,
                  child: SizedBox(
                    width: top ? 64 : 54,
                    height: 38,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 21, color: _C.ink),
                          Text(
                            label,
                            style: aquaText(size: 11, weight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Sector extends CustomClipper<Path> {
  const _Sector(this.zone);
  final _Zone zone;
  @override
  Path getClip(Size size) {
    const third = 2 * math.pi / 3;
    final (start, sweep) = switch (zone) {
      _Zone.read => (-5 * math.pi / 6, third),
      _Zone.sounds => (-math.pi / 6, third),
      _Zone.practice => (math.pi / 2, third),
      _Zone.guestRead => (math.pi, math.pi),
      _Zone.guestSounds => (0.0, math.pi),
    };
    return Path()
      ..moveTo(size.width / 2, size.height / 2)
      ..arcTo(Offset.zero & size, start, sweep, false)
      ..close();
  }

  @override
  bool shouldReclip(_Sector old) => old.zone != zone;
}
