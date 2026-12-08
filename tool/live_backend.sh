#!/usr/bin/env bash
# 격리 백엔드 사본(명세 §10.5)을 새로 복사해 띄운다. 쓰기 시험은 여기서만(공용 시연 백엔드 3100에는 GET만).
#   bash tool/live_backend.sh [포트=3200]      ← Bash 도구 run_in_background로
# - 사본 경로 밖(원본 .dev/pristine·공용 시연 데이터·백엔드 폴더)에는 쓰지 않는다.
# - 사본 DB에서만 링크 토큰 만료를 지금 + 30분으로 미루고 '안 씀'으로 되돌린다(원본 토큰은 2026-12-07 만료).
# - 끝나면 이 포트를 쓰는 PID만 끈다: netstat -ano | findstr :<포트>  → 그 PID만 종료(3100·3000·5173은 건드리지 않음).
set -euo pipefail
PORT="${1:-3200}"
case "$PORT" in 3100|3000|5173) echo "공용 포트($PORT)는 쓰지 않아요" >&2; exit 2;; esac
APP=D:/orca/tripin-app
PRISTINE="$APP/.dev/pristine"
DIR="$APP/.dev/backend-$PORT"
rm -rf "$DIR" && mkdir -p "$DIR/data"
cp "$PRISTINE"/app.db* "$PRISTINE/demo.json" "$DIR/data/"
node -e "const {DatabaseSync}=require('node:sqlite');const db=new DatabaseSync(process.argv[1]);db.prepare('UPDATE link_tokens SET expires_at = ?, used_at = NULL').run(Date.now()+30*60*1000);db.close()" "$DIR/data/app.db"
cd "$DIR"
PORT="$PORT" DATA_DIR="$DIR/data" AI_EXTRACTION=off REPLY_ENABLED=false \
  exec node --import "file:///D:/orca/tripin-backend/node_modules/tsx/dist/esm/index.mjs" D:/orca/tripin-backend/src/server.ts
