import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'pronunciation_models.dart';

/// Rows from a saved (offline) copy of a book, or null when it isn't saved.
typedef SavedPronunciationRows =
    Future<List<Map<String, dynamic>>?> Function(String bookId);

class PronunciationRepository {
  PronunciationRepository(this._supabase, {SavedPronunciationRows? savedRows})
    : _savedRows = savedRows;

  final SupabaseClient _supabase;
  final SavedPronunciationRows? _savedRows;
  final Map<String, BookPronunciationManifest> _cache = {};
  final Map<String, Future<BookPronunciationManifest?>> _inflight = {};
  final Map<String, DateTime> _failureCooldownUntil = {};

  static const Duration failureCooldown = Duration(seconds: 10);
  static const _consumableStatuses = {'generated', 'reviewed'};

  Future<BookPronunciationManifest?> getManifestForBook(String bookId) async {
    if (bookId.isEmpty) {
      return null;
    }

    // A saved book plays its downloaded clips, online or not. Checked before
    // the in-memory cache, which may hold network URLs from before the save.
    final saved = await _savedRows?.call(bookId);
    if (saved != null) return manifestFromRows(bookId, saved);

    final cached = _cache[bookId];
    if (cached != null && cached.isNotEmpty) {
      debugPrint(
        '[PronunciationRepository] CACHE HIT book=$bookId entries=${cached.entries.length}',
      );
      return cached;
    }
    if (cached != null && cached.isEmpty) {
      debugPrint(
        '[PronunciationRepository] cache had empty manifest for book=$bookId — refetching',
      );
      _cache.remove(bookId);
    }

    final cooldownUntil = _failureCooldownUntil[bookId];
    if (cooldownUntil != null && DateTime.now().isBefore(cooldownUntil)) {
      debugPrint(
        '[PronunciationRepository] in cooldown for book=$bookId until $cooldownUntil',
      );
      return null;
    }

    final inflight = _inflight[bookId];
    if (inflight != null) {
      return inflight;
    }

    final future = _fetch(bookId);
    _inflight[bookId] = future;
    try {
      return await future;
    } finally {
      _inflight.remove(bookId);
    }
  }

  Future<BookPronunciationManifest?> _fetch(String bookId) async {
    try {
      final manifest = manifestFromRows(bookId, await fetchRows(bookId));
      _cache[bookId] = manifest;
      _failureCooldownUntil.remove(bookId);
      return manifest;
    } catch (error, stack) {
      debugPrint('[PronunciationRepository] fetch failed for $bookId: $error');
      debugPrintStack(stackTrace: stack);
      _failureCooldownUntil[bookId] = DateTime.now().add(failureCooldown);
      return null;
    }
  }

  /// The raw `book_pronunciations` rows. Throws on network errors; offline
  /// saving stores these rows as-is.
  Future<List<Map<String, dynamic>>> fetchRows(String bookId) async {
    final data = await _supabase
        .from('book_pronunciations')
        .select(
          'normalized_word, display_word, phonetic_display, syllables, '
          'breakdown_segments, full_word_url, breakdown_url, source, '
          'status, confidence, human_reviewed',
        )
        .eq('book_id', bookId);
    return (data as List<dynamic>).whereType<Map<String, dynamic>>().toList();
  }

  static BookPronunciationManifest manifestFromRows(
    String bookId,
    List<Map<String, dynamic>> rows,
  ) {
    debugPrint('[PronunciationRepository] book=$bookId rows=${rows.length}');
    final entries = <String, WordPronunciation>{};
    var skippedStatus = 0;
    var skippedNoUrl = 0;
    for (final row in rows) {
      final status = (row['status'] as String?)?.toLowerCase() ?? '';
      if (!_consumableStatuses.contains(status)) {
        skippedStatus++;
        continue;
      }
      final pronunciation = WordPronunciation.fromRow(row);
      if (pronunciation.normalizedWord.isEmpty) {
        continue;
      }
      if (pronunciation.fullWord == null && pronunciation.breakdown == null) {
        skippedNoUrl++;
        continue;
      }
      entries[pronunciation.normalizedWord] = pronunciation;
    }
    debugPrint(
      '[PronunciationRepository] book=$bookId entries=${entries.length} '
      'skippedStatus=$skippedStatus skippedNoUrl=$skippedNoUrl',
    );
    return BookPronunciationManifest(bookId: bookId, entries: entries);
  }

  void invalidate(String bookId) {
    _cache.remove(bookId);
    _failureCooldownUntil.remove(bookId);
  }

  void clear() {
    _cache.clear();
    _failureCooldownUntil.clear();
  }
}
