import 'package:flutter/widgets.dart';
import 'package:lottie/lottie.dart';

import '../theme/loratone_entry_colors.dart';
import '../theme/storia_motion.dart';
import '../theme/storia_spacing.dart';

/// Plays once per app launch while the normal router and services start.
class LaunchSplash extends StatefulWidget {
  const LaunchSplash({super.key, required this.app});

  final Future<Widget> app;
  static const asset = 'assets/lottie/loratone_launch.json';

  @override
  State<LaunchSplash> createState() => _LaunchSplashState();
}

class _LaunchSplashState extends State<LaunchSplash>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this);
  LottieComposition? _logo;
  bool _finished = false;
  bool _removed = false;

  @override
  void initState() {
    super.initState();
    _play();
  }

  Future<void> _play() async {
    try {
      final logo = await AssetLottie(LaunchSplash.asset).load();
      if (!mounted) return;
      setState(() => _logo = logo);
      _controller.duration = logo.duration;
      await _controller.forward().orCancel;
    } on TickerCanceled {
      return;
    } catch (error) {
      // A missing or invalid logo must never prevent entry.
      debugPrint('Could not play launch animation: $error');
    }
    if (mounted) setState(() => _finished = true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return FutureBuilder<Widget>(
      future: widget.app,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          Error.throwWithStackTrace(snapshot.error!, snapshot.stackTrace!);
        }
        final ready = snapshot.hasData;
        final show = !_removed && !(reduceMotion && ready);
        return Stack(
          alignment: Alignment.center,
          fit: StackFit.expand,
          children: [
            ExcludeFocus(
              excluding: show,
              child: ExcludeSemantics(
                excluding: show,
                child: snapshot.data ?? const SizedBox.shrink(),
              ),
            ),
            if (show)
              AnimatedOpacity(
                opacity: ready && _finished ? 0 : 1,
                duration: StoriaMotion.medium,
                onEnd: () => setState(() {
                  _removed = true;
                  _logo = null;
                }),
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
                                      controller: reduceMotion
                                          ? const AlwaysStoppedAnimation(1.0)
                                          : _controller,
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
