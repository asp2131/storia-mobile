import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef PageTurnSettings = ({Axis direction, bool liquid});

/// Device preferences shared by the guest and signed-in readers.
final pageTurnSettingsProvider =
    StateNotifierProvider<PageTurnPreferences, PageTurnSettings>(
      (ref) => PageTurnPreferences(),
    );

class PageTurnPreferences extends StateNotifier<PageTurnSettings> {
  // Avoid full-page masking by default on web, especially on Chromebooks.
  PageTurnPreferences() : super((direction: Axis.vertical, liquid: !kIsWeb)) {
    _restore();
  }

  static const _directionKey = 'reader_swipe_direction';
  static const _liquidKey = 'reader_liquid_turns';
  bool _directionChanged = false;
  bool _liquidChanged = false;

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      state = (
        direction:
            !_directionChanged &&
                prefs.getString(_directionKey) == Axis.horizontal.name
            ? Axis.horizontal
            : state.direction,
        liquid: _liquidChanged
            ? state.liquid
            : prefs.getBool(_liquidKey) ?? state.liquid,
      );
    } catch (_) {
      // Reading must also work when local storage is unavailable.
    }
  }

  Future<void> update({Axis? direction, bool? liquid}) async {
    _directionChanged |= direction != null;
    _liquidChanged |= liquid != null;
    state = (
      direction: direction ?? state.direction,
      liquid: liquid ?? state.liquid,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      if (direction != null) {
        await prefs.setString(_directionKey, direction.name);
      }
      if (liquid != null) await prefs.setBool(_liquidKey, liquid);
    } catch (_) {
      // Keep the selection for this session.
    }
  }
}
