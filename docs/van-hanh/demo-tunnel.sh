#!/usr/bin/env bash
# Bamboo - DX-OS Open-Core
# @version 1.0.0
# @author CTUBamboo
# @copyright Copyright 2026 Bamboo
# @license Apache-2.0
# @see https://github.com/ThanhNLT/CTU_Bamboo, Bamboo project
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#
# Bật/tắt bản demo online của Bamboo qua Cloudflare quick tunnel (*.trycloudflare.com).
#
#   docs/van-hanh/demo-tunnel.sh start [--refresh]   mở tunnel, ghi URL vào .env, make up, chờ URL trả 200
#   docs/van-hanh/demo-tunnel.sh status              tunnel còn chạy không, URL hiện tại, mã HTTP
#   docs/van-hanh/demo-tunnel.sh url                 chỉ in URL
#   docs/van-hanh/demo-tunnel.sh stop [--keep]       tắt tunnel, gỡ khối biến khỏi .env, tắt hệ thống (make down)
#
# --refresh: nạp lại dữ liệu demo (seed demo_load --refresh) sau khi stack chạy.
# --keep:    không tắt hệ thống, khởi động lại về http://localhost:8000 (make up) để dùng tiếp ở máy.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILE="$ROOT/.env"
STATE="$HOME/.bamboo-demo-tunnel"
PID_FILE="$STATE/cloudflared.pid"
LOG="$STATE/cloudflared.log"
ORIGIN="http://127.0.0.1:8000" # không dùng localhost: trên Mac localhost -> ::1, gateway chỉ nghe 127.0.0.1
BEGIN="# >>> demo-tunnel (tự sinh bởi docs/van-hanh/demo-tunnel.sh, đừng sửa tay)"
END="# <<< demo-tunnel"
KEYS="WEB_ORIGIN|KEYCLOAK_URL|HASURA_PUBLIC_URL|S3_PUBLIC_ENDPOINT|CORS_ORIGINS|SETUP_OPEN_SIGNUP"

mkdir -p "$STATE"
say() { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
die() { printf '\033[1;31mLỖI:\033[0m %s\n' "$*" >&2; exit 1; }

running() { [[ -f "$PID_FILE" ]] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; }
tunnel_url() { grep -oE 'https://[a-z0-9-]+\.trycloudflare\.com' "$LOG" 2>/dev/null | head -1 || true; }
http_code() { curl -s -o /dev/null -m 10 -w '%{http_code}' "$1" || true; }

# Bỏ khối demo-tunnel cũ và mọi dòng gán 6 biến URL công khai (kể cả khối viết tay trước đây).
strip_env() {
  [[ -f "$ENV_FILE" ]] || return 0
  [[ -f "$STATE/env.bak" ]] || cp "$ENV_FILE" "$STATE/env.bak"
  awk -v b="$BEGIN" -v e="$END" -v keys="^($KEYS)=" '
    $0 == b { skip = 1; next }
    $0 == e { skip = 0; next }
    skip { next }
    $0 ~ keys { next }
    $0 == "# Demo online qua Cloudflare Tunnel" { next }
    { print }
  ' "$ENV_FILE" >"$ENV_FILE.tmp" && mv "$ENV_FILE.tmp" "$ENV_FILE"
}

write_env() {
  local url="$1"
  strip_env
  {
    echo "$BEGIN"
    echo "WEB_ORIGIN=$url"
    echo "KEYCLOAK_URL=$url"
    echo "HASURA_PUBLIC_URL=$url/graphql"
    echo "S3_PUBLIC_ENDPOINT=$url"
    echo "CORS_ORIGINS=$url"
    echo "SETUP_OPEN_SIGNUP=false"
    echo "$END"
  } >>"$ENV_FILE"
}

cmd_start() {
  local refresh="${1:-}"
  command -v cloudflared >/dev/null || die "chưa có cloudflared: brew install cloudflared"
  docker info >/dev/null 2>&1 || die "Docker chưa chạy. Mở Docker Desktop rồi chạy lại."

  if running; then
    say "Tunnel đang chạy: $(tunnel_url)"
    return 0
  fi
  if pgrep -f 'cloudflared tunnel' >/dev/null; then
    die "đang có cloudflared chạy ngoài script (pid $(pgrep -f 'cloudflared tunnel' | tr '\n' ' ')). Tắt nó (Ctrl+C) rồi chạy lại."
  fi
  # Hệ thống đang tắt cũng được: tunnel mở trước, make up ở dưới sẽ bật hệ thống với URL mới.

  say "Mở Cloudflare quick tunnel -> $ORIGIN"
  : >"$LOG"
  nohup cloudflared tunnel --no-autoupdate --url "$ORIGIN" >>"$LOG" 2>&1 &
  echo $! >"$PID_FILE"
  # Giữ máy không ngủ chừng nào cloudflared còn sống.
  nohup caffeinate -dimsu -w "$(cat "$PID_FILE")" >/dev/null 2>&1 &

  local url="" i
  for i in $(seq 60); do
    url="$(tunnel_url)"
    [[ -n "$url" ]] && break
    running || die "cloudflared thoát sớm, xem $LOG"
    sleep 1
  done
  [[ -n "$url" ]] || die "không lấy được URL sau 60 giây, xem $LOG"
  say "URL: $url"

  say "Ghi URL vào .env và khởi động lại stack (make up)"
  write_env "$url"
  (cd "$ROOT" && make up)

  if [[ "$refresh" == "--refresh" ]]; then
    say "Nạp lại dữ liệu demo"
    (cd "$ROOT" && docker compose run --rm seed python -m app.demo_load --refresh)
  fi

  say "Chờ URL công khai trả 200 (tối đa 3 phút)"
  local code=""
  for i in $(seq 36); do
    code="$(http_code "$url/")"
    [[ "$code" == "200" ]] && break
    sleep 5
  done
  [[ "$code" == "200" ]] || die "URL công khai trả '$code'. Kiểm tra: $0 status"
  [[ "$(http_code "$url/realms/bms/.well-known/openid-configuration")" == "200" ]] \
    || echo "Cảnh báo: Keycloak qua tunnel chưa trả 200, đợi thêm rồi chạy '$0 status'."

  cat <<EOF

  Demo online đã sẵn sàng:  $url

  - Giữ máy cắm sạc, không gập máy, không tắt Docker.
  - URL này đổi mỗi lần tunnel chạy lại: nhớ cập nhật dòng "Bản chạy thử trực tuyến"
    trong README.md / README.en.md nếu khác URL đã công bố.
  - Tắt demo:  $0 stop
EOF
}

cmd_stop() {
  if running; then
    say "Tắt cloudflared (pid $(cat "$PID_FILE"))"
    kill "$(cat "$PID_FILE")" 2>/dev/null || true
  else
    say "Tunnel không chạy"
  fi
  rm -f "$PID_FILE"
  say "Gỡ biến URL công khai khỏi .env (bản sao lưu: $STATE/env.bak)"
  strip_env
  if ! docker info >/dev/null 2>&1; then
    say "Docker không chạy, không còn gì để tắt"
  elif [[ "${1:-}" == "--keep" ]]; then
    say "Khởi động lại hệ thống về http://localhost:8000 (make up)"
    (cd "$ROOT" && make up)
  else
    say "Tắt toàn bộ hệ thống (make down; dữ liệu trong volume được giữ)"
    (cd "$ROOT" && make down)
  fi
}

cmd_status() {
  local url
  url="$(tunnel_url)"
  if running; then
    echo "Tunnel: đang chạy (pid $(cat "$PID_FILE"))"
  else
    echo "Tunnel: không chạy"
  fi
  echo "URL:    ${url:-(chưa có)}"
  echo "Gateway cục bộ $ORIGIN: $(http_code "$ORIGIN/")"
  if [[ -n "$url" ]] && running; then
    echo "Công khai $url: $(http_code "$url/")"
    echo "Keycloak qua tunnel: $(http_code "$url/realms/bms/.well-known/openid-configuration")"
  fi
  echo ".env WEB_ORIGIN: $(grep -E '^WEB_ORIGIN=' "$ENV_FILE" 2>/dev/null | cut -d= -f2- || true)"
}

case "${1:-}" in
  start) cmd_start "${2:-}" ;;
  stop) cmd_stop "${2:-}" ;;
  status) cmd_status ;;
  url) tunnel_url ;;
  *) sed -n '21,29p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
