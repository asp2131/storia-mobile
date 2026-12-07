import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

/// Everything a saved book needs, as the raw JSON its parsers already read:
/// the Supabase book row (with pages), the narration API's track list, and
/// the `book_pronunciations` rows.
typedef OfflineBookData = ({
  Map<String, dynamic> book,
  List<Map<String, dynamic>> tracks,
  List<Map<String, dynamic>> pronunciations,
});

bool _isMediaKey(String key) => key.toLowerCase().endsWith('url');

Uri? _httpUri(Object? value) {
  if (value is! String) return null;
  final uri = Uri.tryParse(value);
  if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
    return null;
  }
  return uri;
}

/// Every http(s) value under a key ending in `url` (any case), anywhere in
/// [json]. Matching on keys (not values) skips URLs that are just text.
Set<Uri> collectMediaUrls(Object? json) {
  final urls = <Uri>{};
  void walk(Object? node) {
    if (node is Map) {
      node.forEach((key, value) {
        final uri = _isMediaKey('$key') ? _httpUri(value) : null;
        if (uri != null) {
          urls.add(uri);
        } else {
          walk(value);
        }
      });
    } else if (node is List) {
      node.forEach(walk);
    }
  }

  walk(json);
  return urls;
}

/// Deep copy of [json] with each media URL replaced by `localFor(url)` when
/// that returns non-null.
Object? rewriteMediaUrls(Object? json, String? Function(Uri url) localFor) {
  if (json is Map) {
    return <String, dynamic>{
      for (final entry in json.entries)
        '${entry.key}': switch (_isMediaKey('${entry.key}')
            ? _httpUri(entry.value)
            : null) {
          final uri? => localFor(uri) ?? entry.value,
          null => rewriteMediaUrls(entry.value, localFor),
        },
    };
  }
  if (json is List) {
    return [for (final item in json) rewriteMediaUrls(item, localFor)];
  }
  return json;
}

/// Where [url] lives inside [bookDirPath]: `<host>/<path segments>`. Keeping
/// the URL's path matters: word help tells full-word clips from breakdowns by
/// `/pronunciations/full-word/` in the path. Null when the URL would escape
/// the book folder (server data must not pick filesystem paths).
String? mirrorPath(String bookDirPath, Uri url) {
  final parts = [url.host, ...url.pathSegments];
  final unsafe = parts.any(
    (s) => s.isEmpty || s == '.' || s == '..' || s.contains(RegExp(r'[/\\]')),
  );
  if (unsafe) return null;
  final path = p.joinAll([bookDirPath, ...parts]);
  return p.isWithin(bookDirPath, path) ? path : null;
}

/// "312 MB" for the Settings list.
String formatBytes(int bytes) {
  final mb = bytes / (1024 * 1024);
  return mb < 1 ? '<1 MB' : '${mb.round()} MB';
}

/// Saved books on disk, one folder per book:
///
/// - `book.json`: the raw payloads plus `savedAt`. Written last, so its
///   presence means every file arrived.
/// - media mirrored at [mirrorPath], downloaded via `.part` then renamed,
///   so a crash never leaves a half file that looks finished.
///
/// Only relative layout is persisted: iOS moves the app container on
/// updates, so `file://` URIs are rebuilt from [root] on every [load].
class OfflineBookStore {
  OfflineBookStore(this.root, {http.Client? client})
    : _client = client ?? http.Client();

  final Directory root;
  final http.Client _client;

  static const _manifestName = 'book.json';
  // ponytail: fixed pool; tune if big books download slowly on good wifi.
  static const _concurrentDownloads = 4;

  String _bookDir(String id) => p.join(root.path, id);
  File _manifest(String id) => File(p.join(_bookDir(id), _manifestName));

  bool isSaved(String id) => _manifest(id).existsSync();

  /// Saved book ids, newest saved first.
  Future<List<String>> savedIds() async {
    if (!await root.exists()) return const [];
    final saved = <(String, String)>[];
    await for (final entity in root.list()) {
      if (entity is! Directory) continue;
      final id = p.basename(entity.path);
      final manifest = _manifest(id);
      if (!await manifest.exists()) continue;
      final json = jsonDecode(await manifest.readAsString()) as Map;
      saved.add((id, json['savedAt'] as String? ?? ''));
    }
    saved.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final (id, _) in saved) id];
  }

  /// The saved payloads with every downloaded URL pointing at its file.
  Future<OfflineBookData?> load(String id) async {
    final manifest = _manifest(id);
    if (!await manifest.exists()) return null;
    final json = jsonDecode(await manifest.readAsString()) as Map;
    final dir = _bookDir(id);
    String? localFor(Uri url) {
      final path = mirrorPath(dir, url);
      return path != null && File(path).existsSync()
          ? Uri.file(path).toString()
          : null;
    }

    List<Map<String, dynamic>> rows(Object? raw) => [
      for (final row in (rewriteMediaUrls(raw, localFor) as List? ?? const []))
        if (row is Map<String, dynamic>) row,
    ];

    return (
      book: rewriteMediaUrls(json['book'], localFor) as Map<String, dynamic>,
      tracks: rows(json['tracks']),
      pronunciations: rows(json['pronunciations']),
    );
  }

  /// Downloads every media file [data] references, skipping files already on
  /// disk (so a retry resumes), then writes `book.json`. Throws if any file
  /// fails to download (network, 5xx, 408, 429), so a saved book is as
  /// complete as it is online. Files the server reports missing are skipped.
  Future<void> save(
    String id,
    OfflineBookData data, {
    void Function(double progress)? onProgress,
  }) async {
    final dir = _bookDir(id);
    final pending = [
      ...{
        ...collectMediaUrls(data.book),
        ...collectMediaUrls(data.tracks),
        ...collectMediaUrls(data.pronunciations),
      },
    ];
    final total = pending.length;
    var done = 0;
    onProgress?.call(total == 0 ? 1 : 0);

    Future<void> worker() async {
      while (pending.isNotEmpty) {
        final url = pending.removeLast();
        final path = mirrorPath(dir, url);
        if (path != null && !await File(path).exists()) {
          await _download(url, path);
        }
        done++;
        onProgress?.call(done / total);
      }
    }

    await Future.wait([
      for (var i = 0; i < _concurrentDownloads; i++) worker(),
    ]);

    final manifest = _manifest(id);
    final tmp = File('${manifest.path}.tmp');
    await tmp.create(recursive: true);
    await tmp.writeAsString(
      jsonEncode({
        'savedAt': DateTime.now().toUtc().toIso8601String(),
        'book': data.book,
        'tracks': data.tracks,
        'pronunciations': data.pronunciations,
      }),
      flush: true,
    );
    await tmp.rename(manifest.path);
  }

  Future<void> _download(Uri url, String path) async {
    final response = await _client.send(http.Request('GET', url));
    final status = response.statusCode;
    if (status < 200 || status >= 300) {
      await response.stream.drain<void>();
      // The server says this file doesn't exist (Supabase storage answers 400
      // for a deleted object). It's broken online too, so skip it rather than
      // making the book unsaveable; it stays a remote URL.
      final missing =
          status >= 400 && status < 500 && status != 408 && status != 429;
      if (missing) return;
      throw HttpException('HTTP $status', uri: url);
    }
    final part = File('$path.part');
    await part.create(recursive: true);
    final sink = part.openWrite();
    try {
      await response.stream.pipe(sink);
    } catch (_) {
      await sink.close();
      rethrow;
    }
    await part.rename(path);
  }

  Future<void> remove(String id) async {
    final dir = Directory(_bookDir(id));
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Future<int> sizeBytes(String id) async {
    final dir = Directory(_bookDir(id));
    if (!await dir.exists()) return 0;
    var bytes = 0;
    await for (final entity in dir.list(recursive: true)) {
      if (entity is File) bytes += await entity.length();
    }
    return bytes;
  }
}
