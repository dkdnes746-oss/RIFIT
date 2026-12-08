# RIFIT Flutter Web

모든 디자인은 기업, 권한, 발주, 제안서, 홍보, 구독 데이터를 공유합니다. 각 주소의 해시 경로로 바로 열 수 있습니다.

| 경로 | 사용기업 홈 | 운영기업 홈 |
| --- | --- | --- |
| `/#/desk` | 마감과 초대·제출 현황을 보여주는 입찰 보드 | 마감 일정과 제출 기록 |
| `/#/atlas` | 전문 분야와 수행 사례를 찾는 운영기업 도감 | 회사 사례와 홍보 현황 |
| `/#/ledger` | 배점, 업체 점수와 문서 근거를 확인하는 심사실 | 제출본과 보완 요청을 확인하는 기록실 |
| `/#/exchange` | 분야별 운영기업을 검색하고 제안을 요청하는 마켓 | 참여할 입찰과 업체 홍보 현황 |
| `/#/studio` | 제안 접수부터 심사까지 단계를 다루는 워크플로 | 진행 중인 입찰과 제출 현황 |
| `/#/board` | 역할별 업무 카드를 둘러보고 제안 요청·심사로 바로 이동 | 입찰 참여, 주력분야 검증, 홍보 업무로 바로 이동 |
| `/#/retro` | 입찰 업무함에서 발주와 심사 대기를 단계별로 확인 | 입찰 참여함에서 참여 가능한 입찰과 제출한 제안서를 확인 |
| `/#/spatial` | 다음 발주·심사 작업과 일정을 한 화면에서 확인 | 참여할 공고와 제출 단계, 업무 도구를 한 화면에서 확인 |

모든 디자인에서 **사용기업 안내**와 **운영기업 안내**를 열 수 있습니다. 주소로 공유할 때는 디자인 경로 뒤에 `/onboarding-buyer` 또는 `/onboarding-operator`를 붙입니다. 예를 들어 `/#/studio/onboarding-operator`는 8안의 운영기업 안내입니다.

## 공개 디자인 체험

`PUBLIC_PREVIEW=true` 빌드는 브라우저 메모리의 예시 자료로 동작합니다. 처음에 기업 역할을 선택합니다. 기업 메뉴에서 역할을 바꿔 같은 예시 발주의 초대·제출·평가를 이어갈 수 있습니다. 홍보관 열람과 찜은 사용기업에 무료입니다. 별도 기업 리포트만 월별 고유 업체 수에 포함됩니다. 홍보 구독은 운영기업 상품입니다. PDF 선택, AI 분석 예시, 구독 승인은 이 빌드에서 서버 호출이나 요금을 발생시키지 않습니다. 페이지를 다시 로드하면 예시 변경이 초기화됩니다.

```sh
flutter pub get
flutter build web --no-web-resources-cdn --pwa-strategy=none \
  --base-href=/RIFIT/concepts/ --dart-define=PUBLIC_PREVIEW=true
python3 tool/prepare_preview.py build/web
```

GitHub Pages 체험판 배포 시 마지막 명령이 출력한 버전을 링크에 넣습니다. 예를 들어 `/RIFIT/concepts/?r=<버전>#/flow`는 해당 빌드의 화면으로 이동합니다. 해시만 바꾸는 이동에서는 열린 탭의 Flutter 앱이 계속 실행될 수 있습니다.

시안의 그림은 RIFIT용으로 생성한 이미지입니다. Flutter Material 아이콘과 사용 허가가 명시된 글꼴을 사용하며, 글꼴 고지는 `assets/fonts/`에 포함합니다. 이용 안내 영상은 RIFIT 예시 화면으로 직접 녹화했으며 한국어 자막과 함께 `web/guides/`에 보관합니다. 영상은 화면에 들어오면 무음으로 재생하고, 기기의 동작 줄이기 설정을 켜면 사용자가 직접 재생합니다.

## Firebase 운영용 빌드

지정 프로젝트는 `rifit-76e04`입니다. Firebase Hosting이 동일 출처의 `/api/**` 요청을 서울 리전의 `api` 함수로 전달합니다. 클라이언트는 Firebase 이메일 링크 인증으로 받은 ID 토큰을 보냅니다. 서버는 토큰·도메인·최신 멤버십·구독 만료 시각을 확인합니다. 공유 상태는 Firestore, 제안서 PDF는 비공개 Cloud Storage에 저장합니다.

1. Firebase 프로젝트에서 Authentication의 이메일/비밀번호 제공업체와 **이메일 링크 로그인**을 켜고 운영 Hosting 도메인을 승인합니다. 실제 회사 도메인의 첫 RIFIT 승인 담당자에게 관리자가 Firebase Admin SDK로 `rifitAdmin: true` 커스텀 클레임을 부여합니다.
2. Firestore 기본 DB와 기본 Storage 버킷을 만들고, Cloud Functions를 사용할 수 있는 결제 계정과 Node.js 22 런타임을 준비합니다. 서버 실행 계정에 이 프로젝트의 Firestore 읽기·쓰기, 해당 버킷의 파일 읽기·쓰기, Firebase Auth 사용자 조회 권한을 부여합니다.
3. Vertex AI API를 활성화하고 실행 계정에 Vertex AI 사용자 권한을 부여합니다. 함수 환경 변수 `VERTEX_MODEL`에 해당 위치에서 제공되는 Gemini 모델 ID를 설정합니다. `VERTEX_LOCATION`의 기본값은 `global`입니다. PDF와 발주 요구사항은 서버에서만 전송합니다.
4. Firebase 웹 앱의 공개 SDK 설정을 Git에서 제외된 `firebase.web.local.json`에 저장합니다. `projectId`, `apiKey`, `appId`, `messagingSenderId`, `authDomain`, `storageBucket`을 사용합니다. 관리자 자격 증명은 빌드에 넣지 않습니다.
5. 구독·건별 서비스는 견적, 기업 승인, RIFIT 담당자의 실제 입금 확인 순서로 처리합니다. 자동 카드 결제를 도입할 때는 결제사 계약과 서버 측 정산 이벤트 연동이 필요합니다.

```sh
npm ci --prefix functions
npm test --prefix functions
flutter pub get
flutter analyze
flutter test
flutter build web --no-web-resources-cdn --pwa-strategy=none \
  --dart-define-from-file=firebase.web.local.json
firebase deploy --project rifit-76e04 --only firestore,storage,functions:api,functions:finalizeAccountWithdrawal,hosting
```

사용기업·운영기업은 콘솔의 실제 승인 상태를 따릅니다. 첫 승인 후 재로그인하면 새 커스텀 클레임이 토큰에 포함됩니다. 입찰 알림에는 RIFIT에 등록된 발주를 표시합니다. 실제 기관 공고 원천을 도입할 때는 해당 기관의 승인된 피드가 필요합니다.

로컬 Firebase 인증 에뮬레이터로 로그인 화면을 검증할 때는 Flutter 빌드에 `--dart-define=FIREBASE_AUTH_EMULATOR_PORT=9099`를 지정할 수 있습니다. 이 설정은 loopback 주소에서만 작동합니다. 함수에 표준 Auth·Firestore·Storage 에뮬레이터 환경 변수를 설정하고, 프런트와 같은 출처의 `/api/**`로 연결합니다. Firestore 트랜잭션을 포함한 멤버십 통합 테스트는 로컬 에뮬레이터 주소를 `RIFIT_TEST_FIRESTORE_HOST`에 지정하면 실행됩니다.


## 주력분야 검증과 운영 준비

기업 승인 후 운영기업의 회사 관리자가 검증 연도, 프로젝트별 매출과 증빙 PDF를 제출합니다. RIFIT 담당자는 계약·정산 근거를 대조하고, DART 별도 매출이나 재무 증명 자료를 기준으로 공개 비중을 확정합니다. 금융감독원 OpenDART 키는 운영 서버의 `OPENDART_API_KEY` 환경 변수에 Secret Manager로 연결합니다. DART 고유번호가 검토 대상 법인과 실제로 일치하는지는 담당자가 공시 원문에서 확인합니다.

홍보관에는 기준연도, 증빙 대조 비중, 미분류 비중만 표시합니다. 미분류 금액 때문에 1위가 바뀔 수 있으면 주력분야를 확인 중으로 표시합니다. 채용 자료 교차 확인은 공개 매출률과 별개인 담당자 검토 메모로 보관합니다.

약관·개인정보 문서의 운영 법인명, 문의처, 시행일과 보유 기간을 확정한 뒤 운영 도메인에서 이용 승인을 받습니다. 계정 탈퇴는 담당 회사의 업무 기록을 유지하고 해당 계정을 비활성화합니다. 마지막 관리자는 권한 인계를 마친 뒤 탈퇴할 수 있습니다.
