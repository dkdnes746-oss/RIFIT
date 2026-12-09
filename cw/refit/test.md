# CW 작업 폴더 테스트

이 문서는 Cloud 워크스페이스의 `cw` 폴더에서 만든 파일을 GitHub에서 확인하기 위한 테스트입니다.

## 2026-12-01 클라우드 개발 서버 확인

작업 경로는 `/workspace/RIFIT/cw`입니다. `app/`의 기본 포트인 3000과 구분하기 위해 `cw/`에서는 3001을 사용했습니다.

```sh
cd /workspace/RIFIT/cw
python3 server.py --host 127.0.0.1 --port 3001
```

| 확인 항목 | 결과 |
| --- | --- |
| 개발 서버 기동 | 포트 3001에서 실행 성공 |
| `GET /` | HTTP 200, 응답 본문에 RIFIT 표시 확인 |
| `GET /catalog.json` | HTTP 200, 입찰공고와 BPO 업체 목록이 모두 있는 JSON 확인 |
