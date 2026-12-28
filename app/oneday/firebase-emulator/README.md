# 틈메이트 Firebase 로컬 테스트 환경

이 폴더는 Authentication, Firestore와 초기 보안 규칙을 가상 데이터로 확인하는 개발용 환경이다. 별도 데모 프로젝트 ID `demo-oneday`와 루프백 주소 `127.0.0.1`을 사용한다. 틈메이트 앱의 기존 Firebase 프로젝트는 `oneday-246af`이며, Flutter 앱 연결과 Hosting 설정은 상위 폴더에 있다.

## 실행

Node.js 24.12 이상과 Java 21 이상을 준비한다. `cw/oneday/firebase-emulator`에서 실행한다.

```sh
npm ci
npm test
```

`npm test`는 Auth·Firestore Emulator를 시작하고 가상 계정과 공고를 생성한다. 권한 테스트를 실행한 뒤 Emulator를 종료한다. Firebase CLI 15.39.0과 호환되는 Firestore Emulator 파일이 첫 실행에 필요하며, 기본 다운로드 위치는 이 폴더의 무시된 `.cache/emulators/`다.

계속 실행하면서 가상 데이터를 확인하려면 이 폴더에서 첫 터미널에 `npm start`, 두 번째 터미널에 `npm run seed`를 실행한다. 시드는 같은 가상 계정과 지정된 공고 ID를 재사용하며 다른 문서를 지우지 않는다.

틈메이트의 온보딩·회원가입을 보려면 Emulator를 실행한 채 `cw/oneday`에서 아래 명령을 실행한다.

```sh
flutter run -d chrome --web-port=3010 --dart-define=ONEDAY_AUTH_EMULATOR=true
```

기존 가상 계정 중 `confirmed-worker@oneday.test`는 구직자 홈, `employer@oneday.test`는 구인자 홈으로 이동한다. 새 계정은 회원가입에서 선택한 유형이 같은 Emulator의 Firestore에 저장된다. 기본 Flutter 진입 경로에서는 기존 데모 화면을 사용할 수 있다. 자동 테스트를 실행할 때는 수동으로 띄운 Emulator를 먼저 종료한다.

웹 미리보기에서는 Firebase 웹 SDK가 저장 세션을 먼저 복원하지 않도록 로그인 세션을 메모리에 유지한다. 새로고침 뒤 테스트 계정으로 다시 로그인하면 저장된 회원 유형으로 이동한다.

| 서비스 | 주소 |
| --- | --- |
| Authentication | `http://127.0.0.1:19099` |
| Firestore | `127.0.0.1:18089` |

## 가상 데이터와 규칙

가상 계정은 `employer@oneday.test`, `other-employer@oneday.test`, `confirmed-worker@oneday.test`, `offered-worker@oneday.test`다. 테스트용 공통 비밀번호는 `oneday-local-demo`다.

- 공개 공고는 누구나 조회할 수 있다. 목록 쿼리는 `status == published` 조건을 포함한다. 초안은 소유 구인자에게만 보인다.
- 정확한 위치는 공고 소유자와 해당 근무가 확정된 구직자만 개별 문서로 조회할 수 있다.
- 지원자는 자신의 지원을 읽을 수 있고 공고 소유자는 그 공고의 지원자 목록을 읽을 수 있다.
- 로그인된 계정은 본인의 회원 유형을 처음 한 번만 기록하고 조회할 수 있다. 회원 유형은 홈 화면 선택에 쓰이며 사업장이나 공고의 소유권을 부여하지 않는다.
- 구직자는 자신의 선호 지역과 알림 동의만 등록·수정할 수 있다. 공고 게시와 채용 상태 전이는 향후 서버 명령으로 구현할 영역이며 보안 규칙에서 직접 쓰기를 차단한다.

이 규칙의 적용 범위는 로컬 가상 데이터다. Flutter는 Emulator 모드에서만 데모 계정과 회원 유형을 읽고 쓰며, 자동 테스트는 Firebase JavaScript SDK의 에뮬레이터 인증 토큰으로 Firestore 권한을 검증한다. 시드에 필요한 권한 우회는 공식 규칙 테스트 라이브러리의 로컬 전용 컨텍스트에서만 사용한다.

[Firebase Local Emulator Suite](https://firebase.google.com/docs/emulator-suite) · [보안 규칙 단위 테스트](https://firebase.google.com/docs/rules/unit-tests)
