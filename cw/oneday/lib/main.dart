import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final firebaseStatus = await initializeOnedayFirebase();
  runApp(OnedayApp(firebaseStatus: firebaseStatus));
}

Future<String> initializeOnedayFirebase() async {
  const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  const appId = String.fromEnvironment('FIREBASE_APP_ID');
  const messagingSenderId = String.fromEnvironment(
    'FIREBASE_MESSAGING_SENDER_ID',
  );

  if (apiKey.isEmpty || appId.isEmpty || messagingSenderId.isEmpty) {
    return 'Firebase 앱 설정을 추가해 주세요.';
  }

  try {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: apiKey,
        appId: appId,
        messagingSenderId: messagingSenderId,
        projectId: 'oneday-246af',
      ),
    );
    return 'Firebase SDK 초기화 완료';
  } on FirebaseException catch (error) {
    debugPrint('Firebase initialization failed: ${error.code}');
    return 'Firebase를 초기화할 수 없어요.';
  }
}

class OnedayApp extends StatelessWidget {
  const OnedayApp({required this.firebaseStatus, super.key});

  final String firebaseStatus;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '원데이 알바',
      home: Scaffold(
        appBar: AppBar(title: const Text('원데이 알바')),
        body: Center(child: Text(firebaseStatus)),
      ),
    );
  }
}
