# 리핏 MS 검수 호스팅

[MS 검수용](https://rifit-fb9a1-ms.web.app/)과 [공유 APP용](https://rifit-fb9a1-blue.web.app/)은 Firebase 프로젝트 `rifit-fb9a1`의 별도 Hosting 사이트입니다.

`dkdnes746-oss/RIFIT`을 체크아웃한 뒤 두 Flutter 프로젝트에서 각 사이트의 업무 화면을 빌드합니다.

- `MS/RIFIT/flutter_app`에서 실행

  ```sh
  flutter pub get
  flutter build web --target lib/role_workspace.dart --base-href /workspace/ --output ../../blue/public/workspace --no-web-resources-cdn --dart-define=REFIT_HOSTED_WORKFLOW=true --dart-define=REFIT_BUYER_RFP_LIVE=true --dart-define=RIFIT_WORKSPACE_ADMIN_ENABLED=false --dart-define=REFIT_SHOWROOM_LIVE=true --dart-define=REFIT_SHOWROOM_QA=true
  ```

- `app/flutter_app`에서 실행

  ```sh
  flutter pub get
  flutter build web --target lib/role_workspace.dart --base-href /workspace/ --output ../blue/public/workspace --no-web-resources-cdn --dart-define=REFIT_HOSTED_WORKFLOW=true --dart-define=REFIT_BUYER_RFP_LIVE=true --dart-define=RIFIT_WORKSPACE_ADMIN_ENABLED=false --dart-define=REFIT_SHOWROOM_LIVE=true
  ```

Firebase CLI에 로그인한 뒤 `MS/blue`에서 아래 명령으로 두 사이트를 함께 배포합니다.

```powershell
pwsh -File ./deploy-together.ps1 -SharedBluePath '../../app/blue' -IncludeMsShowroomPreview
```

Firebase CLI가 로컬 Node.js 도구 폴더에 설치되어 있으면 `-FirebaseCli`에 `firebase.js` 경로를 전달합니다. 이 명령의 배포 대상은 두 Hosting 사이트입니다.

`-IncludeMsShowroomPreview`는 검수 영상과 자막을 MS Hosting에 올립니다. 영상 카드는 MS의 공개 자료 검수 화면에서 표시됩니다. `REFIT_SHOWROOM_LIVE`는 `rifit-fb9a1`의 `supplierShowroomProfile`과 `buyerShowroomPromotions`를 사용합니다. 소속 공급기업 관리자는 초안을 저장하고 직접 게시할 수 있으며, 게시본은 인증된 사용기업 홍보관에서 조회합니다.

OpenDART는 두 사이트가 공유하는 `rifit-fb9a1` 서버에서 실행됩니다. Secret Manager의 `RIFIT_OPENDART_API_KEY`는 `adminDartProfile`과 `checkDartFilings`에 연결됩니다. 플랫폼 관리자가 등록된 공급기업의 법인 정보를 대조하고 자료를 검토해 공개하면, 사용기업의 기업정보와 공시 비교에서 조회할 수 있습니다.

