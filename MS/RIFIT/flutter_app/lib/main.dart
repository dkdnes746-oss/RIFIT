import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/widgets.dart';

import 'data/demo_repository.dart';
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
  const qa = bool.fromEnvironment('RIFIT_FIREBASE_QA');
  const qaProject = 'rifit-fb9a1-dart-qa';
  final expectedProject = qa ? qaProject : 'rifit-fb9a1';
  const qaOptions = FirebaseOptions(
    apiKey: String.fromEnvironment('RIFIT_QA_FIREBASE_WEB_KEY'),
    appId: String.fromEnvironment('RIFIT_QA_FIREBASE_APP_ID'),
    messagingSenderId: '190084373739',
    projectId: qaProject,
    authDomain: 'rifit-fb9a1-dart-qa.firebaseapp.com',
    storageBucket: 'rifit-fb9a1-dart-qa.firebasestorage.app',
  );
  if (qa &&
      (qaOptions.apiKey.isEmpty ||
          !qaOptions.appId.startsWith('1:190084373739:web:'))) {
    throw StateError('Missing Firebase web configuration for OpenDART QA');
  }
  final app = await Firebase.initializeApp(
    options: qa ? qaOptions : DefaultFirebaseOptions.currentPlatform,
  );
  if (app.options.projectId != expectedProject) {
    throw StateError('Unexpected Firebase project');
  }
  return FirebaseRepository(
    auth: FirebaseAuth.instanceFor(app: app),
    db: FirebaseFirestore.instanceFor(app: app),
    functions: FirebaseFunctions.instanceFor(
      app: app,
      region: 'asia-northeast3',
    ),
    storage: FirebaseStorage.instanceFor(app: app),
  );
}
