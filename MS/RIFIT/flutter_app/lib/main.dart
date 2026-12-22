import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';

import 'data/demo_repository.dart';
import 'data/entry_config.dart';
import 'data/firebase_repository.dart';
import 'data/repository.dart';
import 'firebase_options.dart';
import 'ui/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(RifitBootstrap(repository: initializeRepository()));
}

Future<RifitRepository> initializeRepository() async {
  if (const bool.fromEnvironment('RIFIT_DEMO')) return DemoRepository();
  const localQa = bool.fromEnvironment('RIFIT_LIVE_DATA_QA');
  const qa = bool.fromEnvironment('RIFIT_FIREBASE_QA');
  const qaProject = 'rifit-fb9a1-dart-qa';
  final expectedProject = localQa
      ? localQaProject
      : qa
      ? qaProject
      : 'rifit-fb9a1';
  final localEntry = localQa && isLocalWebPreview
      ? await readEntryConfig()
      : null;
  final quickLogin = localEntry?.localRoleLogin == true;
  const localOptions = FirebaseOptions(
    apiKey: 'fake-api-key',
    appId: '1:1234567890:web:0123456789',
    messagingSenderId: '1234567890',
    projectId: localQaProject,
    authDomain: 'demo-rifit-live-data-qa.firebaseapp.com',
    storageBucket: 'demo-rifit-live-data-qa.appspot.com',
  );
  const qaOptions = FirebaseOptions(
    apiKey: String.fromEnvironment('RIFIT_QA_FIREBASE_WEB_KEY'),
    appId: String.fromEnvironment('RIFIT_QA_FIREBASE_APP_ID'),
    messagingSenderId: '190084373739',
    projectId: qaProject,
    authDomain: 'rifit-fb9a1-dart-qa.firebaseapp.com',
    storageBucket: 'rifit-fb9a1-dart-qa.firebasestorage.app',
  );
  if (qa &&
      !localQa &&
      (qaOptions.apiKey.isEmpty ||
          !qaOptions.appId.startsWith('1:190084373739:web:'))) {
    throw StateError('Missing Firebase web configuration for OpenDART QA');
  }
  final app = await Firebase.initializeApp(
    name: quickLogin ? localRoleAuthApp : null,
    options: localQa
        ? localOptions
        : qa
        ? qaOptions
        : DefaultFirebaseOptions.currentPlatform,
  );
  if (app.options.projectId != expectedProject) {
    throw StateError('Unexpected Firebase project');
  }
  final auth = FirebaseAuth.instanceFor(app: app);
  final db = FirebaseFirestore.instanceFor(app: app);
  final functions = FirebaseFunctions.instanceFor(
    app: app,
    region: 'asia-northeast3',
  );
  if (localQa) {
    const loopback = '127.0.0.1';
    await auth.useAuthEmulator(
      loopback,
      const int.fromEnvironment('RIFIT_QA_AUTH_PORT', defaultValue: 59099),
    );
    db.useFirestoreEmulator(
      loopback,
      const int.fromEnvironment('RIFIT_QA_DB_PORT', defaultValue: 58080),
    );
    functions.useFunctionsEmulator(
      loopback,
      const int.fromEnvironment('RIFIT_QA_FUNCTIONS_PORT', defaultValue: 5001),
    );
  }
  return FirebaseRepository(
    auth: auth,
    db: db,
    functions: functions,
    emailPasswordAuthAvailable: localQa
        ? localEntry?.localEmailLogin == true
        : const bool.fromEnvironment('RIFIT_EMAIL_PASSWORD_ENABLED'),
  );
}
