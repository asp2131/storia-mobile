import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'src/app.dart';
import 'src/audio/launch_chime.dart'
    if (dart.library.js_interop) 'src/audio/launch_chime_web.dart';
import 'src/core/resilient_cache_manager.dart';
import 'src/core/widgets/gate_lockout.dart';
import 'src/core/widgets/launch_splash.dart';
import 'src/data/analytics_repository.dart';
import 'src/data/providers.dart';
import 'src/features/child/data/child_profile_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  runApp(
    LaunchSplash(
      app: _initializeApp(),
      chime: LaunchChime(),
      firstFrame: WidgetsBinding.instance.waitUntilFirstFrameRasterized,
    ),
  );
}

Future<Widget> _initializeApp() async {
  // Independent startup work can overlap, but the router must wait for
  // auth, stale cache cleanup and the persisted parental lockout.
  final (_, _, _, anonId) = await (
    _initializeAuth(),
    ResilientCacheManager.getInstance(),
    GateLockout.instance.loadFromPrefs(),
    loadAnonId(),
  ).wait;

  return ProviderScope(
    overrides: [
      anonIdProvider.overrideWithValue(anonId),
      currentChildProfileIdProvider.overrideWith(
        (ref) => ref.watch(activeChildProfileIdProvider),
      ),
    ],
    child: const StoriaApp(),
  );
}

Future<void> _initializeAuth() async {
  await dotenv.load(fileName: '.env.client');

  await Supabase.initialize(
    url: dotenv.env['SUPABASE_URL'] ?? '',
    anonKey: dotenv.env['SUPABASE_ANON_KEY'] ?? '',
    authOptions: const FlutterAuthClientOptions(),
  );
}
