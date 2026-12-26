import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

const _webOptions = FirebaseOptions(
  apiKey: 'AIzaSyDvduYw_fZlosUrEeHik3JtXkLt1z77FYE',
  appId: '1:396469721485:web:cd1c355b4246d5170645c4',
  messagingSenderId: '396469721485',
  projectId: 'oneday-246af',
  authDomain: 'oneday-246af.firebaseapp.com',
  storageBucket: 'oneday-246af.firebasestorage.app',
  measurementId: 'G-TS7VKFLTRW',
);

Future<FirebaseApp> initializeOnedayFirebaseApp() {
  return Firebase.initializeApp(options: kIsWeb ? _webOptions : null);
}
