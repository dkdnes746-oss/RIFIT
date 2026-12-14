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
  final app = await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  if (app.options.projectId != 'rifit-fb9a1') {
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
