# 원데이 알바

원데이 알바 프로젝트입니다. 현재 기획 및 개발 준비 단계입니다.

Flutter 앱은 웹, Android, iOS를 지원합니다. Firebase 프로젝트 ID는
`oneday-246af`이며 Android 패키지 ID와 iOS 번들 ID는 `com.rifit.oneday`입니다.

## Firebase 연결

웹 앱은 등록된 Firebase 설정을 읽어 시작할 때 SDK를 초기화합니다.

```sh
flutter pub get
flutter run -d chrome
```

Android 앱은 Gradle이 `android/app/google-services.json`에서 생성한 설정을
읽어 SDK를 초기화합니다.

iOS 앱은 Runner 타깃에 포함된 `ios/Runner/GoogleService-Info.plist`를
읽어 SDK를 초기화합니다. 모바일 앱을 실행하려면 `flutter run -d`에 Android
또는 iOS 기기를 지정합니다.
