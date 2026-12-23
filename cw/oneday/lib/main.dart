import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final firebaseStatus = await initializeOnedayFirebase();
  runApp(OnedayApp(firebaseStatus: firebaseStatus));
}

Future<String> initializeOnedayFirebase() async {
  final options = onedayFirebaseOptions;
  if (options == null) {
    return 'Firebase 앱 설정을 추가해 주세요.';
  }

  try {
    await Firebase.initializeApp(options: options);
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
