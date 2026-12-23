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

iOS는 앱을 등록한 뒤, 해당 앱의 SDK 설정에서 아래 값을
가져와 `--dart-define-from-file`로 전달합니다.

| 빌드 변수 | Firebase 값 |
| --- | --- |
| `FIREBASE_API_KEY` | API 키 |
| `FIREBASE_APP_ID` | 플랫폼별 Firebase 앱 ID |
| `FIREBASE_MESSAGING_SENDER_ID` | 프로젝트 번호 |

`flutter run`에서 실행할 기기와 해당 플랫폼의 SDK 설정 파일을 지정합니다.
