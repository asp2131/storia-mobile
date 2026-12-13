import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../audio/audio_engine.dart';
import '../../../../audio/just_audio_player.dart';
import '../../../../audio/page_audio.dart';
import '../../../../core/theme/loratone_entry_colors.dart';
import '../../../../core/widgets/aqua.dart';
import '../../../../data/models.dart';
import '../../../../data/providers.dart';
import '../../../reader/overlay/text_overlay_utils.dart';
import 'intro_preview_illustration.dart';
import 'story_entry_widgets.dart';

class IntroStoryPreview extends ConsumerStatefulWidget {
  const IntroStoryPreview({
    super.key,
    required this.bookId,
    required this.collage,
  });
  final Widget collage;

  final String bookId;

  @override
  ConsumerState<IntroStoryPreview> createState() => IntroStoryPreviewState();
}

class IntroStoryPreviewState extends ConsumerState<IntroStoryPreview>
    with WidgetsBindingObserver {
  AudioEngine? _audio;
  StreamSubscription<AudioSnapshot>? _subscription;
  AudioSnapshot _snapshot = const AudioSnapshot();
  bool _loaded = false;
  bool _busy = false;
  bool _failed = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(IntroStoryPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookId != widget.bookId) unawaited(stop());
  }

  /// Called before every navigation so a preview never plays under the reader.
  Future<void> stop() async {
    _generation++;
    _loaded = false;
    await _audio?.stopAll();
    if (mounted) setState(() => _snapshot = const AudioSnapshot());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(stop());
  }

  @override
  void dispose() {
    _generation++;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_subscription?.cancel());
    _audio?.dispose();
    super.dispose();
  }

  void _playbackFailed(Object error) {
    if (!mounted) return;
    unawaited(stop());
    setState(() => _failed = true);
  }

  Future<void> _toggle(PageData page) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final generation = _generation;
    final engine = _audio ??= AudioEngine(
      playerFactory: JustAudioPlayer.new,
      autoplayPages: false,
    );
    _subscription ??= engine.states.listen((snapshot) {
      if (mounted) setState(() => _snapshot = snapshot);
    });
    try {
      if (!_loaded) {
        await engine.loadPage(page);
        if (!mounted || generation != _generation) return;
        _loaded = true;
      }
      // Raw play futures complete at the end of the track, not at its start.
      unawaited(engine.toggleNarration().catchError(_playbackFailed));
      if ((page.soundscapeUrl ?? '').isNotEmpty) {
        unawaited(engine.toggleSoundscape().catchError(_playbackFailed));
      }
    } catch (error) {
      _playbackFailed(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookAsync = ref.watch(currentBookProvider(widget.bookId));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!_loaded || _failed || !bookAsync.hasValue) widget.collage,
        bookAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => _unavailable(),
          data: (book) {
            final page = book?.pages
                .where(
                  (page) =>
                      (page.narrationUrl ?? '').isNotEmpty &&
                      (page.imageUrl ?? '').isNotEmpty &&
                      (page.narrationTimestamps?.isNotEmpty ?? false),
                )
                .firstOrNull;
            if (book == null || page == null) return _unavailable();
            final timestamps = page.narrationTimestamps!;
            final activeWord = computeActiveWordIndex(
              timestamps,
              _snapshot.narrationPosition,
            );
            final playing = _snapshot.isNarrationPlaying;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_loaded && !_failed)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: AquaWindow(
                      title: book.title,
                      onClose: stop,
                      child: Column(
                        children: [
                          SizedBox(
                            height: 145,
                            width: double.infinity,
                            child: IntroPreviewIllustration(
                              imageUrl: page.imageUrl!,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text.rich(
                            TextSpan(
                              children: [
                                for (var i = 0; i < timestamps.length; i++)
                                  TextSpan(
                                    text: '${timestamps[i].word} ',
                                    style: i == activeWord
                                        ? const TextStyle(
                                            backgroundColor:
                                                LoratoneEntryColors.butter,
                                            color:
                                                LoratoneEntryColors.bluePressed,
                                          )
                                        : null,
                                  ),
                              ],
                            ),
                            style: aquaText(size: 18, weight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: const StadiumBorder(
                      side: BorderSide(color: LoratoneEntryColors.edge),
                    ),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white,
                        LoratoneEntryColors.butter,
                        Colors.white,
                      ],
                    ),
                    shadows: LoratoneEntryColors.shadow,
                  ),
                  child: TextButton(
                    onPressed: _busy ? null : () => _toggle(page),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 17,
                          backgroundColor: LoratoneEntryColors.coral,
                          foregroundColor: Colors.white,
                          child: _busy
                              ? const CircularProgressIndicator()
                              : Icon(
                                  playing
                                      ? CupertinoIcons.pause_fill
                                      : CupertinoIcons.play_fill,
                                  size: 17,
                                ),
                        ),
                        const SizedBox(width: 10),
                        for (final h in [5, 12, 20, 12, 6, 13, 18, 9, 14, 6])
                          Container(
                            width: 3,
                            height: h.toDouble(),
                            margin: const EdgeInsets.only(right: 2),
                            decoration: BoxDecoration(
                              color: LoratoneEntryColors.coral,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _failed
                                ? 'Could not play. Tap to retry.'
                                : playing
                                ? 'Pause story preview'
                                : 'Tap play to hear it',
                            style: aquaText(size: 14, weight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _unavailable() => StoryEntryMessage(
    message: 'The preview could not load. You can still pick a story below.',
    onRetry: () => ref.invalidate(currentBookProvider(widget.bookId)),
  );
}
