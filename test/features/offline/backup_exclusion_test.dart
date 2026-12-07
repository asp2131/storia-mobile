import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loratone/src/features/offline/offline_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('loratone/backup');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return null;
        });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('iOS marks the saved books folder as not backed up', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

    await excludeFromBackup(Directory('/support/offline_books'));

    expect(calls.single.method, 'excludeFromBackup');
    expect(calls.single.arguments, '/support/offline_books');
  });

  test('other platforms skip the call', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    await excludeFromBackup(Directory('/support/offline_books'));

    expect(calls, isEmpty);
  });

  test('a failing native call never blocks saving', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (call) async => throw PlatformException(code: 'backup'),
        );

    await excludeFromBackup(Directory('/support/offline_books'));
  });
}
