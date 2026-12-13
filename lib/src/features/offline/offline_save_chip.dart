import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/loratone_library_colors.dart';
import '../../data/models.dart';
import 'offline_providers.dart';

/// The kid's "keep this book for no-wifi days" button on a cover:
/// ⤓ save → progress ring → ✓ saved (↻ when a save stopped).
///
/// Saved books can't be removed here; that lives behind the parental gate in
/// Settings. Hidden where there is no file storage (web).
class OfflineSaveChip extends ConsumerWidget {
  const OfflineSaveChip({super.key, required this.book});

  final Book book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(offlineBookStoreProvider).valueOrNull;
    if (store == null) return const SizedBox.shrink();

    final download =
        ref.watch(offlineDownloadsProvider.select((m) => m[book.id])) ??
        const OfflineDownload(OfflineState.none);
    void save() => ref.read(offlineDownloadsProvider.notifier).save(book.id);
    final percent = (download.progress * 100).round();

    final (
      String label,
      VoidCallback? onTap,
      Widget icon,
    ) = switch (download.state) {
      OfflineState.none => (
        'Save ${book.title} for offline',
        save,
        const Icon(
          CupertinoIcons.arrow_down_circle,
          color: LoratoneLibraryColors.ink,
        ),
      ),
      OfflineState.saving => (
        'Saving ${book.title}, $percent percent',
        null,
        CircularProgressIndicator(
          // Indeterminate until the first file lands.
          value: download.progress > 0 ? download.progress : null,
          strokeWidth: 3,
          color: LoratoneLibraryColors.orange,
          backgroundColor: LoratoneLibraryColors.track,
        ),
      ),
      OfflineState.saved => (
        '${book.title} is saved for offline',
        null,
        const Icon(
          CupertinoIcons.check_mark,
          color: LoratoneLibraryColors.surface,
        ),
      ),
      OfflineState.failed => (
        'Saving ${book.title} stopped. Tap to try again.',
        save,
        const Icon(CupertinoIcons.refresh, color: LoratoneLibraryColors.ink),
      ),
    };

    return Semantics(
      button: onTap != null,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        // 40 px chip + 4 px padding each side = 48 px tap target.
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 40,
            height: 40,
            padding: EdgeInsets.all(
              download.state == OfflineState.saving ? 9 : 0,
            ),
            decoration: BoxDecoration(
              color: download.state == OfflineState.saved
                  ? LoratoneLibraryColors.blue
                  : LoratoneLibraryColors.surface,
              shape: BoxShape.circle,
              boxShadow: LoratoneLibraryColors.cardShadow,
            ),
            alignment: Alignment.center,
            child: icon,
          ),
        ),
      ),
    );
  }
}
