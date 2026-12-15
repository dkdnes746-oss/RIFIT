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

### 기업정보 OpenDART 연동

1. 별도 검수용 Firebase 프로젝트에서 먼저 `firestore.rules`를 적용합니다. 기존 규칙을 사용하는 프로젝트에서는 리핏 경로를 병합합니다. `rifitDartCatalog/{companyId}`, `rifitDartLinks/{companyId}/drafts/{revision}`, `rifitDartCorpCodes/{corpCode}`, `rifitDartProfiles/{companyId}`는 서버에서 첫 작업 시 생성합니다. 기존 문서 이전, 수동 데이터 삽입 또는 신규 복합 인덱스는 필요하지 않습니다.
2. 검수 프로젝트의 Firebase Secret Manager에 `RIFIT_OPENDART_API_KEY`를 등록합니다. `adminDartProfile`과 `checkDartFilings`만 이 비밀을 읽습니다. 인증키는 앱 빌드, Git, 로그에 넣지 않습니다. 검수 환경에서 Functions와 기존 Flutter 워크스페이스를 연결합니다.
3. 플랫폼 관리자는 **관리자 콘솔 → 공급기업 → 기업 상세 → OpenDART 연결과 공개 검토**에서 실제 등록 근거와 OpenDART 번호를 대조해 연결합니다. **DART 가져오기 → 수집 결과 미리보기 → 검토한 DART 자료 공개** 순으로 진행합니다. 영역별 공개 근거는 관리자가 선택합니다. 분야 매출 비중을 공개하려면 원문의 분야 범위까지 검토해 동일 기준 확인 항목을 선택합니다.
4. 사용기업은 **기업정보 → 기업 상세**, **업체 비교 → 직접선택 → 공시 비교 보기**에서 승인본을 사용합니다. 공시 비교에는 기존 월간 분야 한도와 RFP 공개 기업 예외가 적용됩니다. 기존 공급사 게시 자료는 별도 저장 위치를 유지합니다.

`checkDartFilings`는 설정 및 배포된 검수 환경에서 한국시간 매일 오전 7시 20분에 최대 4개 연결 기업의 공시 접수번호를 검사합니다. 같은 접수번호 조합을 다시 수집하지 않으며, 새 공시와 정정공시는 검토 대기로 저장합니다. 오류나 원문 근거가 부족한 경우 기존 승인본을 유지합니다. 대상이 하루 한도를 넘으면 다음 실행에서 오래 기다린 기업을 우선합니다.

사업보고서와 연간 재무 API를 우선 사용하고, 사업보고서가 없으면 감사보고서의 확인 가능한 연간 재무를 검토 대기로 보냅니다. 시험 자료는 Firebase 에뮬레이터와 위젯 테스트에 한정합니다. 효성ITX의 2025년 `컨택센터 서비스` 공시 금액은 390,073백만원입니다. 입찰을 위한 인력 운영 외에 컨설팅·구축·인프라 운영도 포함된 사업 구분입니다. [공시정보 API](https://opendart.fss.or.kr/guide/main.do?apiGrpCd=DS001), [연간 재무 API](https://opendart.fss.or.kr/guide/detail.do?apiGrpCd=DS003&apiId=2019020), [효성ITX 2025년 사업보고서](https://dart.fss.or.kr/dsaf001/main.do?rcpNo=20260318001001)

#### OpenDART 웹 배포

회원 계정이 없는 운영사는 **관리자 콘솔 → 공시 기반 기업 등록**에서 등록번호와 검증한 별칭을 입력합니다. 번호나 기존 DART 연결이 일치하는 회원 기업이 있으면 먼저 연결 후보를 검토합니다. **DART 가져오기** 뒤 결산기간, 재무, 운영 근거의 공개 범위를 선택합니다. 회사 홈페이지의 운영 근거는 공시와 구분하며 출처를 함께 등록합니다. 승인 이후 회사명·별칭과 승인된 업무 분야로 검색할 수 있습니다. 공개 항목은 같은 화면에서 다시 검토하거나 비공개할 수 있습니다.

로컬 검수 데이터는 `demo-rifit-dart-qa` Firestore 에뮬레이터의 스냅샷으로 유지합니다. 운영 반영을 승인받으면 대상 Firebase의 규칙, 서버 함수, 웹 빌드를 반영한 뒤 운영 관리자 권한으로 법인 연결·근거 검토·승인을 다시 진행합니다.

MS 검수용과 공유 APP은 `rifit-fb9a1` 서버를 공유합니다. 두 사이트의 웹 빌드와 배포는 [MS 호스팅 안내](../../MS/blue/README.md)를 따릅니다. OpenDART 인증키는 프로젝트의 Secret Manager에 `RIFIT_OPENDART_API_KEY`로 등록합니다. 관리자 검토를 시작하려면 해당 운영 계정에 플랫폼 관리자 권한이 있어야 합니다. [Firebase 비밀 설정](https://firebase.google.com/docs/functions/config-env)

### 인사·노무 뉴스

- 공개 온보딩의 **인사·노무 뉴스**에서 세 탭과 필터를 사용합니다. **관리자 콘솔 → 인사·노무 뉴스 검토**에서 공식·언론사 링크를 등록하고 검토합니다. 수집품은 검토 대기로 저장됩니다. 공개 소식의 수정안은 명시적으로 다시 승인할 때 적용되며, 보류와 비공개는 공개본을 내립니다.
- `rifitHrNewsDrafts`, `rifitHrNewsKeys`, `rifitHrNewsSources`, `rifitHrNewsPublic`의 클라이언트 직접 접근을 차단합니다. 운영 적용 시 기존 프로젝트의 정책을 보존하며 Firestore 규칙·인덱스를 병합하고, `adminHrNews`, `publicHrNews`, `syncHrNews` 함수와 `/api/hr-news` Hosting 연결을 적용합니다.
- `syncHrNews`는 입찰 수집 시간과 겹치지 않는 한국시간 오전 8시 10분에 실행합니다. 이번 배포에서는 고용노동부 RSS만 수집합니다. 법제처 조문 개정 이력 연동을 재개할 때는 API 이용 신청과 호출 서버 등록을 완료하고, 서버 비밀 `RIFIT_LAW_OC`를 `syncHrNews`에 연결한 뒤 수집을 검증합니다. [법제처 개정 이력 API](https://open.law.go.kr/LSO/openApi/guideResult.do?htmlName=lsDayJoRvsListGuide)
- 고용노동부 공식 RSS는 제목·원문 링크·게시일만 저장합니다. 행정예고는 정책 탭에, 명시된 입법예고는 법령 변경 탭에 보냅니다. 정부 자료의 본문·이미지를 재사용하려면 각 자료의 이용 조건을 먼저 확인합니다. 자동 수집을 끄려면 서버 설정 `RIFIT_HR_NEWS_DISABLED`에 `law,policy,notices` 중 해당 출처를 쉼표로 구분해 넣습니다. 고용노동부 출처를 비활성화해도 공식 링크를 수동 등록할 수 있습니다. [고용노동부 RSS](https://www.moel.go.kr/site/rss/rssList.do) · [고용노동부 저작권정책](https://www.moel.go.kr/site/copyright/copyrightList.do)

### 플랫폼 관리자 로그인

- 공유 APP의 `/workspace/#/login`에서 **관리자 로그인** 탭을 열면 기존 `/workspace/#/admin`에 진입합니다. 관리자 세션과 운영 콘솔 접근은 서버의 플랫폼 관리자 등록을 매번 확인합니다. Google 로그인은 기존 관리자 계정으로도 계속 사용할 수 있습니다.
- 운영 적용을 승인받은 뒤 Firebase Authentication에서 요청자의 확인된 이메일과 실제 Firebase UID가 일치하는지 확인합니다. 승인된 운영자가 기존 `rifitPlatformAdmins/{uid}` 문서에 `active: true`와 `loginAlias: "0930"`을 연결합니다. 별칭은 한 계정에만 지정합니다. 별칭을 지우거나 권한을 회수하면 기존 별칭 세션의 콘솔 접근도 차단됩니다.
- 동일한 Firebase 프로젝트에서 이메일·비밀번호 제공자를 활성화하고, 서버에 Identity Toolkit용 API 키 `RIFIT_ADMIN_AUTH_API_KEY`를 설정합니다. 뉴스·입찰과 공유하는 기존 서버 소스를 기준으로 새 관리자 인증 함수와 권한 변경을 반영합니다. 런타임 서비스 계정에는 해당 프로젝트의 사용자 조회·토큰 확인 및 `iam.serviceAccounts.signBlob` 권한이 필요합니다. [Firebase 인증 설정](https://firebase.google.com/docs/auth/admin/create-custom-tokens)
- 계정 연결과 서버 검증이 끝나면 웹 빌드에 `--dart-define=RIFIT_ADMIN_ALIAS_ENABLED=true`를 넘깁니다. 기본 빌드에서는 관리자 탭에서 Google 로그인을 이용할 수 있고 아이디·비밀번호 로그인과 재설정 버튼은 비활성 상태로 표시됩니다.
- 첫 비밀번호 설정과 변경은 Firebase Authentication의 공식 비밀번호 재설정 링크를 사용합니다. 여러 인증 단계가 필요한 계정의 미완료 응답은 관리자 세션으로 교환되지 않습니다. 시도 제한 기록을 자동 정리하려면 Firestore의 `rifitAdminAuthLimits` 컬렉션 그룹에 `expiresAt` TTL을 설정합니다. [Firebase 비밀번호 재설정](https://firebase.google.com/docs/auth/flutter/manage-users#send_a_password_reset_email)
- 테스트는 `firebase emulators:exec --only auth,firestore --project demo-rifit-admin-login "npm --prefix functions run test:admin-auth"`에서 실행합니다. 재설정 코드는 로컬 Authentication 에뮬레이터에서 확인합니다.
