import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

const _projectId = 'oneday-246af';

const _webOptions = FirebaseOptions(
  apiKey: 'AIzaSyDvduYw_fZlosUrEeHik3JtXkLt1z77FYE',
  appId: '1:396469721485:web:cd1c355b4246d5170645c4',
  messagingSenderId: '396469721485',
  projectId: _projectId,
  authDomain: 'oneday-246af.firebaseapp.com',
  storageBucket: 'oneday-246af.firebasestorage.app',
  measurementId: 'G-TS7VKFLTRW',
);

Future<FirebaseApp?> initializeOnedayFirebaseApp() async {
  if (kIsWeb) {
    return Firebase.initializeApp(options: _webOptions);
  }
  if (defaultTargetPlatform == TargetPlatform.android) {
    return Firebase.initializeApp();
  }

  const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  const appId = String.fromEnvironment('FIREBASE_APP_ID');
  const messagingSenderId = String.fromEnvironment(
    'FIREBASE_MESSAGING_SENDER_ID',
  );

  if (apiKey.isEmpty || appId.isEmpty || messagingSenderId.isEmpty) {
    return null;
  }

  return Firebase.initializeApp(
    options: const FirebaseOptions(
      apiKey: apiKey,
      appId: appId,
      messagingSenderId: messagingSenderId,
      projectId: _projectId,
    ),
  );
}
