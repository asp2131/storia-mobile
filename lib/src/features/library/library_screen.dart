import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/loratone_library_colors.dart';
import '../../core/theme/storia_spacing.dart';
import '../../core/theme/loratone_entry_colors.dart';
import '../../core/widgets/launch_splash.dart';
import '../../core/widgets/aqua.dart';
import '../../core/widgets/parental_gate.dart';
import '../../data/analytics_repository.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../child/data/child_profile_providers.dart';
import '../reader/data/reading_checkpoint_provider.dart';
import '../reader/domain/reading_checkpoint.dart';
import '../offline/offline_providers.dart';
import '../offline/offline_save_chip.dart';
import 'library_providers.dart';
import '../../core/media/reader_media_source.dart';

const _kCloudReader = 'assets/images/library/cloud_reader.png';
const _kDuo = 'assets/images/library/duo.png';

enum _LibraryTab { library, shelf }

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  _LibraryTab _tab = _LibraryTab.library;

  Future<void> _openBook(String bookId) async {
    unawaited(
      ref
          .read(analyticsRepositoryProvider)
          .track(AnalyticsEventType.libraryBookOpened, bookId: bookId),
    );
    await context.push('/reader/$bookId');
    // Progress changed while reading; reload the hero and shelf.
    ref
      ..invalidate(readingContinuationProvider)
      ..invalidate(libraryShelfProvider);
  }

  Future<void> _openParents() async {
    final passed = await ParentalGate.verify(context);
    if (!mounted || !passed) return;
    context.push('/settings');
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(libraryCatalogProvider);
    // Back online: swap saved-only books for the full catalog and resume any
    // save that stopped.
    ref.listen(connectivityProvider, (_, next) {
      final online =
          next.valueOrNull?.any((r) => r != ConnectivityResult.none) ?? false;
      if (!online) return;
      final catalog = ref.read(libraryCatalogProvider);
      if (catalog.hasError || (catalog.valueOrNull?.offline ?? false)) {
        ref.invalidate(libraryCatalogProvider);
      }
      ref.read(offlineDownloadsProvider.notifier).retryFailed();
    });

    final shade = LibraryShade.of(context);
    final dark = identical(shade, LibraryShade.dark);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Status bar icons stay readable when the mode differs from the device.
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: shade.paper,
        body: DefaultTextStyle.merge(
          style: TextStyle(color: shade.ink),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                AquaPaper(
                  color: shade.surface,
                  child: AquaTitle(
                    _tab == _LibraryTab.library ? 'Library' : 'My shelf',
                    color: shade.ink,
                    trailing: const _AppearanceButton(),
                  ),
                ),
                Expanded(
                  child: catalogAsync.when(
                    data: (catalog) => switch (_tab) {
                      _LibraryTab.library => _LibraryHome(
                        books: catalog.books,
                        offline: catalog.offline,
                        onOpenBook: _openBook,
                      ),
                      _LibraryTab.shelf => _ShelfView(
                        books: catalog.books,
                        onOpenBook: _openBook,
                      ),
                    },
                    loading: () => const LaunchPending(
                      child: Center(
                        child: CircularProgressIndicator(
                          color: LoratoneLibraryColors.orange,
                        ),
                      ),
                    ),
                    error: (_, __) => _LibraryMessage(
                      title: 'Our books could not load',
                      body: 'Check your connection and try again.',
                      actionLabel: 'Try again',
                      onAction: () => ref.invalidate(libraryCatalogProvider),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: AquaPaper(
          color: shade.surface,
          child: SafeArea(
            top: false,
            child: _TabBar(
              active: _tab,
              onLibrary: () => setState(() => _tab = _LibraryTab.library),
              onShelf: () => setState(() => _tab = _LibraryTab.shelf),
              onParents: _openParents,
            ),
          ),
        ),
      ),
    );
  }
}

class _AppearanceButton extends ConsumerWidget {
  const _AppearanceButton();

  static const _options = [
    (ThemeMode.system, 'Automatic', CupertinoIcons.circle_lefthalf_fill),
    (ThemeMode.light, 'Light', CupertinoIcons.sun_max),
    (ThemeMode.dark, 'Dark', CupertinoIcons.moon),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    return PopupMenuButton<ThemeMode>(
      tooltip: 'Appearance',
      initialValue: mode,
      onSelected: ref.read(themeModeProvider.notifier).choose,
      icon: Icon(
        _options.firstWhere((o) => o.$1 == mode).$3,
        size: 20,
        color: LibraryShade.of(context).ink,
      ),
      itemBuilder: (_) => [
        for (final (value, label, icon) in _options)
          PopupMenuItem(
            value: value,
            child: Row(
              children: [
                Icon(icon, size: 20),
                const SizedBox(width: StoriaSpacing.md),
                Expanded(child: Text(label)),
                if (value == mode)
                  const Icon(CupertinoIcons.check_mark, size: 18),
              ],
            ),
          ),
      ],
    );
  }
}

class _LibraryHome extends ConsumerStatefulWidget {
  const _LibraryHome({
    required this.books,
    required this.onOpenBook,
    this.offline = false,
  });

  /// No network: [books] are the saved books only.
  final bool offline;

  final List<Book> books;
  final ValueChanged<String> onOpenBook;

  @override
  ConsumerState<_LibraryHome> createState() => _LibraryHomeState();
}

class _LibraryHomeState extends ConsumerState<_LibraryHome> {
  final _searchController = TextEditingController();
  bool _searching = false;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) {
        _searchController.clear();
        _query = '';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final books = widget.books;
    final childName = ref
        .watch(activeChildProfileProvider)
        .valueOrNull
        ?.displayName;
    final continuation = ref.watch(readingContinuationProvider).valueOrNull;
    final query = _query.trim().toLowerCase();
    final results = query.isEmpty
        ? books
        : books
              .where(
                (b) =>
                    b.title.toLowerCase().contains(query) ||
                    (b.author ?? '').toLowerCase().contains(query),
              )
              .toList();
    // getPublishedBooks returns the newest books first.
    final newest = books.take(8).toList();
    final coverWidth = ((MediaQuery.sizeOf(context).width - 68) / 3).clamp(
      85.0,
      145.0,
    );

    return ListView(
      padding: const EdgeInsets.only(bottom: StoriaSpacing.xl),
      children: [
        AquaPaper(
          color: LibraryShade.of(context).surface,
          child: _Header(
            childName: childName,
            searching: _searching,
            searchController: _searchController,
            onSearchChanged: (value) => setState(() => _query = value),
            onSearchToggle: _toggleSearch,
          ),
        ),
        const Divider(height: 1, color: LoratoneEntryColors.edge),
        const SizedBox(height: 16),
        if (widget.offline) const _OfflineBanner(),
        if (books.isEmpty)
          const _LibraryMessage(
            title: 'New books are on the way',
            body: 'Check back soon.',
          )
        else if (_searching) ...[
          if (results.isEmpty)
            _LibraryMessage(
              title: 'No books match "${_query.trim()}"',
              body: 'Try another word.',
            )
          else
            _BookGrid(books: results, onOpenBook: widget.onOpenBook),
        ] else ...[
          _Hero(
            books: books,
            continuation: continuation,
            onOpenBook: widget.onOpenBook,
          ),
          const _SectionTitle('New books'),
          // No fixed row height: the row takes its tallest tile's height,
          // so two-line titles fit at any system font size.
          // ponytail: builds all 8 tiles eagerly; fine at take(8).
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, book) in newest.indexed) ...[
                  if (i > 0) const SizedBox(width: 14),
                  SizedBox(
                    width: coverWidth,
                    child: _BookTile(
                      book: book,
                      coverHeight: coverWidth * 4 / 3,
                      onTap: () => widget.onOpenBook(book.id),
                    ),
                  ),
                ],
              ],
            ),
          ),

          const _SectionTitle('All books'),
          _BookGrid(books: books, onOpenBook: widget.onOpenBook),
          if (!widget.offline) const _ComicsBanner(),
          if (widget.offline)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
              child: Text(
                "More books when you're back online.",
                textAlign: TextAlign.center,
                style: libraryBody(
                  size: 13,
                  color: LibraryShade.of(context).inkMuted,
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner();

  @override
  Widget build(BuildContext context) {
    final shade = LibraryShade.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: shade.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: LoratoneLibraryColors.cardShadow,
        ),
        child: Row(
          children: [
            Icon(Icons.wifi_off_rounded, color: shade.accent, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'No wifi. Your saved books are ready.',
                style: libraryBody(size: 14, weight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.childName,
    required this.searching,
    required this.searchController,
    required this.onSearchChanged,
    required this.onSearchToggle,
  });

  final String? childName;
  final bool searching;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onSearchToggle;

  @override
  Widget build(BuildContext context) {
    final name = childName?.trim() ?? '';
    final shade = LibraryShade.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
      child: Row(
        children: [
          const CoralHead(),
          const SizedBox(width: 10),
          Expanded(
            child: searching
                ? TextField(
                    controller: searchController,
                    autofocus: true,
                    onChanged: onSearchChanged,
                    style: libraryBody(
                      size: 16,
                      weight: FontWeight.w700,
                      color: shade.ink,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Find a book',
                      hintStyle: libraryBody(size: 16, color: shade.inkMuted),
                      filled: true,
                      fillColor: shade.surface,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name.isEmpty ? 'Hi there!' : 'Hi, $name!',
                        style: libraryDisplay(
                          size: 22,
                          weight: FontWeight.w800,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        "Headphones on? Let's go.",
                        style: libraryBody(size: 13, color: shade.inkMuted),
                      ),
                    ],
                  ),
          ),
          const SizedBox(width: 10),
          _RoundButton(
            tooltip: searching ? 'Close search' : 'Search books',
            icon: searching ? CupertinoIcons.xmark : CupertinoIcons.search,
            onPressed: onSearchToggle,
          ),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.books,
    required this.continuation,
    required this.onOpenBook,
  });

  final List<Book> books;
  final ReadingCheckpoint? continuation;
  final ValueChanged<String> onOpenBook;

  @override
  Widget build(BuildContext context) {
    final checkpoint = continuation;
    final resumed = checkpoint == null
        ? null
        : books.where((b) => b.id == checkpoint.bookId).firstOrNull;
    final book = resumed ?? books.first;
    final isResume = resumed != null && !checkpoint!.completed;
    final progress = isResume && book.pageCount > 0
        ? ((checkpoint.pageIndex + 1) / book.pageCount).clamp(0.0, 1.0)
        : 0.0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      // The pastel card keeps dark ink in dark mode too.
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: LoratoneLibraryColors.ink),
        child: Stack(
          children: [
            Semantics(
              button: true,
              label:
                  "${isResume ? 'Keep listening' : 'Start listening'}: ${book.title}",
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () => onOpenBook(book.id),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        LoratoneEntryColors.blush,
                        LoratoneEntryColors.butter,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: LoratoneEntryColors.line),
                    boxShadow: LoratoneEntryColors.shadow,
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                          width: 92,
                          height: 124,
                          child: _CoverArt(
                            book: book,
                            tint: LoratoneEntryColors.butter,
                            fallbackAsset: _kCloudReader,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isResume ? 'Keep listening' : 'Start listening',
                              style: libraryBody(size: 12),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              book.title,
                              style: libraryDisplay(size: 20),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              isResume
                                  ? 'Page ${checkpoint.pageIndex + 1} of ${book.pageCount}'
                                  : 'Read aloud with music',
                              style: libraryBody(size: 12),
                            ),
                            if (isResume) ...[
                              const SizedBox(height: 6),
                              _ProgressBar(value: progress),
                            ],
                            const SizedBox(height: 10),
                            Container(
                              decoration: const ShapeDecoration(
                                shape: StadiumBorder(
                                  side: BorderSide(
                                    color: LoratoneEntryColors.edge,
                                  ),
                                ),
                                gradient: LoratoneEntryColors.silver,
                                shadows: LoratoneEntryColors.shadow,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 7,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    CupertinoIcons.play_fill,
                                    size: 14,
                                    color: LoratoneEntryColors.ink,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      isResume ? 'Resume' : 'Play',
                                      style: libraryBody(
                                        size: 13,
                                        weight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(left: 12, top: 12, child: OfflineSaveChip(book: book)),
          ],
        ),
      ),
    );
  }
}

class _ComicsBanner extends ConsumerStatefulWidget {
  const _ComicsBanner();

  @override
  ConsumerState<_ComicsBanner> createState() => _ComicsBannerState();
}

class _ComicsBannerState extends ConsumerState<_ComicsBanner> {
  static final _learnMoreUri = Uri.parse('https://loratone.com/hat-trickster');

  // Minutes are the smallest unit shown, so a 30 s tick is plenty.
  late final Timer _ticker = Timer.periodic(
    const Duration(seconds: 30),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _ticker;
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  Future<void> _learnMore() async {
    final launched = await launchUrl(
      _learnMoreUri,
      mode: LaunchMode.externalApplication,
    );
    if (!mounted || launched) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Could not open the link.')));
  }

  @override
  Widget build(BuildContext context) {
    // Local midnight, so the countdown hits zero on the kid's own launch day.
    final launch = ref.watch(comicsLaunchProvider);
    final left = launch?.difference(ref.watch(libraryClockProvider)());
    final launched = left != null && left <= Duration.zero;
    final muted = LoratoneLibraryColors.paper.withValues(alpha: 0.85);

    return Container(
      margin: const EdgeInsets.only(top: 26),
      color: LoratoneLibraryColors.navy,
      padding: const EdgeInsets.fromLTRB(20, 20, 0, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Pill(
                    label: launched
                        ? 'Out now'
                        : launch == null
                        ? 'In the works'
                        : 'Coming ${_monthDay(launch)}',
                    background: LoratoneLibraryColors.yellow,
                    foreground: LoratoneLibraryColors.ink,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    launched ? 'Comics are here' : 'Comics are coming',
                    style: libraryDisplay(color: LoratoneLibraryColors.paper),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Loratone Originals with their own soundtracks.',
                    style: libraryBody(size: 13, color: muted),
                  ),
                  if (left != null && !launched) ...[
                    const SizedBox(height: 14),
                    _Countdown(left: left),
                  ],
                  const SizedBox(height: 14),
                  TextButton(
                    onPressed: _learnMore,
                    style: TextButton.styleFrom(
                      foregroundColor: LoratoneLibraryColors.yellow,
                      minimumSize: const Size(44, 44),
                      padding: EdgeInsets.zero,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            'Learn more',
                            style: libraryDisplay(
                              size: 16,
                              weight: FontWeight.w800,
                              color: LoratoneLibraryColors.yellow,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(CupertinoIcons.arrow_right, size: 18),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          ExcludeSemantics(
            child: Image.asset(
              _kDuo,
              width: MediaQuery.sizeOf(context).width * .30,
              height: 170,
              fit: BoxFit.contain,
            ),
          ),
        ],
      ),
    );
  }
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _monthDay(DateTime d) => '${_months[d.month - 1]} ${d.day}';

class _Countdown extends StatelessWidget {
  const _Countdown({required this.left});

  final Duration left;

  @override
  Widget build(BuildContext context) {
    final units = [
      (left.inDays, 'days'),
      (left.inHours % 24, 'hrs'),
      (left.inMinutes % 60, 'min'),
    ];
    return Semantics(
      container: true,
      label:
          '${units[0].$1} days, ${units[1].$1} hours, '
          '${units[2].$1} minutes to go',
      excludeSemantics: true,
      child: Wrap(
        runSpacing: 6,
        children: [
          for (final (value, unit) in units) ...[
            Container(
              width: 56,
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: LoratoneLibraryColors.paper.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Text(
                    '$value',
                    style: libraryDisplay(
                      size: 22,
                      color: LoratoneLibraryColors.paper,
                    ),
                  ),
                  Text(
                    unit,
                    style: libraryBody(
                      size: 11,
                      weight: FontWeight.w700,
                      color: LoratoneLibraryColors.paper.withValues(
                        alpha: 0.75,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

// ── My shelf tab ────────────────────────────────────────────────────────

class _ShelfView extends ConsumerWidget {
  const _ShelfView({required this.books, required this.onOpenBook});

  final List<Book> books;
  final ValueChanged<String> onOpenBook;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final checkpoints = ref.watch(libraryShelfProvider).valueOrNull ?? const [];
    final saved = ref.watch(savedBooksProvider).valueOrNull ?? const [];
    final byId = {for (final b in books) b.id: b};
    final entries = [
      for (final c in checkpoints)
        if (byId[c.bookId] case final book?) (book: book, checkpoint: c),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, StoriaSpacing.xl),
      children: [
        Text('My shelf', style: libraryDisplay(size: 30)),
        const SizedBox(height: 4),
        Text(
          'Books you started or saved wait for you here.',
          style: libraryBody(color: LibraryShade.of(context).inkMuted),
        ),
        const SizedBox(height: 18),
        if (entries.isEmpty && saved.isEmpty)
          const _LibraryMessage(
            title: 'Your shelf is empty',
            body: 'Start a book, or save one for no-wifi days.',
          ),
        if (saved.isNotEmpty) ...[
          const _ShelfHeading('Ready offline'),
          _Grid(
            children: [
              for (final s in saved)
                _BookTile(
                  book: s.book,
                  subtitle: 'Ready offline',
                  onTap: () => onOpenBook(s.book.id),
                ),
            ],
          ),
        ],
        if (entries.isNotEmpty) ...[
          if (saved.isNotEmpty) const SizedBox(height: 22),
          if (saved.isNotEmpty) const _ShelfHeading('Still reading'),
          _Grid(
            children: [
              for (final e in entries)
                _BookTile(
                  book: e.book,
                  subtitle: e.checkpoint.completed
                      ? 'Finished'
                      : 'Page ${e.checkpoint.pageIndex + 1} of '
                            '${e.book.pageCount}',
                  onTap: () => onOpenBook(e.book.id),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ShelfHeading extends StatelessWidget {
  const _ShelfHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        header: true,
        child: Text(text, style: libraryDisplay()),
      ),
    );
  }
}

// ── Shared pieces ───────────────────────────────────────────────────────

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
      child: Semantics(
        header: true,
        child: Text(text, style: libraryDisplay()),
      ),
    );
  }
}

class _BookGrid extends StatelessWidget {
  const _BookGrid({required this.books, required this.onOpenBook});

  final List<Book> books;
  final ValueChanged<String> onOpenBook;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: _Grid(
        children: [
          for (final book in books)
            _BookTile(book: book, onTap: () => onOpenBook(book.id)),
        ],
      ),
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, bounds) {
        final columns = (bounds.maxWidth / 100).floor().clamp(2, 7);
        final tileWidth = (bounds.maxWidth - 14 * (columns - 1)) / columns;
        return Wrap(
          spacing: 14,
          runSpacing: 16,
          children: [
            for (final tile in children)
              SizedBox(width: tileWidth, child: tile),
          ],
        );
      },
    );
  }
}

class _BookTile extends StatelessWidget {
  const _BookTile({
    required this.book,
    required this.onTap,
    this.subtitle,
    this.coverHeight,
  });

  final Book book;
  final VoidCallback onTap;
  final String? subtitle;

  /// Horizontal rows specify a height. Grids use the cover aspect ratio.
  final double? coverHeight;

  @override
  Widget build(BuildContext context) {
    final cover = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        boxShadow: LoratoneLibraryColors.cardShadow,
      ),
      child: _CoverArt(book: book),
    );

    final tile = Semantics(
      button: true,
      label: book.title,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (coverHeight != null)
              SizedBox(
                width: double.infinity,
                height: coverHeight,
                child: cover,
              )
            else
              AspectRatio(aspectRatio: 3 / 4, child: cover),
            const SizedBox(height: 8),
            Text(
              book.title,
              textAlign: TextAlign.center,
              style: libraryBody(size: 12, weight: FontWeight.w700),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (subtitle != null)
              Text(
                subtitle!,
                style: libraryBody(
                  size: 12,
                  color: LibraryShade.of(context).inkMuted,
                ),
              ),
          ],
        ),
      ),
    );

    // The save chip sits outside the tile's excluded semantics so screen
    // readers reach it as its own button.
    return Stack(
      fit: StackFit.passthrough,
      children: [
        tile,
        Positioned(top: 2, right: 2, child: OfflineSaveChip(book: book)),
      ],
    );
  }
}

/// A book's cover on a tinted backdrop. Missing or broken covers fall back
/// to [fallbackAsset], or to a quiet book glyph (the title sits below).
class _CoverArt extends StatelessWidget {
  const _CoverArt({required this.book, this.tint, this.fallbackAsset});

  final Book book;
  final Color? tint;
  final String? fallbackAsset;

  @override
  Widget build(BuildContext context) {
    final tints = LoratoneLibraryColors.coverTints;
    final color = tint ?? tints[book.id.hashCode.abs() % tints.length];
    final asset = fallbackAsset;
    // Zoomed toward the art's upper left, where the characters sit.
    const focus = Alignment(-0.45, -0.5);
    final Widget fallback = asset != null
        ? Transform.scale(
            scale: 1.35,
            alignment: focus,
            child: Image.asset(asset, fit: BoxFit.cover, alignment: focus),
          )
        : Icon(
            CupertinoIcons.book,
            size: 44,
            color: LoratoneLibraryColors.ink.withValues(alpha: 0.25),
          );
    final url = book.coverUrl;

    return ColoredBox(
      color: color,
      // Image.network, not CachedNetworkImage: the latter paints black on web
      // after a route return (see .wolf/cerebrum.md).
      child: url == null || url.isEmpty
          ? fallback
          : LayoutBuilder(
              builder: (context, constraints) => mediaImage(
                url,
                cacheHeight: constraints.maxHeight.isFinite
                    ? coverDecodeHeight(context, constraints.maxHeight)
                    : null,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallback,
              ),
            ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,

    this.background = LoratoneLibraryColors.ink,
    this.foreground = Colors.white,
  });

  final String label;

  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: libraryBody(
          size: 11,
          weight: FontWeight.w700,
          color: foreground,
        ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: LinearProgressIndicator(
        value: value,
        minHeight: 8,
        backgroundColor: LoratoneLibraryColors.track,
        color: LoratoneEntryColors.mint,
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final shade = LibraryShade.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: shade.button,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        border: const Border.fromBorderSide(
          BorderSide(color: LoratoneEntryColors.edge),
        ),
        boxShadow: LoratoneLibraryColors.cardShadow,
      ),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: shade.ink),
        style: IconButton.styleFrom(
          backgroundColor: Colors.transparent,
          fixedSize: const Size(44, 44),
        ),
      ),
    );
  }
}

class _LibraryMessage extends StatelessWidget {
  const _LibraryMessage({
    required this.title,
    required this.body,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(StoriaSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: Image.asset(_kCloudReader, height: 180)),
          const SizedBox(height: StoriaSpacing.md),
          Text(
            title,
            textAlign: TextAlign.center,
            style: libraryDisplay(size: 20),
          ),
          const SizedBox(height: StoriaSpacing.xs),
          Text(
            body,
            textAlign: TextAlign.center,
            style: libraryBody(color: LibraryShade.of(context).inkMuted),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: StoriaSpacing.lg),
            FilledButton(
              onPressed: onAction,
              style: FilledButton.styleFrom(
                backgroundColor: LoratoneLibraryColors.orange,
                foregroundColor: LoratoneLibraryColors.ink,
                minimumSize: const Size(160, 52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: Text(
                actionLabel!,
                style: libraryDisplay(size: 17, weight: FontWeight.w800),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({
    required this.active,
    required this.onLibrary,
    required this.onShelf,
    required this.onParents,
  });

  final _LibraryTab active;
  final VoidCallback onLibrary;
  final VoidCallback onShelf;
  final VoidCallback onParents;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: LoratoneEntryColors.edge)),
      ),
      child: Row(
        children: [
          _TabButton(
            label: 'Library',
            icon: active == _LibraryTab.library
                ? CupertinoIcons.book_fill
                : CupertinoIcons.book,
            selected: active == _LibraryTab.library,
            onTap: onLibrary,
          ),
          _TabButton(
            label: 'My shelf',
            icon: active == _LibraryTab.shelf
                ? CupertinoIcons.bookmark_fill
                : CupertinoIcons.bookmark,
            selected: active == _LibraryTab.shelf,
            onTap: onShelf,
          ),
          // Parents is never "selected": it leaves via the parental gate.
          _TabButton(
            label: 'Parents',
            icon: CupertinoIcons.person_2,
            selected: false,
            onTap: onParents,
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shade = LibraryShade.of(context);
    final fg = selected ? shade.accent : shade.ink;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 28, color: fg),
                  const SizedBox(height: 3),
                  Text(
                    label,
                    style: libraryDisplay(
                      size: 12,
                      weight: FontWeight.w800,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
