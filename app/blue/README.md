# 리핏 Blue 온보딩

`public/`에는 온보딩, 입찰 탐색 화면, CI 이미지와 링크 공유 썸네일이 있습니다. [공개 미리보기](https://rifit-fb9a1-blue.web.app/)에서 화면을 확인할 수 있습니다.

## 로컬 실행

RIFIT 저장소 루트에서 아래 순서로 실행합니다.

```sh
cd app/flutter_app
flutter pub get
flutter build web --target lib/role_workspace.dart --base-href /workspace/ --output ../blue/public/workspace --no-web-resources-cdn --dart-define=REFIT_RFP_REVIEW=true
cd ../blue
python -m http.server 58543 --bind 127.0.0.1 --directory public
```

브라우저에서 `http://127.0.0.1:58543/`을 열면 온보딩과 업무 화면을 체험할 수 있습니다. Firebase 연결을 포함한 운영 빌드는 `REFIT_RFP_REVIEW` 옵션을 빼고 [백엔드 설정](../flutter_app/#실제-서비스-연결)을 적용합니다.
