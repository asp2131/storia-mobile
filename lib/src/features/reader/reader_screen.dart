import 'dart:async';

import 'package:confetti/confetti.dart';
import 'package:cue/cue.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/storia_colors.dart';
import '../../core/theme/storia_motion.dart';
import '../../core/theme/storia_spacing.dart';
import '../../core/widgets/sketch_border.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../routing/journey/journey_policy.dart';
import '../child/data/child_profile_providers.dart';
import '../gen_ui/data/gen_ui_preferences_provider.dart';
import '../gen_ui/presentation/reader_activity_card.dart';
import '../narration_studio/data/narration_providers.dart';
import '../narration_studio/presentation/narration_voice_sheet.dart';
import 'application/reader_experience_controller.dart';
import 'audio_controls_pill.dart';
import 'celebration/book_celebration_summary.dart';
import 'data/reader_swipe_direction.dart';
import 'domain/reader_capabilities.dart';
import 'illustration_zoom.dart';
import 'liquid_page_clipper.dart';
import 'overlay/text_overlay_utils.dart';
import 'page_like_button.dart';
import 'reader_toolbar.dart';
import 'swipe_up_hint.dart';
import 'runtime/providers/reader_capabilities_provider.dart';
import 'page_renderer.dart';
import 'reader_tilt.dart';
import 'walkthrough/reader_walkthrough.dart';

export 'audio_controls_pill.dart'
    show AudioControlsPill, AudioControlsPillState;

class ReaderScreen extends ConsumerStatefulWidget {
  final String bookId;
  final VoidCallback? onExit;
  final VoidCallback? onFinished;
  final ValueChanged<int>? onPageChanged;

  const ReaderScreen({
    super.key,
    required this.bookId,
    this.onExit,
    this.onFinished,
    this.onPageChanged,
  });

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen>
    with WidgetsBindingObserver {
  final _audioKey = GlobalKey<AudioControlsPillState>();
  final PageController _pageController = PageController();
  final ValueNotifier<bool> _showChromeNotifier = ValueNotifier(true);
  int _turnStartPage = 0;
  Offset? _turnTouch;
  late final ReaderTiltController _tiltController;
  bool _tiltStarted = false;
  late final ConfettiController _confettiController;

  late final ReaderExperienceControllerNotifier _controller;

  /// Book id plus the narration voice it was started with. The reader session
  /// keeps its own copy of the book, so switching voices has to restart it —
  /// the pages are identical apart from their narration urls.
  String? _initializedBookId;
  String? _preloadedManifestBookId;
  String? _resolvedOpeningImage;

  /// The first drag on the opening page retires the swipe hint for this visit.
  Timer? _swipeHintTimer;
  bool _swipeHintReady = false;
  bool _swipeHintDismissed = false;
  bool _walkthroughDismissed = false;

  // Book-finished celebration trigger: swipe forward past the last page.
  final DateTime _openedAt = DateTime.now();
  bool _celebrationTriggered = false;
  double _overscrollAccum = 0;
  static const double _kCelebrationOverscroll = 90;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = ref.read(
      readerExperienceControllerProvider(widget.bookId).notifier,
    );
    _tiltController = ReaderTiltController();
    _confettiController = ConfettiController(
      duration: const Duration(seconds: 3),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_tiltStarted) return;
    _tiltStarted = true;
    _tiltController.start(enabled: !MediaQuery.disableAnimationsOf(context));
  }

  /// Track the finger without competing with PageView or illustration zoom.
  /// Keep the origin through the snap, even after onPageChanged fires.
  bool _handleReaderScroll(ScrollNotification notification, Book book) {
    final metrics = notification.metrics;
    if (notification.depth != 0 || metrics is! PageMetrics) return false;
    if (!_swipeHintDismissed &&
        notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _swipeHintTimer?.cancel();
      setState(() => _swipeHintDismissed = true);
    }
    if (notification is ScrollStartNotification) {
      _turnStartPage = metrics.page?.round() ?? 0;
      _turnTouch = notification.dragDetails?.localPosition;
    } else if (notification is ScrollUpdateNotification) {
      _turnTouch = notification.dragDetails?.localPosition ?? _turnTouch;
    }

    // A deliberate pull past the final page opens the celebration once.
    if (_celebrationTriggered) return false;
    if (notification is ScrollStartNotification ||
        notification is ScrollEndNotification) {
      _overscrollAccum = 0;
      return false;
    }
    // Drag-driven pull beyond the end. Clamping physics (Android, desktop)
    // report it as overscroll; bouncing physics (iOS, macOS, Safari) never
    // do — they move past the end, so count those drag updates instead.
    final pull = switch (notification) {
      OverscrollNotification(:final overscroll, dragDetails: _?) => overscroll,
      ScrollUpdateNotification(
        :final scrollDelta?,
        dragDetails: _?,
        :final metrics,
      )
          when metrics.pixels > metrics.maxScrollExtent =>
        scrollDelta,
      _ => 0.0,
    };

    final lastIndex = book.pages.length - 1;
    final page = metrics.page;
    final atLastPage = page != null && page >= lastIndex - 0.05;
    if (!atLastPage || pull <= 0) return false;

    _overscrollAccum += pull;
    if (_overscrollAccum >= _kCelebrationOverscroll) {
      _triggerCelebration(book);
    }
    return false;
  }

  void _triggerCelebration(Book book) {
    if (_celebrationTriggered || !mounted) return;
    _celebrationTriggered = true;
    if (widget.onFinished case final onFinished?) {
      unawaited(
        _controller.dispatch(
          const ReaderExperienceEnd(reason: 'book_finished'),
        ),
      );
      onFinished();
      return;
    }
    final summary = BookCelebrationSummary.fromBook(
      book,
      timeRead: DateTime.now().difference(_openedAt),
    );
    context.push(JourneyRoutes.bookCelebration, extra: summary);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    unawaited(_controller.handleLifecycleState(state));
  }

  @override
  void dispose() {
    _swipeHintTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(
      _controller.dispatch(const ReaderExperienceEnd(reason: 'screen_dispose')),
    );
    _showChromeNotifier.dispose();
    _tiltController.dispose();
    _pageController.dispose();
    _confettiController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final capabilities = ref.watch(readerCapabilitiesProvider);
    final turns = ref.watch(pageTurnSettingsProvider);
    final useLiquid = turns.liquid && !MediaQuery.disableAnimationsOf(context);
    final bookAsync = capabilities.allowsParentNarration
        ? ref.watch(readerBookProvider(widget.bookId))
        : ref.watch(currentBookProvider(widget.bookId));
    final selectedTrackId = capabilities.allowsParentNarration
        ? ref.watch(narrationTrackSelectionProvider(widget.bookId))
        : null;
    final c = _controller;
    final state = ref.watch(readerExperienceControllerProvider(widget.bookId));
    final walkthroughSeen = capabilities.allowsSpeech
        ? ref.watch(readerWalkthroughSeenProvider).valueOrNull
        : true;

    ref.listen<ReaderExperienceState>(
      readerExperienceControllerProvider(widget.bookId),
      (previous, next) {
        if (previous == null) return;
        if (!_swipeHintDismissed &&
            !_swipeHintReady &&
            next.readerState.activePageIndex == 0 &&
            !previous.readerState.narrationCompleted &&
            next.readerState.narrationCompleted) {
          _swipeHintTimer?.cancel();
          setState(() => _swipeHintReady = true);
        }
        final wasCelebrating = previous.readerState.showCelebration;
        final isCelebrating = next.readerState.showCelebration;
        if (isCelebrating && !wasCelebrating) {
          _confettiController.play();
        }
      },
    );

    return Scaffold(
      backgroundColor: StoriaColors.readerBackground,
      body: bookAsync.when(
        data: (book) {
          if (book == null) {
            return const Center(child: Text('Book not found'));
          }

          if (book.pages.isEmpty) {
            return const Center(child: Text('No pages in this book'));
          }

          final startKey = '${book.id}:${selectedTrackId ?? 'default'}';
          if (_initializedBookId != startKey) {
            final isVoiceSwitch =
                _initializedBookId != null &&
                _initializedBookId!.startsWith('${book.id}:');
            // A voice switch resumes on the page the reader is already on;
            // opening the book always starts at the beginning.
            final startIndex = isVoiceSwitch
                ? state.readerState.activePageIndex.clamp(
                    0,
                    book.pages.length - 1,
                  )
                : 0;
            if (!isVoiceSwitch) {
              _swipeHintTimer?.cancel();
              _swipeHintReady = false;
              _swipeHintDismissed = false;
              if (book.pages.length > 1) {
                _swipeHintTimer = Timer(const Duration(seconds: 20), () {
                  setState(() => _swipeHintReady = true);
                });
              }
            }
            _initializedBookId = startKey;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              // Opening a book always starts at page 0, which also resets any
              // page index a surviving reader controller or the singleton
              // session retained from a prior visit, so the physical PageView
              // and the logical active page agree.
              c.dispatch(
                ReaderExperienceStart(book: book, initialPageIndex: startIndex),
              );
            });
          }

          final activeIndex = state.readerState.activePageIndex.clamp(
            0,
            book.pages.length - 1,
          );
          final activePage = book.pages[activeIndex];
          // Give the opening picture priority over page two and word clips.
          final openingImage = book.pages.first.imageUrl;
          final opening = activeIndex == 0 &&
              openingImage != null &&
              openingImage.isNotEmpty &&
              _resolvedOpeningImage != openingImage;

          if (!opening &&
              capabilities.allowsWordHelp &&
              _preloadedManifestBookId != book.id) {
            _preloadedManifestBookId = book.id;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              ref.read(bookManifestProvider(book.id).future);
            });
          }

          final wordHelpSnapshot = state.wordHelpSnapshot;
          final hasNarration = (activePage.narrationUrl ?? '').isNotEmpty;
          final hasSoundscape = (activePage.soundscapeUrl ?? '').isNotEmpty;

          final likeButton = PageLikeButton(
            // Guest and sample readers must not touch account providers.
            childId: capabilities.access == ReaderAccess.catalog
                ? ref.watch(activeChildProfileIdProvider)
                : null,
            bookId: book.id,
            pageId: activePage.id,
            pageNumber: activePage.pageNumber,
            trackAnalytics: capabilities.allowsAnalytics,
            countGuestLikes: capabilities.access == ReaderAccess.guest,
            repeatable: capabilities.access == ReaderAccess.catalog,
          );
          return NotificationListener<ScrollNotification>(
            onNotification: (notification) =>
                _handleReaderScroll(notification, book),
            child: Stack(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  excludeFromSemantics: true,
                  onTap: () =>
                      _showChromeNotifier.value = !_showChromeNotifier.value,
                  child: PageView.builder(
                    controller: _pageController,
                    scrollDirection: turns.direction,
                    // Keep one adjacent viewport ready before the next swipe.
                    // The virtualization window below bounds decoded pages.
                    allowImplicitScrolling: !opening,
                    itemCount: book.pages.length,
                    onPageChanged: (index) {
                      unawaited(c.dispatch(ReaderExperiencePageChanged(index)));
                      widget.onPageChanged?.call(index);
                    },
                    itemBuilder: (context, index) {
                      final isInVirtualizationWindow =
                          (index - activeIndex).abs() <= 1;
                      if (!isInVirtualizationWindow) {
                        return const SizedBox.shrink();
                      }

                      final page = book.pages[index];

                      final pageRenderer = _NarrationWordBuilder(
                        position: c.narrationPositionListenable,
                        timestamps: page.narrationTimestamps,
                        builder: (context, narrationPosition) {
                          return PageRenderer(
                            page: page,
                            onImageResolved: opening && index == 0
                                ? () => setState(
                                    () => _resolvedOpeningImage = openingImage,
                                  )
                                : null,
                            tiltOffsetListenable: _tiltController,
                            narrationPosition: narrationPosition,
                            isActive: index == activeIndex,
                            spokenWordIndices:
                                state.readerState.spokenWordIndices,
                            tappedWordIndex: wordHelpSnapshot.activeWordIndex,
                            tappedWordHighlightParts:
                                wordHelpSnapshot.highlightParts,
                            activeTappedWordHighlightPartIndex:
                                wordHelpSnapshot.activeHighlightPartIndex,
                            onWordTap: capabilities.allowsWordHelp
                                ? (word, globalIndex) {
                                    unawaited(
                                      c.dispatch(
                                        ReaderExperienceWordTapped(
                                          word: word,
                                          globalIndex: globalIndex,
                                          pageIndex: index,
                                        ),
                                      ),
                                    );
                                  }
                                : null,
                            onWordLongPress: capabilities.allowsWordHelp
                                ? (word, globalIndex) {
                                    unawaited(
                                      c.dispatch(
                                        ReaderExperienceWordLongPressed(
                                          word: word,
                                          globalIndex: globalIndex,
                                          pageIndex: index,
                                        ),
                                      ),
                                    );
                                  }
                                : null,
                          );
                        },
                      );

                      final content = RepaintBoundary(
                        child: (page.imageUrl ?? '').isEmpty
                            ? pageRenderer
                            : IllustrationZoom(
                                key: ValueKey(page.id),
                                active: index == activeIndex,
                                child: pageRenderer,
                              ),
                      );
                      // Native paging needs no per-frame builds, clips or overdraw.
                      if (!useLiquid) return content;

                      return ListenableBuilder(
                        listenable: _pageController,
                        child: content,
                        builder: (context, child) {
                          final offset = (_pageController.page ?? 0) - index;
                          return LiquidPageTransition(
                            direction: _pageController.position.axisDirection,
                            offset: offset,
                            turningBack: index <= _turnStartPage,
                            touch: _turnTouch,
                            child: child!,
                          );
                        },
                      );
                    },
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: _showChromeNotifier,
                  builder: (context, showChrome, child) {
                    return IgnorePointer(
                      ignoring: !showChrome,
                      // TODO(STO-13): CueFlexibleSpaceBar needs a SliverAppBar +
                      // CustomScrollView reader refactor; keep Stack chrome for now.
                      child: Cue.onToggle(
                        debugLabel: 'reader-top-bar-chrome',
                        toggled: showChrome,
                        motion: const CueMotion.curved(
                          StoriaMotion.quick,
                          curve: StoriaMotion.emphasized,
                        ),
                        acts: const [.fadeIn()],
                        child: ReaderToolbar(
                          likeButton: likeButton,
                          onSelectPage: _pageController.jumpToPage,
                          book: book,
                          activePageNumber: activePage.pageNumber,
                          onClose:
                              widget.onExit ??
                              () => Navigator.of(context).maybePop(),
                          onReaderSettingsTap: () => _showReaderSettings(
                            context,
                            c,
                            state.readerState.narrationVolume,
                            state.readerState.soundscapeVolume,
                          ),
                        ),
                      ),
                    );
                  },
                ),
                if (capabilities.allowsActivities &&
                    ref.watch(storySparksEnabledProvider))
                  ReaderActivityPromptOverlay(
                    bookId: book.id,
                    pageIndex: activeIndex,
                    isNarrationPlaying: state.readerState.isNarrationPlaying,
                    narrationPositionListenable: c.narrationPositionListenable,
                    narrationTimestamps: activePage.narrationTimestamps,
                    onActivityShown: () => unawaited(
                      c.dispatch(const ReaderExperienceActivityShown()),
                    ),
                    onActivityDismissed: () => unawaited(
                      c.dispatch(const ReaderExperienceActivityDismissed()),
                    ),
                  ),
                if (turns.direction == Axis.vertical &&
                    activeIndex == 0 &&
                    book.pages.length > 1 &&
                    _swipeHintReady &&
                    !_swipeHintDismissed &&
                    (walkthroughSeen == true || _walkthroughDismissed))
                  const SwipeUpHint(),
                AudioControlsPill(
                  key: _audioKey,
                  voiceChip: capabilities.allowsParentNarration
                      ? NarrationVoiceChip(
                          bookId: widget.bookId,
                          onTap: () => unawaited(
                            showNarrationVoiceSheet(
                              context,
                              bookId: widget.bookId,
                            ),
                          ),
                        )
                      : null,
                  hasNarration: hasNarration,
                  hasSoundscape: hasSoundscape,
                  allowsPractice: capabilities.allowsSpeech,
                  isNarrationPlaying: state.readerState.isNarrationPlaying,
                  isSoundscapePlaying: state.readerState.isSoundscapePlaying,
                  isPracticeActive: state.readerState.isPracticeMode,
                  isListening: state.readerState.isListening,
                  isVisible: true,
                  showGrip: true,
                  onToggleNarration: () =>
                      c.dispatch(const ReaderExperienceToggleNarration()),
                  onToggleSoundscape: () =>
                      c.dispatch(const ReaderExperienceToggleSoundscape()),
                  onTogglePractice: () =>
                      c.dispatch(const ReaderExperienceTogglePractice()),
                ),
                Align(
                  alignment: Alignment.topCenter,
                  child: ConfettiWidget(
                    confettiController: _confettiController,
                    blastDirectionality: BlastDirectionality.explosive,
                    numberOfParticles: 30,
                    gravity: 0.1,
                    emissionFrequency: 0.05,
                    colors: const [
                      Color(0xFFF59E0B),
                      Color(0xFF14B8A6),
                      Color(0xFF8A80CC),
                      Color(0xFFEC4899),
                      Color(0xFF34D399),
                    ],
                  ),
                ),
                // Load celebration media only when visible. Image.asset streams
                // GIF frames instead of eagerly decoding the entire animation
                // while the reader is trying to turn pages.
                if (state.showCelebrationGif)
                  Positioned(
                    right: 16,
                    bottom: MediaQuery.paddingOf(context).bottom + 100,
                    width: 160,
                    child: IgnorePointer(
                      child: Image.asset(
                        'assets/gifs/green_screen.gif',
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                if (walkthroughSeen == false && !_walkthroughDismissed)
                  ReaderWalkthrough(
                    onComplete: () =>
                        setState(() => _walkthroughDismissed = true),
                  ),
              ],
            ),
          );
        },
        loading: () => const _ReaderLoadingState(),
        error: (error, _) => _ReaderErrorState(
          error: '$error',
          onRetry: () {
            _initializedBookId = null;
            _preloadedManifestBookId = null;
            ref.invalidate(currentBookProvider(widget.bookId));
            if (capabilities.allowsParentNarration) {
              ref.invalidate(bookNarrationTracksProvider(widget.bookId));
            }
          },
        ),
      ),
    );
  }

  void _showReaderSettings(
    BuildContext context,
    ReaderExperienceControllerNotifier controller,
    double narrationVolume,
    double soundscapeVolume,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: StoriaColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      builder: (ctx) {
        return Theme(
          data: buildAppTheme(),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: _ReaderSettingsSheet(
                resetDial: () => _audioKey.currentState?.resetPosition(),
                controller: controller,
                allowsActivities: ref
                    .read(readerCapabilitiesProvider)
                    .allowsActivities,
                initialNarrationVolume: narrationVolume,
                initialSoundscapeVolume: soundscapeVolume,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Rebuilds [builder] only when narration moves onto a different word.
///
/// The position stream ticks far more often than the highlighted word changes,
/// and each rebuild re-lays-out the whole page overlay.
class _NarrationWordBuilder extends StatefulWidget {
  const _NarrationWordBuilder({
    required this.position,
    required this.timestamps,
    required this.builder,
  });

  final ValueListenable<Duration> position;
  final List<WordTimestamp>? timestamps;
  final Widget Function(BuildContext context, Duration position) builder;

  @override
  State<_NarrationWordBuilder> createState() => _NarrationWordBuilderState();
}

class _NarrationWordBuilderState extends State<_NarrationWordBuilder> {
  late Duration _position;
  late int _wordIndex;

  @override
  void initState() {
    super.initState();
    _sync();
    widget.position.addListener(_onTick);
  }

  @override
  void didUpdateWidget(covariant _NarrationWordBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.position != widget.position) {
      oldWidget.position.removeListener(_onTick);
      widget.position.addListener(_onTick);
    }
    _sync();
  }

  @override
  void dispose() {
    widget.position.removeListener(_onTick);
    super.dispose();
  }

  void _sync() {
    _position = widget.position.value;
    _wordIndex = computeActiveWordIndex(widget.timestamps, _position);
  }

  void _onTick() {
    final position = widget.position.value;
    final wordIndex = computeActiveWordIndex(widget.timestamps, position);
    if (wordIndex == _wordIndex) return;
    setState(() {
      _position = position;
      _wordIndex = wordIndex;
    });
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _position);
}

class _ReaderSettingsSheet extends ConsumerStatefulWidget {
  final ReaderExperienceControllerNotifier controller;
  final double initialNarrationVolume;
  final double initialSoundscapeVolume;

  final bool allowsActivities;
  final VoidCallback resetDial;
  const _ReaderSettingsSheet({
    required this.resetDial,
    required this.controller,
    required this.initialNarrationVolume,
    required this.initialSoundscapeVolume,
    required this.allowsActivities,
  });

  @override
  ConsumerState<_ReaderSettingsSheet> createState() =>
      _ReaderSettingsSheetState();
}

class _ReaderSettingsSheetState extends ConsumerState<_ReaderSettingsSheet> {
  late double _narrationVolume;
  late double _soundscapeVolume;

  @override
  void initState() {
    super.initState();
    _narrationVolume = widget.initialNarrationVolume;
    _soundscapeVolume = widget.initialSoundscapeVolume;
  }

  void _setNarrationVolume(double value) {
    setState(() => _narrationVolume = value);
    unawaited(
      widget.controller.dispatch(ReaderExperienceSetNarrationVolume(value)),
    );
  }

  void _setSoundscapeVolume(double value) {
    setState(() => _soundscapeVolume = value);
    unawaited(
      widget.controller.dispatch(ReaderExperienceSetSoundscapeVolume(value)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 46,
              height: 5,
              decoration: BoxDecoration(
                color: const Color(0xFFD7D7D2),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Reader settings',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: StoriaSpacing.lg),
          Text(
            'Swipe direction',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: StoriaSpacing.sm),
          SegmentedButton<Axis>(
            expandedInsets: EdgeInsets.zero,
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: Axis.vertical,
                icon: Icon(Icons.swap_vert_rounded),
                label: Text('Vertical'),
              ),
              ButtonSegment(
                value: Axis.horizontal,
                icon: Icon(Icons.swap_horiz_rounded),
                label: Text('Horizontal'),
              ),
            ],
            selected: {ref.watch(pageTurnSettingsProvider).direction},
            onSelectionChanged: (selection) => unawaited(
              ref
                  .read(pageTurnSettingsProvider.notifier)
                  .update(direction: selection.single),
            ),
            style: SegmentedButton.styleFrom(
              foregroundColor: StoriaColors.ink,
              backgroundColor: Colors.white,
              selectedBackgroundColor: StoriaColors.ink,
              selectedForegroundColor: StoriaColors.paperRaised,
              side: const BorderSide(color: StoriaColors.line),
              padding: const EdgeInsets.symmetric(horizontal: StoriaSpacing.xs),
            ),
          ),
          if (!MediaQuery.disableAnimationsOf(context)) ...[
            const SizedBox(height: StoriaSpacing.sm),
            SwitchListTile.adaptive(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: StoriaSpacing.xs,
              ),
              title: Text(
                'Liquid page turns',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              value: ref.watch(pageTurnSettingsProvider).liquid,
              onChanged: (enabled) => unawaited(
                ref
                    .read(pageTurnSettingsProvider.notifier)
                    .update(liquid: enabled),
              ),
            ),
          ],
          const SizedBox(height: StoriaSpacing.sm),
          Text('Audio Mix', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: StoriaSpacing.sm),
          _VolumeRow(
            icon: Icons.record_voice_over_rounded,
            label: 'Narration',
            semanticsLabel: 'Narration volume',
            value: _narrationVolume,
            onChanged: _setNarrationVolume,
          ),
          const SizedBox(height: 14),
          _VolumeRow(
            icon: Icons.surround_sound_rounded,
            label: 'Ambience',
            semanticsLabel: 'Ambience volume',
            value: _soundscapeVolume,
            onChanged: _setSoundscapeVolume,
          ),
          TextButton.icon(
            onPressed: () {
              widget.resetDial();
              Navigator.pop(context);
            },
            icon: const Icon(Icons.restart_alt_rounded),
            label: const Text('Reset dial position'),
          ),
          const SizedBox(height: 14),
          if (widget.allowsActivities)
            _ToggleRow(
              icon: Icons.auto_awesome_rounded,
              label: 'Story Sparks',
              description: 'Playful activity cards that pop up while reading.',
              semanticsLabel: 'Story Sparks activity cards',
              value: ref.watch(storySparksEnabledProvider),
              onChanged: (enabled) => unawaited(
                ref
                    .read(genUiPreferencesNotifierProvider)
                    .setStorySparksEnabled(enabled),
              ),
            ),
        ],
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String description;
  final String semanticsLabel;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ToggleRow({
    required this.icon,
    required this.label,
    required this.description,
    required this.semanticsLabel,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: const ShapeDecoration(
        color: Colors.white,
        shape: SketchBorderShape(
          side: BorderSide(color: StoriaColors.line, width: 1.1),
          radiusScale: 0.82,
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: StoriaColors.inkMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: StoriaColors.inkMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Semantics(
            label: semanticsLabel,
            toggled: value,
            child: Switch.adaptive(
              value: value,
              activeThumbColor: StoriaColors.dustyPinkStrong,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _VolumeRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final double value;
  final String semanticsLabel;
  final ValueChanged<double> onChanged;

  const _VolumeRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.semanticsLabel,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: const ShapeDecoration(
        color: Colors.white,
        shape: SketchBorderShape(
          side: BorderSide(color: StoriaColors.line, width: 1.1),
          radiusScale: 0.82,
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: StoriaColors.inkMuted),
          const SizedBox(width: 10),
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w900),
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              ),
              child: Semantics(
                label: semanticsLabel,
                value: '${(value * 100).round()} percent',
                hint: 'Adjust $label volume',
                child: Slider(
                  value: value.clamp(0.0, 1.0),
                  min: 0,
                  max: 1,
                  activeColor: StoriaColors.dustyPinkStrong,
                  onChanged: onChanged,
                ),
              ),
            ),
          ),
          Text(
            '${(value * 100).round()}%',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(fontWeight: FontWeight.w900),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Loading / error states
// =============================================================================

class _ReaderLoadingState extends StatelessWidget {
  const _ReaderLoadingState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(color: Color(0xFF8A80CC)),
          const SizedBox(height: 14),
          Text(
            'Opening your story...',
            style: Theme.of(context).textTheme.bodyLarge
                ?.copyWith(color: const Color(0xFFC5CBD8)),
          ),
        ],
      ),
    );
  }
}

class _ReaderErrorState extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;

  const _ReaderErrorState({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.sentiment_dissatisfied_outlined,
              size: 52,
              color: Color(0xFF8A80CC),
            ),
            const SizedBox(height: 16),
            Text(
              'Something went wrong',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              error,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: const Color(0xFFD4D8E0)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF8A80CC),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
