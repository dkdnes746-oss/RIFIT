# 틈메이트

틈메이트 프로젝트입니다. 현재 기획 및 개발 준비 단계입니다.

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

## 지도 알바

홈 화면에 홍대·합정 가상 공고가 표시됩니다. 검색, 날짜, 시간대, 업무, 반경
필터는 지도와 목록에 함께 적용됩니다. 지도 API 키가 없는 빌드에서는 같은
공고 위치와 상세 화면을 미리보기로 확인할 수 있습니다.

### Google Maps 설정

Google Cloud 프로젝트 `oneday-246af`에서 결제 연결 상태를 확인하고
Maps JavaScript API, Maps SDK for Android, Maps SDK for iOS를 활성화합니다.
Firebase 설정과 별개로 플랫폼마다 해당 Maps API에 제한된 키를 만듭니다.

- **웹**은 테스트 주소와 배포 주소를 HTTP 리퍼러로 허용합니다. 개발 포트를
  고정하고 웹 키를 Dart 빌드에서 지정합니다.

  ```sh
  flutter run -d chrome --web-port=3000 --dart-define=ONEDAY_MAPS_WEB_KEY=YOUR_WEB_KEY
  ```

  배포용 `flutter build web`에도 같은 Dart 정의를 전달합니다.
- **Android**는 `com.rifit.oneday`와 테스트 또는 배포 서명 인증서의 SHA-1으로
  키를 제한합니다. 빌드 환경 변수 또는 Gradle 속성 `ONEDAY_MAPS_ANDROID_KEY`에
  Android 키를 지정합니다.

  ```sh
  ONEDAY_MAPS_ANDROID_KEY=YOUR_ANDROID_KEY flutter build apk --debug
  ```

- **iOS**는 번들 ID `com.rifit.oneday`로 키를 제한하고
  `ios/Flutter/GoogleMaps.local.xcconfig`를 만들어 아래 설정을 추가합니다.
  이 파일은 Git에서 제외됩니다.

  ```xcconfig
  ONEDAY_MAPS_IOS_KEY = YOUR_IOS_KEY
  ```

## Firebase Hosting 배포

`app/oneday`에서 웹 앱을 빌드하고 Firebase 프로젝트 `oneday-246af`의
`teummate` 사이트에 배포합니다. [틈메이트](https://teummate.web.app/)

```sh
flutter build web --no-web-resources-cdn
firebase deploy --only hosting --project oneday-246af
```
