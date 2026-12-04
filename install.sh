#!/bin/sh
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

# Cài và chạy Bamboo bằng một lệnh, từ image dựng sẵn trên GHCR, không cần mã nguồn hay công cụ dựng (Linux, macOS, WSL2):
#   curl -fsSL https://raw.githubusercontent.com/ThanhNLT/CTU_Bamboo/main/install.sh | sh
# Kho riêng tư (cần GitHub CLI đã `gh auth login`):
#   gh api repos/ThanhNLT/CTU_Bamboo/contents/install.sh -H "Accept: application/vnd.github.raw" | sh
# Tùy chọn (truyền sau `sh -s --`, hoặc đặt biến môi trường tương ứng):
#   --version X.Y.Z   bản phát hành (BAMBOO_VERSION, mặc định bản mới nhất)
#   --dir DIR         thư mục cài (BAMBOO_HOME, mặc định ~/.bamboo)
#   --compose FILE    dùng tệp compose.release.yml có sẵn thay vì tải từ GitHub Release (BAMBOO_COMPOSE)
#   --no-start        chỉ tải và cấu hình, không chạy
#   --no-browser      không tự mở trình duyệt khi xong
#   --force           chạy cả khi đang có dự án bamboo khởi động từ thư mục khác (ví dụ bản clone mã nguồn)
# Chạy lại lệnh này để nâng cấp: dữ liệu giữ nguyên trong volume Docker, migration CSDL tự chạy.
# Viết cho POSIX sh (Ubuntu chạy `sh` là dash), không dùng cú pháp riêng của bash.

set -eu

REPO="ThanhNLT/CTU_Bamboo"
VERSION="${BAMBOO_VERSION:-latest}"
DIR="${BAMBOO_HOME:-$HOME/.bamboo}"
COMPOSE_SRC="${BAMBOO_COMPOSE:-}"
START=1
BROWSER="${BAMBOO_BROWSER:-1}"
FORCE="${BAMBOO_FORCE:-0}"
TIMEOUT="${BAMBOO_WAIT_SECONDS:-1800}"
URL="http://localhost:8000"

if [ -t 1 ]; then
    B=$(printf '\033[1m') G=$(printf '\033[32m') Y=$(printf '\033[33m') R=$(printf '\033[31m') N=$(printf '\033[0m')
else
    B="" G="" Y="" R="" N=""
fi
say() { printf '%s==>%s %s\n' "$G$B" "$N" "$*"; }
warn() { printf '%sCẢNH BÁO:%s %s\n' "$Y$B" "$N" "$*" >&2; }
die() {
    printf '%sLỖI:%s %s\n' "$R$B" "$N" "$*" >&2
    exit 1
}

while [ $# -gt 0 ]; do
    case "$1" in
        --version) VERSION="${2:?thiếu giá trị cho --version}" && shift ;;
        --dir) DIR="${2:?thiếu giá trị cho --dir}" && shift ;;
        --compose) COMPOSE_SRC="${2:?thiếu giá trị cho --compose}" && shift ;;
        --no-start) START=0 ;;
        --no-browser) BROWSER=0 ;;
        --force) FORCE=1 ;;
        -h | --help)
            sed -n '/^# Cài và chạy/,/^# Chạy lại/p' "$0" 2> /dev/null | sed 's/^# \{0,1\}//' || true
            exit 0
            ;;
        *) die "tùy chọn không hiểu: $1 (xem --help)" ;;
    esac
    shift
done
VERSION="${VERSION#v}"

# So sánh phiên bản a.b.c: trả 0 khi $1 < $2.
older() { awk -v a="$1" -v b="$2" 'BEGIN { split(a, x, "."); split(b, y, "."); for (i = 1; i <= 3; i++) { if (x[i] + 0 != y[i] + 0) exit !(x[i] + 0 < y[i] + 0) } exit 1 }'; }

OS=$(uname -s)
docker_help() {
    case "$OS" in
        Darwin) echo "cài Docker Desktop cho Mac: https://docs.docker.com/desktop/setup/install/mac-install/" ;;
        Linux)
            if grep -qi microsoft /proc/version 2> /dev/null; then
                echo "cài Docker Desktop cho Windows (bật WSL integration cho bản phân phối này): https://docs.docker.com/desktop/setup/install/windows-install/"
            else
                echo "cài Docker Engine và Compose v2: https://docs.docker.com/engine/install/ (nhanh: curl -fsSL https://get.docker.com | sudo sh)"
            fi
            ;;
        *) echo "cài Docker: https://docs.docker.com/get-docker/" ;;
    esac
}

mkdir -p "$DIR"
DIR=$(cd "$DIR" && pwd)

# --- 1. Kiểm tra máy ----------------------------------------------------------------------------------------------------
command -v curl > /dev/null 2>&1 || die "cần curl để tải tệp cấu hình"
command -v docker > /dev/null 2>&1 || die "chưa có Docker: $(docker_help)"

if ! docker info > /dev/null 2>&1; then
    if docker info 2>&1 | grep -qi "permission denied"; then
        die "người dùng $(id -un) chưa được dùng Docker: sudo usermod -aG docker $(id -un), đăng xuất rồi đăng nhập lại"
    fi
    if [ "$OS" = Darwin ] && [ -d /Applications/Docker.app ]; then
        say "Docker Desktop chưa chạy: đang mở Docker Desktop"
        open -g -a Docker
    else
        say "Đang chờ Docker khởi động (mở Docker Desktop hoặc chạy: sudo systemctl start docker)"
    fi
    i=0
    until docker info > /dev/null 2>&1; do
        i=$((i + 1))
        [ "$i" -gt 60 ] && die "Docker không phản hồi sau 3 phút: mở Docker Desktop (hoặc sudo systemctl start docker) rồi chạy lại"
        sleep 3
    done
fi

engine=$(docker version --format '{{.Server.Version}}' 2> /dev/null | sed -n 's/^v\{0,1\}\([0-9][0-9.]*\).*/\1/p' | head -n1 || true)
compose=$(docker compose version --short 2> /dev/null | sed -n 's/^v\{0,1\}\([0-9][0-9.]*\).*/\1/p' | head -n1 || true)
[ -n "$compose" ] || die "chưa có Docker Compose v2 (lệnh docker compose): $(docker_help)"
if [ -n "$engine" ] && older "$engine" 25.0.0; then die "Docker Engine $engine quá cũ, cần 25 trở lên: $(docker_help)"; fi
# `configs.content` trong compose.release.yml cần Compose 2.23.1.
if older "$compose" 2.23.1; then die "Docker Compose $compose quá cũ, cần 2.23.1 trở lên (khuyên 2.34+): $(docker_help)"; fi

mem=$(docker info --format '{{.MemTotal}}' 2> /dev/null || echo 0)
ncpu=$(docker info --format '{{.NCPU}}' 2> /dev/null || echo 0)
arch=$(docker info --format '{{.Architecture}}' 2> /dev/null || uname -m)
root=$(docker info --format '{{.DockerRootDir}}' 2> /dev/null || true)
case "$mem" in '' | *[!0-9]*) mem=0 ;; esac
case "$ncpu" in '' | *[!0-9]*) ncpu=0 ;; esac
mb=$((mem / 1024 / 1024))
say "Docker $engine, Compose $compose, $arch, $ncpu lõi, $mb MB RAM"
if [ "$mb" -gt 0 ] && [ "$mb" -lt 7000 ]; then
    if grep -qi microsoft /proc/version 2> /dev/null; then
        warn "Docker chỉ thấy $mb MB RAM: AI (trợ lý, OCR) sẽ tắt. Đặt memory=12GB trong %UserProfile%\\.wslconfig rồi wsl --shutdown"
    else
        warn "Docker chỉ thấy $mb MB RAM: AI (trợ lý, OCR) sẽ tắt; cấp từ 8 GB cho Docker để chạy đầy đủ"
    fi
fi
# Linux: thư mục dữ liệu Docker nằm trên máy, đo được chỗ trống; Docker Desktop dùng ổ đĩa ảo, chỉ nhắc giới hạn.
need_gb=30
if [ -n "$root" ] && [ -d "$root" ]; then
    free_gb=$(df -Pk "$root" 2> /dev/null | awk 'NR == 2 { print int($4 / 1024 / 1024) }')
    if [ -n "$free_gb" ] && [ "$free_gb" -lt "$need_gb" ]; then
        warn "$root chỉ còn $free_gb GB trống; image của Bamboo cần khoảng $need_gb GB"
    fi
elif [ "$OS" = Darwin ] || grep -qi microsoft /proc/version 2> /dev/null; then
    say "Docker Desktop: giới hạn ổ đĩa ảo cần từ 40 GB (Settings > Resources > Advanced > Disk usage limit)"
fi

# Một dự án compose tên bamboo đã chạy từ thư mục khác (bản clone mã nguồn, `make up`) dùng chung volume và tên container:
# chạy tiếp sẽ thay container của nó bằng image dựng sẵn.
other=$(docker ps -a --filter label=com.docker.compose.project=bamboo \
    --format '{{.Label "com.docker.compose.project.working_dir"}}' 2> /dev/null | sort -u | grep -v "^$DIR\$" | head -n1 || true)
if [ -n "$other" ] && [ "$FORCE" != 1 ]; then
    die "đang có Bamboo chạy từ $other. Dừng nó trước (cd $other && docker compose down), hoặc thêm --force để thay bằng bản cài này (dữ liệu dùng chung)"
fi

# --- 2. Tải cấu hình ----------------------------------------------------------------------------------------------------
# Kho mã để riêng tư thì tải ẩn danh trả 404: dùng GitHub CLI (`gh auth login`) của người có quyền đọc kho.
gh_ok() { command -v gh > /dev/null 2>&1 && gh auth token > /dev/null 2>&1; }
PRIVATE_HINT="kho riêng tư thì cài GitHub CLI (https://cli.github.com) rồi chạy: gh auth login"
if [ -z "$COMPOSE_SRC" ] && [ "$VERSION" = latest ]; then
    tag=$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$REPO/releases/latest" 2> /dev/null || true)
    VERSION="${tag##*/tag/v}"
    case "$VERSION" in [0-9]*) ;; *) VERSION=$(gh_ok && gh release view -R "$REPO" --json tagName -q .tagName 2> /dev/null || true) && VERSION="${VERSION#v}" ;; esac
    case "$VERSION" in [0-9]*) ;; *) die "không đọc được bản phát hành mới nhất từ GitHub (kiểm tra Internet; $PRIVATE_HINT; hoặc dùng --version X.Y.Z)" ;; esac
fi

tmp="$DIR/.compose.release.yml.new"
trap 'rm -f "$tmp"' EXIT INT TERM
if [ -n "$COMPOSE_SRC" ]; then
    cp "$COMPOSE_SRC" "$tmp"
    VERSION=$(sed -n 's/^# @version //p' "$tmp" | head -n1)
    say "Dùng cấu hình $COMPOSE_SRC (Bamboo ${VERSION:-?})"
else
    say "Tải cấu hình Bamboo $VERSION"
    curl -fsSL --retry 3 --retry-delay 2 -o "$tmp" \
        "https://github.com/$REPO/releases/download/v$VERSION/compose.release.yml" 2> /dev/null ||
        { gh_ok && gh release download "v$VERSION" -R "$REPO" -p compose.release.yml -O "$tmp" --clobber; } ||
        die "không tải được compose.release.yml của bản $VERSION (https://github.com/$REPO/releases; $PRIVATE_HINT)"
fi
grep -q '^services:' "$tmp" || die "tệp cấu hình tải về không hợp lệ"
mv "$tmp" "$DIR/compose.release.yml"

# --- 3. Cấu hình theo máy (.env) ----------------------------------------------------------------------------------------
# Như tools/ram_profile.sh của `make up`. Khối giữa hai dòng đánh dấu được viết lại mỗi lần cài; dòng người dùng tự thêm
# ngoài khối được giữ và thắng giá trị tự chọn.
if [ "$mb" -ge 24576 ]; then ram=32; elif [ "$mb" -ge 12288 ]; then ram=16; else ram=8; fi
reserve=$((ncpu / 4))
[ "$reserve" -lt 1 ] && reserve=1
cpus=$((ncpu - reserve))
[ "$cpus" -lt 1 ] && cpus=0
env="$DIR/.env"
touch "$env"
user=$(awk '/^# >>> bamboo-install/ { skip = 1; next } /^# <<< bamboo-install/ { skip = 0; next } !skip' "$env")
block=""
add() { printf '%s\n' "$user" | grep -q "^[[:space:]]*$1=" || block="$block$1=$2
"; }
block="COMPOSE_FILE=compose.release.yml
"
add BAMBOO_CPU_LIMIT "$cpus"
case "$arch" in
    aarch64 | arm64)
        add BAMBOO_DB_IMAGE imresamu/postgis:17-3.5
        add BAMBOO_DB_PLATFORM linux/arm64
        add BAMBOO_CLAMAV_IMAGE clamav/clamav-debian:1.4
        ;;
esac
if [ "$ram" = 8 ]; then
    add OLLAMA_MAX_LOADED_MODELS 1
    add AI_KEEP_ALIVE 2m
    add OCR_IDLE_SECONDS 120
    add KEYCLOAK_HEAP "\"-Xms64m -Xmx384m\""
    add FLOWABLE_JAVA_OPTS "\"-Xms64m -Xmx384m\""
    add KAFKA_HEAP "\"-Xms64m -Xmx384m\""
    add TIKA_JAVA_OPTS "\"-Xmx384m\""
    add MEILI_MAX_INDEXING_MEMORY "\"256 MiB\""
    add KEYCLOAK_DB_POOL 10
    add GATEWAY_WORKERS 1
    add SLEEPER_IDLE_SECONDS 120
    add PG_SHARED_BUFFERS 128MB
    add PG_EFFECTIVE_CACHE_SIZE 1GB
    add PG_WORK_MEM 4MB
    add PG_MAINTENANCE_WORK_MEM 64MB
else
    add COMPOSE_PROFILES observability,scan
    add OTEL_EXPORTER_OTLP_ENDPOINT http://otel-collector:4318
    add CLAMAV_HOST clamav
    gw=$((ncpu / 2))
    [ "$gw" -lt 2 ] && gw=2
    [ "$gw" -gt 4 ] && gw=4
    add GATEWAY_WORKERS "$gw"
fi
if [ "$ram" = 16 ]; then
    add PG_SHARED_BUFFERS 512MB
    add PG_EFFECTIVE_CACHE_SIZE 4GB
    add PG_WORK_MEM 16MB
    add PG_MAINTENANCE_WORK_MEM 256MB
elif [ "$ram" = 32 ]; then
    add OLLAMA_MAX_LOADED_MODELS 3
    add AI_KEEP_ALIVE 15m
    add KEYCLOAK_HEAP "\"-Xms256m -Xmx1g\""
    add FLOWABLE_JAVA_OPTS "\"-Xms256m -Xmx1g\""
    add KAFKA_HEAP "\"-Xms256m -Xmx1g\""
    add DEBEZIUM_JAVA_OPTS "\"-Xms128m -Xmx768m\""
    add TIKA_JAVA_OPTS "\"-Xmx1g\""
    add MEILI_MAX_INDEXING_MEMORY "\"1 GiB\""
    add KEYCLOAK_DB_POOL 30
    add ACTIONS_DB_POOL 20
    add SLEEPER_IDLE_SECONDS 900
    add PG_SHARED_BUFFERS 1GB
    add PG_EFFECTIVE_CACHE_SIZE 8GB
    add PG_WORK_MEM 32MB
    add PG_MAINTENANCE_WORK_MEM 512MB
fi
{
    echo "# >>> bamboo-install: tự sinh theo máy khi cài, viết lại mỗi lần cài; muốn đổi thì thêm dòng ngoài khối này"
    printf '%s' "$block"
    echo "# <<< bamboo-install"
    [ -n "$user" ] && printf '%s\n' "$user"
} > "$env.new"
mv "$env.new" "$env"
say "Mức RAM $ram, giới hạn CPU ${cpus:-0}/$ncpu lõi cho dịch vụ nặng (sửa ở $env)"

# Lệnh `bamboo` để dừng, chạy, xem nhật ký, nâng cấp, gỡ.
cat > "$DIR/bamboo" << 'HELPER'
#!/bin/sh
# Điều khiển bản Bamboo đã cài bằng install.sh.
set -eu
cd "$(dirname "$(readlink "$0" 2> /dev/null || echo "$0")")"
case "${1:-help}" in
    start) docker compose up -d --remove-orphans ;;
    stop) docker compose stop ;;
    status) docker compose ps ;;
    logs) shift && docker compose logs -f --tail 100 "$@" ;;
    update)
        shift
        { curl -fsSL https://raw.githubusercontent.com/ThanhNLT/CTU_Bamboo/main/install.sh 2> /dev/null ||
            gh api repos/ThanhNLT/CTU_Bamboo/contents/install.sh -H "Accept: application/vnd.github.raw"; } |
            sh -s -- --dir "$PWD" "$@"
        ;;
    uninstall)
        printf 'Xóa toàn bộ dữ liệu Bamboo (CSDL, tệp, khóa OpenBao) và thư mục %s? Gõ yes để xác nhận: ' "$PWD"
        read -r ok < /dev/tty
        [ "$ok" = yes ] || exit 1
        docker compose down -v --remove-orphans
        rm -f "$HOME/.local/bin/bamboo"
        rm -rf "$PWD"
        ;;
    *)
        echo "bamboo start | stop | status | logs [dịch vụ] | update [--version X.Y.Z] | uninstall"
        echo "Trực tiếp: cd $PWD && docker compose <lệnh>"
        ;;
esac
HELPER
chmod +x "$DIR/bamboo"
bin=""
case ":$PATH:" in *":$HOME/.local/bin:"*) mkdir -p "$HOME/.local/bin" && ln -sf "$DIR/bamboo" "$HOME/.local/bin/bamboo" && bin=bamboo ;; esac
[ -n "$bin" ] || bin="$DIR/bamboo"

[ "$START" = 1 ] || {
    say "Đã cấu hình ở $DIR; chạy: $bin start"
    exit 0
}

# --- 4. Tải image và chạy -----------------------------------------------------------------------------------------------
cd "$DIR"
say "Tải image (lần đầu khoảng 20 GB, các lần sau chỉ tải phần thay đổi)"
n=0
until docker compose pull; do
    n=$((n + 1))
    # Image riêng tư trên GHCR: đăng nhập bằng token của GitHub CLI (cần quyền read:packages) rồi thử lại.
    if [ "$n" = 1 ] && gh_ok; then
        gh auth token | docker login ghcr.io -u "$(gh api user -q .login)" --password-stdin > /dev/null 2>&1 &&
            say "Đã đăng nhập ghcr.io bằng tài khoản GitHub CLI"
    fi
    [ "$n" -ge 3 ] && die "tải image lỗi 3 lần liên tiếp: mạng, ổ đĩa Docker đầy (docker system df), hoặc image riêng tư (gh auth refresh -s read:packages rồi chạy lại)"
    warn "tải image lỗi, thử lại ($n/3); phần đã tải được giữ lại"
    sleep 5
done
say "Khởi động: migration CSDL, dữ liệu demo, OpenBao, S3, BPMN, metadata Hasura tự chạy theo thứ tự"
docker compose up -d --remove-orphans --quiet-pull

# Như tools/ci/wait-ready.sh: job khởi tạo thoát 0, dịch vụ chính healthy.
start=$(date +%s)
last=""
while :; do
    st=$(docker compose ps -a --format '{{.Service}}|{{.State}}|{{.Health}}|{{.ExitCode}}' 2> /dev/null || true)
    pending=""
    for job in migrate seed openbao-init bootstrap; do
        line=$(printf '%s\n' "$st" | awk -F'|' -v s="$job" '$1 == s')
        state=$(printf '%s' "$line" | cut -d'|' -f2)
        code=$(printf '%s' "$line" | cut -d'|' -f4)
        if [ "$state" = exited ] && [ "$code" != 0 ]; then
            docker compose logs --tail 40 "$job" >&2
            die "bước khởi tạo $job lỗi (mã $code); xem: cd $DIR && docker compose logs $job"
        fi
        [ "$state" = exited ] || pending="$pending $job"
    done
    for svc in db keycloak flowable hasura openbao seaweedfs actions web gateway; do
        line=$(printf '%s\n' "$st" | awk -F'|' -v s="$svc" '$1 == s')
        [ "$(printf '%s' "$line" | cut -d'|' -f2-3)" = "running|healthy" ] || pending="$pending $svc"
    done
    [ -z "$pending" ] && break
    elapsed=$(($(date +%s) - start))
    [ "$elapsed" -gt "$TIMEOUT" ] && die "quá $TIMEOUT giây vẫn chờ:$pending; xem: cd $DIR && docker compose ps -a"
    if [ "$pending" != "$last" ]; then
        printf '   [%ss] đang chờ:%s\n' "$elapsed" "$pending"
        last="$pending"
    fi
    sleep 5
done

say "Bamboo $VERSION đã chạy sau $(($(date +%s) - start)) giây"
cat << EOF

  Mở:          ${B}$URL${N}  (dùng đúng localhost)
  Đăng nhập:   Đăng nhập bằng tài khoản tập đoàn, tài khoản ${B}tgd${N}, mật khẩu ${B}demo-password${N}
               (các tài khoản demo khác: https://github.com/$REPO#cơ-sở-dữ-liệu-demo)
  Điều khiển:  $bin start | stop | status | logs | update | uninstall
  Thư mục:     $DIR

EOF
if [ "$BROWSER" = 1 ] && [ -t 1 ]; then
    if [ "$OS" = Darwin ]; then
        open "$URL" 2> /dev/null || true
    elif command -v wslview > /dev/null 2>&1; then
        wslview "$URL" 2> /dev/null || true
    elif command -v xdg-open > /dev/null 2>&1 && [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then
        xdg-open "$URL" > /dev/null 2>&1 || true
    fi
fi
