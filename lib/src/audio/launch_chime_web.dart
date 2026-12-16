import 'dart:js_interop';

@JS('Audio')
extension type _Audio._(JSObject _) implements JSObject {
  external _Audio(String url);
  external JSPromise<JSAny?> play();
  external void pause();
}

/// A browser can reject play() before the first user gesture. Handle that
/// promise directly so the sound never queues up for an unrelated later tap.
class LaunchChime {
  _Audio? _audio;

  Future<void> prepare(String asset) async {
    _audio = _Audio('assets/$asset');
  }

  Future<void> play() async {
    await _audio?.play().toDart;
  }

  Future<void> dispose() async {
    _audio?.pause();
    _audio = null;
  }
}
