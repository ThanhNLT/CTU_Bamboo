#!/usr/bin/env bash
# Bamboo - DX-OS Open-Core
# @version 1.0.1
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

# Container của dự án thuộc dịch vụ không còn bật: nhóm dịch vụ (profile) đã tắt, như observability, scan sau khi chuyển
# xuống mức RAM 8, hay hasura-test sau kiểm thử. `docker compose up` và `docker compose down` chỉ làm việc với dịch vụ
# đang bật nên để chúng chạy mãi, giữ RAM; `down` còn không xóa được mạng khi chúng còn gắn vào.
#   tools/compose_inactive.sh stop     dừng (sau `make up`)
#   tools/compose_inactive.sh remove   dừng rồi xóa (trước `make down`)
# Dịch vụ bật hay tắt tính theo đúng biến môi trường của lệnh gọi (COMPOSE_FILE, COMPOSE_PROFILES), như docker compose.

set -euo pipefail
cd "$(dirname "$0")/.."

mode=${1:-stop}
case "$mode" in
    stop | remove) ;;
    *) echo "Dùng: $0 stop|remove" >&2; exit 2 ;;
esac

active=" $(docker compose config --services | tr '\n' ' ') "
ids=()
names=()
for id in $(docker compose ps -aq); do
    # Container vừa bị xóa giữa chừng (lệnh run vừa xong): bỏ qua.
    info=$(docker inspect --format \
        '{{index .Config.Labels "com.docker.compose.service"}} {{index .Config.Labels "com.docker.compose.oneoff"}} {{.State.Running}}' \
        "$id" 2> /dev/null) || continue
    read -r service oneoff running <<< "$info"
    # Container của `docker compose run` (kiểm thử, lệnh một lần) không thuộc dịch vụ nào đang chạy nền: không đụng.
    [ "$oneoff" = True ] && continue
    case "$active" in *" $service "*) continue ;; esac
    [ "$mode" = stop ] && [ "$running" != true ] && continue
    ids+=("$id")
    names+=("$service")
done
[ ${#ids[@]} -eq 0 ] && exit 0
echo "$([ "$mode" = stop ] && echo Dừng || echo Gỡ) dịch vụ không còn bật: ${names[*]}" >&2
docker stop "${ids[@]}" > /dev/null
if [ "$mode" = remove ]; then
    docker rm "${ids[@]}" > /dev/null
fi
