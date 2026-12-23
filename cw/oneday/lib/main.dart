import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';
import 'job_search_page.dart';
import 'oneday_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const OnedayApp());
  unawaited(_connectFirebase());
}

Future<void> _connectFirebase() async {
  try {
    await initializeOnedayFirebaseApp();
  } on FirebaseException catch (error) {
    debugPrint('Firebase initialization failed: ${error.code}');
  }
}

class OnedayApp extends StatelessWidget {
  const OnedayApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.fromSeed(
      seedColor: onedayGreen,
      primary: onedayGreen,
      onPrimary: onedayWhite,
      surface: onedayWhite,
      onSurface: onedayDark,
      onSurfaceVariant: onedayMuted,
      outline: onedayLine,
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '원데이 알바',
      theme: ThemeData(
        colorScheme: colors,
        fontFamily: 'OnedaySans',
        scaffoldBackgroundColor: onedayCanvas,
        dividerColor: onedayLine,
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xd6ffffff),
          hintStyle: const TextStyle(color: onedayMuted),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: onedayLine),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: onedayLine),
          ),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: const Color(0xc9ffffff),
          selectedColor: onedayMint,
          secondarySelectedColor: onedayMint,
          side: const BorderSide(color: onedayLine),
          labelStyle: const TextStyle(
            color: onedayDark,
            fontWeight: FontWeight.w600,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 5),
          shape: const StadiumBorder(),
          showCheckmark: false,
        ),
      ),
      home: const JobSearchPage(),
    );
  }
}
