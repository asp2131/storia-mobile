import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:loratone/src/features/auth/data/auth_providers.dart';
import 'package:loratone/src/features/auth/domain/auth_state.dart';
import 'package:loratone/src/features/child/data/child_profile_providers.dart';
import 'package:loratone/src/features/child/data/child_profile_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Session, User;

final _session = Session(
  accessToken: 'token',
  tokenType: 'bearer',
  user: User(
    id: 'user-1',
    appMetadata: const {},
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: '2026-01-01T00:00:00.000Z',
  ),
);

ProviderContainer _container(http.Client client) {
  final c = ProviderContainer(
    overrides: [
      authViewStateProvider.overrideWithValue(
        AuthViewState(session: _session),
      ),
      childProfileRepositoryProvider.overrideWithValue(
        ChildProfileRepository(
          client: client,
          apiBaseUrl: 'https://api.test',
          currentAccessToken: () => 'token',
        ),
      ),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('profiles come from cache when the fetch fails', () async {
    final online = _container(
      MockClient(
        (_) async => http.Response(
          jsonEncode({
            'childProfiles': [
              {'id': 'c1', 'displayName': 'Maya', 'ageBand': '5-6'},
            ],
          }),
          200,
        ),
      ),
    );
    expect(
      (await online.read(childProfilesProvider.future)).single.displayName,
      'Maya',
    );

    final offline = _container(
      MockClient((_) async => throw const SocketException('offline')),
    );
    final profiles = await offline.read(childProfilesProvider.future);

    expect(profiles.single.displayName, 'Maya');
  });

  test('expired token (401) refreshes the session once and retries', () async {
    var calls = 0;
    var refreshes = 0;
    final c = ProviderContainer(
      overrides: [
        authViewStateProvider.overrideWithValue(
          AuthViewState(session: _session),
        ),
        refreshAuthSessionProvider.overrideWithValue(() async => refreshes++),
        childProfileRepositoryProvider.overrideWithValue(
          ChildProfileRepository(
            client: MockClient(
              (_) async => ++calls == 1
                  ? http.Response('{"error":{}}', 401)
                  : http.Response(jsonEncode({'childProfiles': []}), 200),
            ),
            apiBaseUrl: 'https://api.test',
            currentAccessToken: () => 'token',
          ),
        ),
      ],
    );
    addTearDown(c.dispose);

    expect(await c.read(childProfilesProvider.future), isEmpty);
    expect(refreshes, 1);
    expect(calls, 2);
  });

  test('fetch failure with no cache still fails', () async {
    final offline = _container(
      MockClient((_) async => throw const SocketException('offline')),
    );

    await expectLater(
      offline.read(childProfilesProvider.future),
      throwsA(anything),
    );
  });
}
