import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:lottie/lottie.dart';

import '../../audio/launch_chime.dart'
    if (dart.library.js_interop) '../../audio/launch_chime_web.dart';
import '../theme/loratone_entry_colors.dart';
import '../theme/storia_motion.dart';
import '../theme/storia_spacing.dart';

/// Plays once per app launch while the normal router and services start.
class LaunchSplash extends StatefulWidget {
  const LaunchSplash({
    super.key,
    required this.app,
    this.firstFrame,
    this.chime,
  });

  final Future<Widget> app;
  final LaunchChime? chime;
  static const sound = 'assets/audio/sfx/loratone_chime_v2.mp3';
  final Future<void>? firstFrame;
  // Keep the full letter sequence, smile and final upward glance.
  static const playback = Duration(milliseconds: 2600);
  static const asset = 'assets/lottie/loratone_launch.json';

  @override
  State<LaunchSplash> createState() => _LaunchSplashState();
}

class _LaunchSplashState extends State<LaunchSplash>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _progress = ValueNotifier<double>(0);
  late final _animation = Animation<double>.fromValueListenable(_progress);
  late final Ticker _ticker = createTicker(_tick);
  LottieComposition? _logo;
  Duration _previous = Duration.zero;
  Duration _visible = Duration.zero;
  bool _paintDestination = false;
  bool _finished = false;
  bool _removed = false;
  int _pending = 0;
  Timer? _finalHold;
  Timer? _deadline;
  bool _timedOut = false;

  bool _audioReady = false;
  bool _audioCued = false;
  bool _audioClosed = false;

  Future<void> _prepareChime() async {
    try {
      await widget.chime?.prepare(LaunchSplash.sound);
      _audioReady = true;
    } catch (error) {
      debugPrint('Launch sound unavailable: $error');
    }
  }

  Future<void> _cueChime() async {
    // Never start a late sound over the next screen.
    if (_audioClosed || _audioCued || !_audioReady) return;
    _audioCued = true;
    try {
      await widget.chime?.play();
    } catch (error) {
      debugPrint('Launch sound skipped: $error');
    }
  }

  Future<void> _closeChime() async {
    if (_audioClosed) return;
    _audioClosed = true;
    WidgetsBinding.instance.removeObserver(this);
    try {
      await widget.chime?.dispose();
    } catch (error) {
      debugPrint('Launch sound cleanup: $error');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      unawaited(_closeChime());
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_prepareChime());
    _play();
  }

  Future<void> _play() async {
    try {
      final logo = await AssetLottie(LaunchSplash.asset).load();
      if (!mounted) return;
      setState(() => _logo = logo);
      // Frame zero must be laid out and the native launch window must
      // have a chance to clear before the letters start moving.
      await WidgetsBinding.instance.endOfFrame;
      await widget.firstFrame?.timeout(
        const Duration(seconds: 2),
        onTimeout: () {},
      );
      if (mounted && !_removed) _ticker.start();
    } catch (error) {
      debugPrint('Could not play launch animation: $error');
      unawaited(_closeChime());
      if (mounted) setState(() => _finished = true);
    }
  }

  void _tick(Duration elapsed) {
    final delta = elapsed - _previous;
    _previous = elapsed;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null &&
        state != AppLifecycleState.resumed &&
        !(kIsWeb && state == AppLifecycleState.inactive)) {
      return;
    }
    // A blocked frame or background/resume must not consume the entire reveal.
    const maxStep = Duration(milliseconds: 33);
    _visible += delta > maxStep ? maxStep : delta;
    final moving = _visible - const Duration(milliseconds: 240);
    if (moving.isNegative) return;
    if (!_audioCued && moving < const Duration(milliseconds: 120)) {
      unawaited(_cueChime());
    }
    final progress =
        moving.inMicroseconds / LaunchSplash.playback.inMicroseconds;
    if (progress >= .8) {
      // The eyes settle at frame 121 of 156. The remaining pose is static:
      // paint the destination and let the chime finish without driving frames.
      _ticker.stop();
      _progress.value = 1;
      setState(() => _paintDestination = true);
      _finalHold = Timer(LaunchSplash.playback - moving, () {
        unawaited(_closeChime());
        setState(() => _finished = true);
      });
      return;
    }

    // A 120 Hz screen can request the same 60 fps Lottie frame twice.
    // Quantize before notifying the widget instead of rebuilding it twice.
    _progress.value = _logo!.roundProgress(
      progress,
      frameRate: FrameRate.composition,
    );
  }

  void _pendingChanged(int delta) {
    if (_removed) return;
    _pending += delta;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_removed) setState(() {});
    });
  }

  @override
  void dispose() {
    _finalHold?.cancel();
    _deadline?.cancel();
    unawaited(_closeChime());
    _ticker.dispose();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) unawaited(_closeChime());
    return FutureBuilder<Widget>(
      future: widget.app,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          Error.throwWithStackTrace(snapshot.error!, snapshot.stackTrace!);
        }
        final ready = snapshot.hasData;
        final show = !_removed && !(reduceMotion && ready);
        if (show && ready && _finished && _pending > 0) {
          _deadline ??= Timer(const Duration(seconds: 2), () {
            if (mounted) setState(() => _timedOut = true);
          });
        }
        final reveal = ready && _finished && (_pending == 0 || _timedOut);
        return Stack(
          alignment: Alignment.center,
          fit: StackFit.expand,
          children: [
            ExcludeFocus(
              excluding: show,
              // Let routing, layout and image loading proceed, but avoid
              // painting the entire intro behind an opaque animation.
              child: Offstage(
                offstage: show && !_paintDestination && !_finished,
                child: ExcludeSemantics(
                  excluding: show,
                  child: snapshot.data ?? const SizedBox.shrink(),
                ),
              ),
            ),
            if (show)
              AnimatedOpacity(
                opacity: reveal ? 0 : 1,
                duration: StoriaMotion.medium,
                onEnd: () {
                  if (!reveal) return;
                  _deadline?.cancel();
                  setState(() {
                    _removed = true;
                    _logo = null;
                  });
                },
                child: ColoredBox(
                  color: LoratoneEntryColors.butter,
                  child: Center(
                    child: FractionallySizedBox(
                      widthFactor: .8,
                      heightFactor: .7,
                      child: _logo == null
                          ? null
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              child: SizedBox(
                                width: 440,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Lottie(
                                      composition: _logo!,
                                      frameRate: FrameRate.max,
                                      controller: reduceMotion
                                          ? const AlwaysStoppedAnimation(1.0)
                                          : _animation,
                                      fit: BoxFit.contain,
                                      width: 440,
                                    ),
                                    const SizedBox(height: StoriaSpacing.lg),
                                    Text(
                                      'Books that sound amazing',
                                      textDirection: TextDirection.ltr,
                                      textAlign: TextAlign.center,
                                      style: aquaText(
                                        size: 26,
                                        weight: FontWeight.w700,
                                        color: LoratoneEntryColors.launchText,
                                      ).copyWith(inherit: false),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Marks a full-screen loading placeholder, so a cold launch can hold
/// the finished logo briefly instead of flashing a second loading screen.
class LaunchPending extends StatefulWidget {
  const LaunchPending({super.key, required this.child});
  final Widget child;

  @override
  State<LaunchPending> createState() => _LaunchPendingState();
}

class _LaunchPendingState extends State<LaunchPending> {
  _LaunchSplashState? _splash;

  @override
  void initState() {
    super.initState();
    _splash = context.findAncestorStateOfType<_LaunchSplashState>();
    _splash?._pendingChanged(1);
  }

  @override
  void dispose() {
    _splash?._pendingChanged(-1);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
