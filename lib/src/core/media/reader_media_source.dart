import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../resilient_cache_manager.dart';

/// Folder (under app support) holding saved offline books. Only `file://`
/// media inside a folder with this name is ever read.
const String kOfflineBooksDirName = 'offline_books';

/// The file behind a saved-book `file://` reference, or null for anything
/// else (network URLs, assets, or files outside [kOfflineBooksDirName]:
/// server data must never point the app at arbitrary device files).
File? savedMediaFile(String? source) {
  if (source == null || !source.startsWith('file://')) return null;
  final uri = Uri.tryParse(source);
  if (uri == null || !uri.isScheme('file')) return null;
  // Uri.parse already resolved any dot segments, so a path that climbed out
  // no longer contains the folder.
  if (!uri.pathSegments.contains(kOfflineBooksDirName)) return null;
  return File.fromUri(uri);
}

/// `Image.network`, or `Image.file` when [url] is a saved offline file.
Widget mediaImage(
  String url, {
  int? cacheHeight,
  BoxFit? fit,
  ImageErrorWidgetBuilder? errorBuilder,
}) {
  final file = savedMediaFile(url);
  return file != null
      ? Image.file(
          file,
          cacheHeight: cacheHeight,
          fit: fit,
          errorBuilder: errorBuilder,
        )
      : Image.network(
          url,
          cacheHeight: cacheHeight,
          fit: fit,
          errorBuilder: errorBuilder,
        );
}

/// A page illustration or audio reference in the reader: a bundled Flutter
/// asset, a network resource, or a saved offline file. Parsing is explicit so asset paths
/// can never be handed to network APIs (and vice versa) by accident.
///
/// Sample content uses `asset:///assets/onboarding/sample/...`; catalog
/// content uses `https://...` URLs as before.
sealed class ReaderMediaSource {
  const ReaderMediaSource();

  /// Parses a reader media reference.
  ///
  /// - `null` / empty → [EmptyReaderMediaSource]
  /// - `asset:///<path>` → [AssetReaderMediaSource] (path must stay inside
  ///   the bundle — `..` segments are rejected)
  /// - `http(s)://...` → [NetworkReaderMediaSource]
  /// - anything else → ArgumentError (never guess).
  static ReaderMediaSource parse(String? source) {
    if (source == null || source.isEmpty) {
      return const EmptyReaderMediaSource();
    }
    if (source.startsWith('asset:///')) {
      final path = source.substring('asset:///'.length);
      if (path.isEmpty) {
        throw ArgumentError.value(source, 'source', 'empty asset path');
      }
      final segments = Uri.parse(path).pathSegments;
      final escapesBundle =
          segments.isEmpty ||
          segments.any((segment) => segment == '..' || segment == '.');
      if (escapesBundle || path.contains('../')) {
        throw ArgumentError.value(
          source,
          'source',
          'asset path must stay inside the bundle',
        );
      }
      return AssetReaderMediaSource(path);
    }
    if (savedMediaFile(source) case final file?) {
      return FileReaderMediaSource(file);
    }
    final uri = Uri.tryParse(source);
    final isHttp =
        uri != null && (uri.isScheme('http') || uri.isScheme('https'));
    if (!isHttp) {
      throw ArgumentError.value(
        source,
        'source',
        'must be asset:///, http(s):// or a saved offline file',
      );
    }
    return NetworkReaderMediaSource(uri);
  }

  /// The Flutter asset path, or null when this is not a bundled asset.
  String? get assetPath;

  /// The network URI, or null when this is not a network resource.
  Uri? get uri;

  /// The raw reference string this source was parsed from.
  String get rawValue;
}

final class AssetReaderMediaSource extends ReaderMediaSource {
  const AssetReaderMediaSource(this.path);

  final String path;

  @override
  String get assetPath => path;

  @override
  Uri? get uri => null;

  @override
  String get rawValue => 'asset:///$path';
}

final class NetworkReaderMediaSource extends ReaderMediaSource {
  const NetworkReaderMediaSource(this.source);

  final Uri source;

  @override
  String? get assetPath => null;

  @override
  Uri get uri => source;

  @override
  String get rawValue => source.toString();
}

/// Media from a saved offline book.
final class FileReaderMediaSource extends ReaderMediaSource {
  const FileReaderMediaSource(this.file);

  final File file;

  @override
  String? get assetPath => null;

  @override
  Uri get uri => file.uri;

  @override
  String get rawValue => file.uri.toString();
}

final class EmptyReaderMediaSource extends ReaderMediaSource {
  const EmptyReaderMediaSource();

  @override
  String? get assetPath => null;

  @override
  Uri? get uri => null;

  @override
  String get rawValue => '';
}

/// Uses bundled assets or the shared reader cache, preserving a single fetch
/// across rendering and image-readiness probes. Empty references have no image.
ImageProvider<Object>? imageProviderForReaderSource(
  String? source, {
  BaseCacheManager? cacheManager,
}) {
  final parsed = ReaderMediaSource.parse(source);
  switch (parsed) {
    case AssetReaderMediaSource():
      return AssetImage(parsed.assetPath);
    case FileReaderMediaSource():
      return FileImage(parsed.file);
    case NetworkReaderMediaSource():
      return CachedNetworkImageProvider(
        parsed.uri.toString(),
        cacheManager: cacheManager ?? ResilientCacheManager.instance,
      );
    case EmptyReaderMediaSource():
      return null;
  }
}

/// Longest decoded side of a reader illustration, in physical pixels.
///
/// Uploaded art can be print resolution (6071x8598 decodes to ~209 MB a page,
/// and three pages stay mounted). 2560 covers the tallest phone screens.
// ponytail: fixed cap, derive from the device's physical size if tablets look soft.
const int kReaderPageImageMaxSide = 2560;

/// Decoded height for network art drawn [boxHeight] logical px tall with
/// BoxFit.cover. Twice the box in physical pixels, so art narrower than the box
/// still covers it sharply; covers otherwise decode at upload size (up to 17 MB
/// each on the shelf).
int coverDecodeHeight(BuildContext context, double boxHeight) =>
    (boxHeight * MediaQuery.devicePixelRatioOf(context) * 2).ceil();

/// The one provider every reader call site must use for a page illustration,
/// so rendering, size lookup and the image-ready probe share a single decode.
ImageProvider<Object> readerPageImageProvider(String url) {
  final file = savedMediaFile(url);
  final ImageProvider<Object> provider = kIsWeb
      // CachedNetworkImageProvider decodes via a shared <img> on web, which
      // ignores decode sizes (a 5000x5000 page = 100 MB of GPU memory, three
      // pages mounted: Chromebooks lose the WebGL context, then Chrome
      // crashes) and paints black after swiping back. NetworkImage decodes
      // fetched bytes, so ResizeImage applies; the browser HTTP cache covers
      // the cache manager.
      ? NetworkImage(url)
      : file != null
      ? FileImage(file)
      : CachedNetworkImageProvider(
          url,
          cacheManager: ResilientCacheManager.instance,
        );
  return ResizeImage(
    provider,
    width: kReaderPageImageMaxSide,
    height: kReaderPageImageMaxSide,
    policy: ResizeImagePolicy.fit,
  );
}
