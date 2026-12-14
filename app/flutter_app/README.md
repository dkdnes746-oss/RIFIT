# 리핏 Flutter Web

HR BPO 도입기업의 업체 비교와 운영기업의 입찰 탐색, 서류 준비, 제출 이력을 한곳에서 다루는 Flutter Web 애플리케이션입니다.

## 로컬 실행

Flutter 3.50.2와 Dart 3.14.2에서 작업했습니다. 예시 모드는 Firebase나 Vertex AI 호출 없이 브라우저에서 핵심 흐름을 체험합니다.

```sh
flutter pub get
flutter run -d chrome --dart-define=RIFIT_DEMO=true
flutter build web --dart-define=RIFIT_DEMO=true --output=build/demo-web
```

기본 빌드는 Firebase Web 설정을 사용합니다. 화면 상태와 예시 자료는 메모리에 있고, 테마와 문자 알림 체험 설정은 브라우저에 저장합니다. 서비스의 회사 기록은 Firestore, 제출 PDF는 회사 권한으로 보호된 Cloud Storage에 저장합니다.

### WebGL 온보딩의 역할별 업무 화면

`flutter_app`에서 아래 명령으로 빌드하면 온보딩 상단 로그인 메뉴를 통해 사용기업과 공급기업 화면을 열 수 있습니다. 미리보기의 문서 루트는 `public/immersive-home/`입니다.

```sh
flutter build web --target lib/role_workspace.dart --base-href /workspace/ --output ../public/immersive-home/workspace --no-web-resources-cdn
```

서브경로에 배포할 때는 실제 업무 화면 경로에 맞춰 `--base-href`를 지정합니다. 실제 Google 로그인은 기존 Firebase Auth 및 회사 멤버십을 이용합니다. 샘플 체험은 회사 계정 없이 선택한 역할을 브라우저 메모리에서 보여줍니다.

## 검증

Functions 실행 기준은 Node.js 22입니다. Firestore와 Storage 권한 테스트에는 Java 21과 Firebase CLI가 필요합니다.

```sh
flutter analyze
flutter test
flutter build web
npm --prefix functions ci
npm --prefix functions test
firebase emulators:exec --only firestore,storage --project demo-rifit-rules "npm --prefix functions run test:rules"
```

## 실제 서비스 연결

Firebase Web 설정은 기존 `rifit-fb9a1`의 `RIFIT Flutter Web`을 사용합니다. 출시 환경을 설정할 때 아래 내용을 확인합니다.

1. Firebase Authentication에서 Google 제공업체를 활성화하고 서비스 도메인을 허용합니다.
2. Firestore와 Cloud Storage를 준비하고 Functions 리전 `asia-northeast3`을 사용합니다. 기존 규칙이 있는 프로젝트에는 리핏 경로를 기존 정책과 합쳐 적용합니다. Storage 다운로드 CORS에는 서비스 도메인을 등록합니다.
3. Cloud Functions 실행 계정에 필요한 Vertex AI 권한을 부여하고 서버의 `RIFIT_GEMINI_MODEL` 및 `RIFIT_VERTEX_LOCATION`을 설정합니다. RFP 파일은 서버에서 선택된 모델로 전달되며, 분석 결과는 담당자 검토 대기로 보관합니다.
4. 나라장터 발급 키는 `RIFIT_NARA_SERVICE_KEY`라는 Secret Manager 비밀로 등록합니다. 공공 용역 피드는 `syncPublicBids`에서 2시간마다 가져옵니다. 공급기업 입찰 공고에 필요한 Firestore 인덱스도 함께 적용합니다.
5. 운영사가 제공한 자료를 검증한 뒤 `rifitSupplierReports`에 게시합니다. 레코드는 `category`, `name`, `expertise`, `source`, `verifiedAt`, `years`, `metrics`, `published`를 사용합니다. 같은 분야 보고서는 연도 기준을 맞추고, 확인되지 않은 지표값은 `null`로 저장합니다.

### 공급기업 입찰 공고 연결

- 운영자가 Firestore의 `rifitSystem/publicBidSettings` 문서에서 `keywords` 문자열 배열을 편집할 수 있습니다. 문서가 없으면 파견, 업무위탁, 물류센터 운영, 콜센터 운영, 시설관리 용역을 사용합니다. 변경하면 다음 동기화에서 최근 7일 범위로 다시 수집합니다. 서버는 `rifitSystem/publicBidFeed`에 마지막 성공 시각과 현재 상태를 보관합니다.
- 민간 공고는 운영자가 공개 승인한 별도 `rifitPrivateBidNotices/{id}` 문서만 받습니다. 공개 데이터는 `visibility: refit-public`, `approvalStatus: approved`, `audience: subscribers`를 사용합니다. `publishedAt`과 `deadline`은 UTC ISO 8601 문자열입니다. `publishedAt`은 공개 승인 시각으로 설정합니다. 제목, 발주처, 분야, 계약 유형은 `title`, `agency`, `field`, `engagement`에 저장합니다.
- 첨부는 접근 토큰이나 공개 URL 없이 Storage의 `rifitPrivateBidNotices/{id}/{fileId}`에 저장합니다. 게시 문서의 `attachments`에는 `id`, `name`, 원문 여부 `original`을 넣습니다. 열람자는 서버 함수에서만 최대 8MiB 파일을 받을 수 있습니다.
- 구독은 기존 회사의 `role: vendor`, `plan: paid`와 만료 시각 `subscriptionExpiresAt`으로 확인합니다. `subscriptionStatus`가 있으면 `active`여야 합니다. 알림 생성에 사용하는 `subscriptionStartedAt`은 실제 구독 시작 시각으로 설정합니다. 관심 분야를 저장한 뒤 게시된 공고만 `공고 알림` 화면을 열거나 새로고침할 때 가져옵니다.

- 문자 알림 설정은 로그인한 회사와 사용자별로 이 브라우저에 저장하는 체험 기능입니다. 실제 번호 확인과 문자 발송은 미연동 상태입니다.

무료 업체 비교는 회사당 한국 시간 기준 월 세 분야입니다. 같은 월에 같은 분야를 다시 조회하면 추가 차감이 없습니다. RFP 등록 기업은 업체 비교가 무제한이며, 새 Gemini 분석과 매칭은 각각 월 15건부터 시작합니다. 유료 기능은 서버로 문의를 접수하고 권한을 제어하는 단계까지 제공합니다. 자동 결제, 이메일 전송, 지명입찰 추천과 업체 홍보 게시 흐름은 출시 후속 작업입니다.
