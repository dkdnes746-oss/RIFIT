import 'package:catdog/firebase/firebase_setup.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

const _androidOptions = FirebaseOptions(
  apiKey: 'test-client-key',
  appId: '1:42:android:abcd',
  messagingSenderId: '42',
  projectId: catDogFirebaseProject,
);
const _iosOptions = FirebaseOptions(
  apiKey: 'test-client-key',
  appId: '1:42:ios:abcd',
  messagingSenderId: '42',
  projectId: catDogFirebaseProject,
);

void main() {
  test('a fresh working tree opens without Firebase credentials', () async {
    expect(firebaseOptionsFromEnvironment(), isNull);
    expect(
      await configureFirebase(
        options: null,
        platform: TargetPlatform.android,
        initialize: (_) async => fail('Unconfigured builds must stay local.'),
      ),
      FirebaseSetupStatus.unconfigured,
    );
  });

  test('Android and iOS options initialize the CatDog project', () async {
    for (final (platform, options) in [
      (TargetPlatform.android, _androidOptions),
      (TargetPlatform.iOS, _iosOptions),
    ]) {
      var called = false;
      final result = await configureFirebase(
        options: options,
        platform: platform,
        initialize: (received) async {
          expect(received, options);
          called = true;
        },
      );
      expect(result, FirebaseSetupStatus.ready);
      expect(called, isTrue);
    }
  });

  test(
    'wrong project, incomplete config and wrong platform are rejected',
    () async {
      for (final options in [
        _androidOptions.copyWith(projectId: 'different-project'),
        _androidOptions.copyWith(apiKey: ''),
        _androidOptions.copyWith(messagingSenderId: ''),
        _iosOptions,
      ]) {
        expect(
          await configureFirebase(
            options: options,
            platform: TargetPlatform.android,
            initialize: (_) async =>
                fail('Invalid options must not initialize.'),
          ),
          FirebaseSetupStatus.invalidConfiguration,
        );
      }
    },
  );

  test('a native SDK error leaves the app available', () async {
    expect(
      await configureFirebase(
        options: _androidOptions,
        platform: TargetPlatform.android,
        initialize: (_) async =>
            throw FirebaseException(plugin: 'firebase_core'),
      ),
      FirebaseSetupStatus.failed,
    );
  });
}
