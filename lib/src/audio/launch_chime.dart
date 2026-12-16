import 'dart:io';

import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

/// Android preloads the sample before the first Flutter frame.
class LaunchChime {
  static const _channel = MethodChannel('loratone/launch_chime');
  AudioPlayer? _player;
  bool _native = false;
  bool _closed = false;

  Future<void> prepare(String asset) async {
    if (Platform.isAndroid) {
      try {
        _native = await _channel.invokeMethod<bool>('available') ?? false;
      } on MissingPluginException {
        // A host without the Android launch channel uses the regular player.
      }
      if (_native || _closed) return;
    }
    final player = _player = AudioPlayer(handleInterruptions: false);
    await player.setAsset(asset);
  }

  Future<void> play() async {
    if (_closed) return;
    if (_native) {
      await _channel.invokeMethod<void>('play');
    } else {
      await _player?.play();
    }
  }

  Future<void> dispose() async {
    _closed = true;
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod<void>('dispose');
      } on MissingPluginException {
        // No native pool to release.
      }
    }
    final player = _player;
    _player = null;
    await player?.dispose();
  }
}
