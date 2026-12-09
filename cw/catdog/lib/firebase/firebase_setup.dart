import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';

const catDogFirebaseProject = 'catdog-7a067';

enum FirebaseSetupStatus { unconfigured, ready, invalidConfiguration, failed }

FirebaseOptions? firebaseOptionsFromEnvironment() {
  const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  const appId = String.fromEnvironment('FIREBASE_APP_ID');
  const senderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  const storageBucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
  const iosBundleId = String.fromEnvironment('FIREBASE_IOS_BUNDLE_ID');

  if ([
    apiKey,
    appId,
    senderId,
    projectId,
    storageBucket,
    iosBundleId,
  ].every((value) => value.isEmpty)) {
    return null;
  }

  return FirebaseOptions(
    apiKey: apiKey,
    appId: appId,
    messagingSenderId: senderId,
    projectId: projectId,
    storageBucket: storageBucket.isEmpty ? null : storageBucket,
    iosBundleId: iosBundleId.isEmpty ? null : iosBundleId,
  );
}

Future<void> _initializeFirebase(FirebaseOptions options) async {
  await Firebase.initializeApp(options: options);
}

Future<FirebaseSetupStatus> configureFirebase({
  required FirebaseOptions? options,
  required TargetPlatform platform,
  Future<void> Function(FirebaseOptions) initialize = _initializeFirebase,
}) async {
  if (options == null) return FirebaseSetupStatus.unconfigured;

  final platformName = switch (platform) {
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    _ => null,
  };
  final senderId = options.messagingSenderId;
  final appIdPrefix = '1:$senderId:$platformName:';
  if (platformName == null ||
      options.projectId != catDogFirebaseProject ||
      options.apiKey.trim().isEmpty ||
      !RegExp(r'^\d+$').hasMatch(senderId) ||
      !options.appId.startsWith(appIdPrefix) ||
      options.appId.length <= appIdPrefix.length) {
    return FirebaseSetupStatus.invalidConfiguration;
  }

  try {
    await initialize(options);
    return FirebaseSetupStatus.ready;
  } on FirebaseException {
    return FirebaseSetupStatus.failed;
  } on PlatformException {
    return FirebaseSetupStatus.failed;
  }
}
