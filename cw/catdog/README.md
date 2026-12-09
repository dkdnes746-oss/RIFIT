# PSIG

강아지·고양이의 평소와 다른 변화를 기록하고, 문진과 영상 관찰을 거쳐 실제 수의사에게 서면 자문을 요청할 수 있는 Flutter 앱입니다. Android와 iOS를 대상으로 하며 기존 앱 식별자 `com.catdog7a067.catdog`를 사용합니다.

## Android 체험 빌드

이 워크스페이스에서는 `source /workspace/scratch/catdog-toolchain/env.sh`로 Flutter, Android SDK와 JDK를 불러옵니다.

```sh
flutter pub get
flutter build apk --debug --target-platform android-arm64 --dart-define=PSIG_DEMO_ON_START=true
```

예시 데이터를 사용합니다. 무료·구독·건별 이용권 화면에서 체험용 이용권을 추가할 수 있습니다. 자문을 신청한 뒤 **마이 → 예시 수의사 모드 → 배정된 자문**에서 답변을 작성하고, 모드를 끄면 보호자 화면에서 결과를 볼 수 있습니다. **지도** 탭에서 손가락으로 지도를 움직이거나 두 손가락으로 확대할 수 있습니다. 서울 일대의 동물병원·미용실·반려동물용품점·무인샵 표시는 Overture Maps Places 2026-11-18.0 공개 데이터를 사용합니다. 영업 정보와 길찾기는 장소 상세에서 Google Maps로 연결됩니다. [데이터 출처 및 라이선스](assets/data/psig_places_NOTICES.txt)

홈에서 음수량이나 산책 시간 카드를 누르면 기록을 추가할 수 있습니다. **AI 카메라 열기**에서 눈·피부·치아의 촬영 가이드와 예시 결과를 확인하고 **건강 추세 보기**에서 7일·30일 차트를 전환할 수 있습니다. 체험판에는 예시 스코어와 촬영 이미지가 포함됩니다. 운영 앱에서는 기기 카메라를 사용자가 열면 촬영 사진을 기기에서 확인할 수 있으며, 건강 추이에는 저장된 관찰 기록이 표시됩니다.

**식사 기록 → 사진 분석**에서 예시 영양 결과를 확인할 수 있습니다. 운영 앱은 사진을 Gemini로 분석하고, 한 종류의 음식에 읽을 수 있는 영양성분표와 보호자가 입력한 급여량이 있을 때만 열량과 영양소를 환산합니다. **기록 → 복약 일정**에서는 반려동물별 약과 반복 시간을 정하고 복약 여부를 확인합니다. 기기 알림은 Android·iOS에서 수신 권한이 필요합니다.

**홈 → 생일 챙기기**에서 반려동물의 생일과 알림을 설정하고 주변 반려동물 케이크·간식 가게를 검색합니다. 알림은 기기에서 허용했을 때 생일 오전 9시(한국 시간)에 표시됩니다. 2월 29일 생일은 평년에 2월 28일에 알려줍니다. **마이 → 생일 광고 제휴 신청**에서 광고 신청과 진행 상태를 확인할 수 있습니다.

## 공동 돌봄과 돌봄 패스 체험

[PSIG 체험판](https://dkdnes746-oss.github.io/RIFIT/psig-preview/)의 **공동 돌봄**에서 보호자, 가족, 호텔 관리자, 호텔 직원 역할을 바꿔 볼 수 있습니다. 보호자가 호텔에 기록을 요청하고, 관리자가 직원을 배정하고, 직원이 기록을 올린 뒤 보호자가 열람하는 흐름입니다. **14일 돌봄 패스**의 날짜 전환은 7일차와 14일차 검토를 체험하기 위한 기능입니다. 체험 기록은 예시 세션에만 사용합니다.

## 실서비스 설정

- Firebase 프로젝트는 `catdog-7a067`입니다. Authentication에서 전화번호 및 한국 SMS 수신을 설정하고 Android 서명 인증서의 SHA-1·SHA-256을 등록합니다. iOS는 배포용 설정과 Xcode에서 APNs, 원격 알림, Firebase 전화번호 인증용 URL 스킴을 구성합니다.
- 이미 확보한 Android 설정은 `firebase.android.local.json`에 있습니다. iOS 앱 설정은 `python3 tool/import_firebase_config.py ios /path/to/GoogleService-Info.plist`로 가져옵니다. Android는 `flutter run --dart-define-from-file=firebase.android.local.json`, iOS는 `flutter run --dart-define-from-file=firebase.ios.local.json`으로 실행합니다.
- Firestore, 기본 Storage 버킷, Functions Node.js 22, Cloud Scheduler, Pub/Sub, FCM을 준비합니다. Functions에는 App Check를 적용합니다. 동영상 업로드는 소유자 경로와 파일 크기를 제한한 단기 서명 URL을 사용하며, Storage의 직접 클라이언트 접근은 차단됩니다. 버킷 위치가 Functions 리전과 다르면 `PSIG_STORAGE_REGION`을 버킷 위치로 지정합니다. Android는 Play Integrity, iOS는 App Attest 및 DeviceCheck를 설정합니다. `psigAction`은 기본적으로 검증된 App Check 토큰을 요구합니다.
- Vertex AI API를 활성화하고 실행 서비스 계정에 Vertex AI 액세스와 앱 데이터·파일에 필요한 최소 권한을 부여합니다. 동영상 서명에는 런타임 계정의 `iam.serviceAccounts.signBlob` 권한이 필요합니다. 기본 설정은 `VERTEX_MODEL=gemini-3.1-flash-lite`, `VERTEX_LOCATION=global`입니다. 모델의 처리 위치와 수의사 공유 자료 범위를 배포 전에 개인정보 안내에 반영합니다. Functions가 영상을 15초·720p 이하로 변환하고 오디오를 제거하며 원본은 만료 정리 대상입니다.
- 앱 안에서 장소 검색과 영업 상태를 사용하려면 `PSIG_PLACES_ENABLED=true`와 Secret Manager의 `GOOGLE_PLACES_API_KEY`를 설정합니다. 영업 상태는 Google Maps가 검색 시점에 제공한 값입니다. 무인점 검색은 등록된 장소를 검색하며 운영 방식과 영업 여부는 매장 정보에 따라 달라질 수 있습니다.
- 생일 광고를 운영하려면 운영자 계정에 Firebase Auth 커스텀 클레임 `psigAdsAdmin: true`를 부여합니다. **생일 챙기기 → 생일 광고 관리**에서 캠페인 금액과 기간, 청구 안내를 입력합니다. 운영자가 별도 청구로 입금된 내역을 확인하고 승인하면 캠페인 기간에 광고로 노출됩니다. 광고 조회에는 반려동물 종만 사용합니다.
- 가족은 자기 전화번호 계정으로 로그인해 일치하는 초대를 수락합니다. 호텔 관리는 운영자가 `sharedHotels/{hotelId}`에 `verified`, `active`, `name`, `region`을 확인한 뒤 등록하고, `hotelStaff/{uid}`에 `hotelId`, `verified`, `active`, `role`(`manager` 또는 `staff`), `name`을 등록합니다. 클라이언트는 `sharedLive`의 변경 신호만 구독하며 기록과 사진 조회는 서버가 권한을 검사합니다.
- 14일 돌봄 패스의 실판매는 제휴 수의사 검토와 환불 운영을 확정한 뒤 `PSIG_CARE_PASS_ENABLED=true`, 승인된 수의사의 `carePassEnabled: true`, 스토어 건별 상품 `psig_care_pass_14d`를 설정합니다. 구매 검증은 기존 영수증 경로를 사용합니다.
- 자문 공개 전에 면허와 소속을 확인한 운영자가 수의사 계정에 Firebase Auth 커스텀 클레임 `psigVet: true`를 부여하고 `vets/{uid}`에 `verified: true`, `available`, `name`, `clinic`, `expectedHours`를 등록합니다. 제휴 운영과 자문 범위가 확정되면 `PSIG_ADVICE_ENABLED=true`를 설정합니다.
- 스토어에 `psig_plus_monthly`, `psig_walk_case`, `psig_behavior_case`, `psig_vet_case`를 등록합니다. Google Play Developer API에 런타임 계정 권한을 설정합니다. Apple 운영 검증은 `PSIG_APPLE_ENABLED=true`와 `PSIG_APPLE_KEY_ID`, `PSIG_APPLE_ISSUER_ID`, `PSIG_APPLE_APP_ID`, Secret Manager의 `PSIG_APPLE_PRIVATE_KEY`를 사용합니다. Play RTDN은 `psig-google-play-rtdn` 토픽, App Store Server Notifications V2는 배포된 `psigAppStoreNotifications` URL을 등록합니다.
- Firebase 앱 클라이언트 설정, 관리 자격 증명, 서명 파일은 Git에서 제외됩니다. 운영 설정의 비밀값은 Secret Manager에서만 관리합니다.

개발·검증 명령은 프로젝트 폴더에서 실행합니다.

```sh
flutter analyze
flutter test
npm ci --prefix functions
npm test --prefix functions
```

Firebase 프로젝트 접근 권한으로 로그인한 후 승인된 환경에 배포합니다.

```sh
npx -y firebase-tools@latest login
npx -y firebase-tools@latest deploy --project catdog-7a067 --only functions,firestore,storage
```

iOS는 iOS 15 이상을 대상으로 하며 macOS와 Xcode에서 빌드합니다. Android·iOS의 실제 SMS, 업로드, AI 결과, 결제 테스트 계정과 알림 수신은 운영 및 스토어 설정 후 기기에서 확인합니다.

## 디자인 자료

- 앱 화면은 흰색 `#FFFFFF`, 딥 틸 `#18594F`, 짙은 녹회색 `#182D2A`, 강조 카드 배경에는 옅은 세이지 `#E3F1E9`를 사용합니다. 건강 상태는 아이콘과 문구로 표시하며, 카메라는 사진 위에 반투명 가이드를 사용합니다.
- 모카의 3D 아바타와 촬영 예시 사진은 PSIG 체험을 위해 생성했습니다. 그 외 예시 사진은 Unsplash의 [강아지 사진](https://images.unsplash.com/photo-1552053831-71594a27632d)과 [고양이 사진](https://images.unsplash.com/photo-1511044568932-338cba0ad803)을 사용합니다.
- 기록과 PDF에는 Noto Sans KR을 사용합니다. 라이선스는 `assets/fonts/OFL.txt`에 포함돼 있습니다.
