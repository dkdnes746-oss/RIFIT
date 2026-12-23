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
      seedColor: onedayAccent,
      brightness: Brightness.dark,
      primary: onedayPrimary,
      onPrimary: onedayWhite,
      surface: onedaySurface,
      onSurface: onedayText,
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
        textSelectionTheme: const TextSelectionThemeData(
          cursorColor: onedayAccent,
          selectionColor: onedaySelection,
          selectionHandleColor: onedayAccent,
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(foregroundColor: onedayAccent),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: onedaySurface,
          hintStyle: const TextStyle(color: onedayMuted),
          prefixIconColor: onedayMuted,
          suffixIconColor: onedayAccent,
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
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: onedayAccent, width: 2),
          ),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: onedaySurface,
          selectedColor: onedaySelection,
          secondarySelectedColor: onedaySelection,
          side: const BorderSide(color: onedayLine),
          labelStyle: const TextStyle(
            color: onedayText,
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
