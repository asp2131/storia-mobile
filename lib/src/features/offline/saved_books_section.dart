import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import 'offline_book_store.dart';
import 'offline_providers.dart';

/// Settings (behind the parental gate): what's saved, how much space it
/// takes, remove one, or save every book at once (demo prep in one tap).
class SavedBooksSection extends ConsumerWidget {
  const SavedBooksSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(offlineBookStoreProvider).valueOrNull;
    if (store == null) return const SizedBox.shrink();

    final saved = ref.watch(savedBooksProvider).valueOrNull ?? const [];
    final downloads = ref.watch(offlineDownloadsProvider);
    final catalog = ref.watch(libraryCatalogProvider).valueOrNull;
    final notifier = ref.read(offlineDownloadsProvider.notifier);

    final totalBytes = saved.fold<int>(0, (sum, s) => sum + s.bytes);
    final catalogIds = <String>[
      for (final b in catalog?.books ?? const []) b.id,
    ];
    bool isSaved(String id) => downloads[id]?.state == OfflineState.saved;
    final toSave = [
      for (final id in catalogIds)
        if (!isSaved(id)) id,
    ];
    final saving = downloads.values.any((d) => d.state == OfflineState.saving);
    final offline = catalog?.offline ?? true;

    final saveAllSubtitle = offline
        ? 'Connect to the internet to save more books.'
        : saving
        ? 'Saving ${catalogIds.where(isSaved).length} of ${catalogIds.length}…'
        : toSave.isEmpty
        ? 'Every book is saved.'
        : 'Saves every book for reading with no wifi.';

    return Column(
      children: [
        const Divider(height: 32),
        ListTile(
          title: const Text('Saved books'),
          subtitle: Text(
            'Ready to read with no wifi · ${formatBytes(totalBytes)}',
          ),
        ),
        for (final s in saved)
          ListTile(
            leading: const Icon(Icons.download_done_rounded),
            title: Text(s.book.title),
            subtitle: Text(formatBytes(s.bytes)),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: 'Remove ${s.book.title}',
              onPressed: () async {
                await notifier.remove(s.book.id);
                // Offline, the library lists saved books only; drop this one.
                if (offline) ref.invalidate(libraryCatalogProvider);
              },
            ),
          ),
        ListTile(
          leading: const Icon(Icons.download_for_offline_outlined),
          title: const Text('Save all books'),
          subtitle: Text(saveAllSubtitle),
          enabled: !offline && !saving && toSave.isNotEmpty,
          onTap: () => notifier.saveAll(toSave),
        ),
      ],
    );
  }
}
