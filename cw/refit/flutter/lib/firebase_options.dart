import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

const firebaseProjectId = 'rifit-76e04';

FirebaseOptions? webFirebaseOptions() {
  if (!kIsWeb) return null;

  const projectId = String.fromEnvironment(
    'projectId',
    defaultValue: firebaseProjectId,
  );
  const apiKey = String.fromEnvironment('apiKey');
  const appId = String.fromEnvironment('appId');
  const senderId = String.fromEnvironment('messagingSenderId');
  const authDomain = String.fromEnvironment(
    'authDomain',
    defaultValue: 'rifit-76e04.firebaseapp.com',
  );
  const storageBucket = String.fromEnvironment('storageBucket');
  const measurementId = String.fromEnvironment('measurementId');

  if (projectId != firebaseProjectId) {
    throw const FormatException('RIFIT Firebase 프로젝트 ID가 일치하지 않습니다.');
  }
  if (apiKey.isEmpty || appId.isEmpty || senderId.isEmpty) return null;
  if (!appId.startsWith('1:$senderId:web:')) {
    throw const FormatException('Firebase 웹 앱 ID와 발신자 ID를 확인해 주세요.');
  }

  return FirebaseOptions(
    apiKey: apiKey,
    appId: appId,
    messagingSenderId: senderId,
    projectId: projectId,
    authDomain: authDomain,
    storageBucket: storageBucket.isEmpty ? null : storageBucket,
    measurementId: measurementId.isEmpty ? null : measurementId,
  );
}
