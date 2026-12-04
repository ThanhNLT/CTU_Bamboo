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

# Cài và chạy Bamboo bằng một lệnh trên Windows 10/11 (Docker Desktop), từ image dựng sẵn trên GHCR, không cần mã nguồn,
# Git hay make. Trong PowerShell:
#   irm https://raw.githubusercontent.com/ThanhNLT/CTU_Bamboo/main/install.ps1 | iex
# Kho riêng tư (cần GitHub CLI đã `gh auth login`):
#   gh api repos/ThanhNLT/CTU_Bamboo/contents/install.ps1 -H "Accept: application/vnd.github.raw" | Out-String | iex
# Tùy chọn qua biến môi trường, đặt trước lệnh trên (ví dụ $env:BAMBOO_VERSION = "1.0.1"):
#   BAMBOO_VERSION       bản phát hành (mặc định bản mới nhất)
#   BAMBOO_HOME          thư mục cài (mặc định %LOCALAPPDATA%\Bamboo)
#   BAMBOO_COMPOSE       tệp compose.release.yml có sẵn, thay vì tải từ GitHub Release
#   BAMBOO_NO_START=1    chỉ tải và cấu hình, không chạy
#   BAMBOO_BROWSER=0     không tự mở trình duyệt khi xong
#   BAMBOO_FORCE=1       chạy cả khi đang có dự án bamboo khởi động từ thư mục khác (ví dụ bản clone mã nguồn)
# Chạy lại lệnh này để nâng cấp: dữ liệu giữ nguyên trong volume Docker, migration CSDL tự chạy.
# Viết cho Windows PowerShell 5.1 có sẵn trong Windows (không dùng cú pháp chỉ có ở PowerShell 7).

# "Continue": Windows PowerShell 5.1 biến stderr của lệnh ngoài (docker) thành lỗi, "Stop" sẽ dừng cài đặt oan; lỗi
# của cmdlet được bắt bằng -ErrorAction Stop ở từng chỗ.
$ErrorActionPreference = "Continue"
$ProgressPreference = "SilentlyContinue"
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }

$Repo = "ThanhNLT/CTU_Bamboo"
$Version = if ($env:BAMBOO_VERSION) { $env:BAMBOO_VERSION.TrimStart("v") } else { "latest" }
$Dir = if ($env:BAMBOO_HOME) { $env:BAMBOO_HOME } else { Join-Path $env:LOCALAPPDATA "Bamboo" }
$ComposeSrc = $env:BAMBOO_COMPOSE
$Timeout = if ($env:BAMBOO_WAIT_SECONDS) { [int]$env:BAMBOO_WAIT_SECONDS } else { 1800 }
$Url = "http://localhost:8000"
$Utf8 = New-Object Text.UTF8Encoding($false)

function Say($m) { Write-Host "==> " -ForegroundColor Green -NoNewline; Write-Host $m }
function Warn($m) { Write-Host "CẢNH BÁO: " -ForegroundColor Yellow -NoNewline; Write-Host $m }
function Die($m) { Write-Host "LỖI: " -ForegroundColor Red -NoNewline; Write-Host $m; throw "Bamboo: cài đặt dừng" }
function Older($a, $b) { return ([version]$a) -lt ([version]$b) }
function Ver($s) { if ($s -match '(\d+\.\d+\.\d+)') { return $Matches[1] } return "" }
# Kho mã để riêng tư thì tải ẩn danh trả 404: dùng GitHub CLI (gh auth login) của người có quyền đọc kho.
function GhOk { if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { return $false }; gh auth token *> $null; return ($LASTEXITCODE -eq 0) }
$PrivateHint = "kho riêng tư thì cài GitHub CLI (winget install GitHub.cli) rồi chạy: gh auth login"
$DockerHelp = "cài Docker Desktop cho Windows (WSL2 backend): https://docs.docker.com/desktop/setup/install/windows-install/"

function Invoke-Bamboo {
    # --- 1. Kiểm tra máy ------------------------------------------------------------------------------------------------
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { Die "chưa có Docker: $DockerHelp" }
    docker info *> $null
    if ($LASTEXITCODE -ne 0) {
        $exe = Join-Path $env:ProgramFiles "Docker\Docker\Docker Desktop.exe"
        if (Test-Path $exe) {
            Say "Docker Desktop chưa chạy: đang mở Docker Desktop"
            Start-Process $exe
        } else {
            Say "Đang chờ Docker khởi động (mở Docker Desktop)"
        }
        $i = 0
        do {
            Start-Sleep 3
            $i++
            if ($i -gt 60) { Die "Docker không phản hồi sau 3 phút: mở Docker Desktop rồi chạy lại" }
            docker info *> $null
        } while ($LASTEXITCODE -ne 0)
    }

    $engine = Ver (docker version --format "{{.Server.Version}}" 2> $null)
    $compose = Ver (docker compose version --short 2> $null)
    if (-not $compose) { Die "chưa có Docker Compose v2 (lệnh docker compose): $DockerHelp" }
    if ($engine -and (Older $engine "25.0.0")) { Die "Docker Engine $engine quá cũ, cần 25 trở lên: $DockerHelp" }
    if (Older $compose "2.23.1") { Die "Docker Compose $compose quá cũ, cần 2.23.1 trở lên: cập nhật Docker Desktop" }

    $mem = [int64](docker info --format "{{.MemTotal}}" 2> $null)
    $ncpu = [int](docker info --format "{{.NCPU}}" 2> $null)
    $arch = (docker info --format "{{.Architecture}}" 2> $null)
    $mb = [int]($mem / 1MB)
    Say "Docker $engine, Compose $compose, $arch, $ncpu lõi, $mb MB RAM"
    if ($mb -gt 0 -and $mb -lt 7000) {
        Warn "Docker chỉ thấy $mb MB RAM: AI (trợ lý, OCR) sẽ tắt. Đặt memory=12GB trong $env:UserProfile\.wslconfig rồi chạy wsl --shutdown"
    }
    Say "Docker Desktop: giới hạn ổ đĩa ảo cần từ 40 GB (Settings > Resources > Advanced > Disk usage limit)"

    New-Item -ItemType Directory -Force -Path $Dir -ErrorAction Stop | Out-Null
    $script:Dir = (Resolve-Path $Dir).Path.TrimEnd("\")
    $other = docker ps -a --filter label=com.docker.compose.project=bamboo `
        --format '{{.Label "com.docker.compose.project.working_dir"}}' 2> $null |
        Sort-Object -Unique | Where-Object { $_ -and $_ -ne $Dir } | Select-Object -First 1
    if ($other -and $env:BAMBOO_FORCE -ne "1") {
        Die "đang có Bamboo chạy từ $other. Dừng nó trước (cd $other; docker compose down), hoặc đặt `$env:BAMBOO_FORCE = '1' để thay bằng bản cài này (dữ liệu dùng chung)"
    }

    # --- 2. Tải cấu hình ------------------------------------------------------------------------------------------------
    $target = Join-Path $Dir "compose.release.yml"
    $tmp = "$target.new"
    if ($ComposeSrc) {
        Copy-Item $ComposeSrc $tmp -Force -ErrorAction Stop
        $script:Version = Ver ((Select-String -Path $tmp -Pattern '^# @version ' | Select-Object -First 1).Line)
        Say "Dùng cấu hình $ComposeSrc (Bamboo $Version)"
    } else {
        if ($Version -eq "latest") {
            try {
                $r = Invoke-WebRequest "https://api.github.com/repos/$Repo/releases/latest" -UseBasicParsing -ErrorAction Stop
                $script:Version = ((ConvertFrom-Json $r.Content).tag_name).TrimStart("v")
            } catch {
                if (GhOk) { $script:Version = (gh release view -R $Repo --json tagName -q .tagName 2> $null) -replace "^v", "" }
                if ($Version -notmatch '^\d') { Die "không đọc được bản phát hành mới nhất từ GitHub (kiểm tra Internet; $PrivateHint; hoặc đặt `$env:BAMBOO_VERSION)" }
            }
        }
        Say "Tải cấu hình Bamboo $Version"
        $src = "https://github.com/$Repo/releases/download/v$Version/compose.release.yml"
        $ok = $false
        for ($n = 1; $n -le 3 -and -not $ok; $n++) {
            try { Invoke-WebRequest $src -OutFile $tmp -UseBasicParsing -ErrorAction Stop; $ok = $true } catch { Start-Sleep 2 }
        }
        if (-not $ok -and (GhOk)) {
            gh release download "v$Version" -R $Repo -p compose.release.yml -O $tmp --clobber
            $ok = ($LASTEXITCODE -eq 0)
        }
        if (-not $ok) { Die "không tải được compose.release.yml của bản $Version (https://github.com/$Repo/releases; $PrivateHint)" }
    }
    if (-not (Select-String -Path $tmp -Pattern '^services:' -Quiet)) { Die "tệp cấu hình tải về không hợp lệ" }
    Move-Item $tmp $target -Force -ErrorAction Stop

    # --- 3. Cấu hình theo máy (.env) ------------------------------------------------------------------------------------
    # Như tools/ram_profile.sh của `make up`. Khối giữa hai dòng đánh dấu được viết lại mỗi lần cài; dòng người dùng tự
    # thêm ngoài khối được giữ và thắng giá trị tự chọn.
    $ram = if ($mb -ge 24576) { 32 } elseif ($mb -ge 12288) { 16 } else { 8 }
    $reserve = [Math]::Max(1, [int][Math]::Floor($ncpu / 4))
    $cpus = [Math]::Max(0, $ncpu - $reserve)
    $envFile = Join-Path $Dir ".env"
    $user = @()
    if (Test-Path $envFile) {
        $skip = $false
        foreach ($l in [IO.File]::ReadAllLines($envFile)) {
            if ($l -like "# >>> bamboo-install*") { $skip = $true; continue }
            if ($l -like "# <<< bamboo-install*") { $skip = $false; continue }
            if (-not $skip) { $user += $l }
        }
    }
    $block = New-Object Collections.Generic.List[string]
    $block.Add("COMPOSE_FILE=compose.release.yml")
    function Add-Var($k, $v) { if (-not ($user | Where-Object { $_ -match "^\s*$k=" })) { $block.Add("$k=$v") } }
    Add-Var "BAMBOO_CPU_LIMIT" $cpus
    if ($arch -match "aarch64|arm64") {
        Add-Var "BAMBOO_DB_IMAGE" "imresamu/postgis:17-3.5"
        Add-Var "BAMBOO_DB_PLATFORM" "linux/arm64"
        Add-Var "BAMBOO_CLAMAV_IMAGE" "clamav/clamav-debian:1.4"
    }
    if ($ram -eq 8) {
        Add-Var "OLLAMA_MAX_LOADED_MODELS" "1"
        Add-Var "AI_KEEP_ALIVE" "2m"
        Add-Var "OCR_IDLE_SECONDS" "120"
        Add-Var "KEYCLOAK_HEAP" '"-Xms64m -Xmx384m"'
        Add-Var "FLOWABLE_JAVA_OPTS" '"-Xms64m -Xmx384m"'
        Add-Var "KAFKA_HEAP" '"-Xms64m -Xmx384m"'
        Add-Var "TIKA_JAVA_OPTS" '"-Xmx384m"'
        Add-Var "MEILI_MAX_INDEXING_MEMORY" '"256 MiB"'
        Add-Var "KEYCLOAK_DB_POOL" "10"
        Add-Var "GATEWAY_WORKERS" "1"
        Add-Var "SLEEPER_IDLE_SECONDS" "120"
        Add-Var "PG_SHARED_BUFFERS" "128MB"
        Add-Var "PG_EFFECTIVE_CACHE_SIZE" "1GB"
        Add-Var "PG_WORK_MEM" "4MB"
        Add-Var "PG_MAINTENANCE_WORK_MEM" "64MB"
    } else {
        Add-Var "COMPOSE_PROFILES" "observability,scan"
        Add-Var "OTEL_EXPORTER_OTLP_ENDPOINT" "http://otel-collector:4318"
        Add-Var "CLAMAV_HOST" "clamav"
        Add-Var "GATEWAY_WORKERS" ([Math]::Min(4, [Math]::Max(2, [int][Math]::Floor($ncpu / 2))))
    }
    if ($ram -eq 16) {
        Add-Var "PG_SHARED_BUFFERS" "512MB"
        Add-Var "PG_EFFECTIVE_CACHE_SIZE" "4GB"
        Add-Var "PG_WORK_MEM" "16MB"
        Add-Var "PG_MAINTENANCE_WORK_MEM" "256MB"
    } elseif ($ram -eq 32) {
        Add-Var "OLLAMA_MAX_LOADED_MODELS" "3"
        Add-Var "AI_KEEP_ALIVE" "15m"
        Add-Var "KEYCLOAK_HEAP" '"-Xms256m -Xmx1g"'
        Add-Var "FLOWABLE_JAVA_OPTS" '"-Xms256m -Xmx1g"'
        Add-Var "KAFKA_HEAP" '"-Xms256m -Xmx1g"'
        Add-Var "DEBEZIUM_JAVA_OPTS" '"-Xms128m -Xmx768m"'
        Add-Var "TIKA_JAVA_OPTS" '"-Xmx1g"'
        Add-Var "MEILI_MAX_INDEXING_MEMORY" '"1 GiB"'
        Add-Var "KEYCLOAK_DB_POOL" "30"
        Add-Var "ACTIONS_DB_POOL" "20"
        Add-Var "SLEEPER_IDLE_SECONDS" "900"
        Add-Var "PG_SHARED_BUFFERS" "1GB"
        Add-Var "PG_EFFECTIVE_CACHE_SIZE" "8GB"
        Add-Var "PG_WORK_MEM" "32MB"
        Add-Var "PG_MAINTENANCE_WORK_MEM" "512MB"
    }
    $lines = @("# >>> bamboo-install: tự sinh theo máy khi cài, viết lại mỗi lần cài; muốn đổi thì thêm dòng ngoài khối này") +
        $block + @("# <<< bamboo-install") + $user
    [IO.File]::WriteAllText($envFile, (($lines -join "`n") + "`n"), $Utf8)
    Say "Mức RAM $ram, giới hạn CPU $cpus/$ncpu lõi cho dịch vụ nặng (sửa ở $envFile)"

    # Lệnh `bamboo` để dừng, chạy, xem nhật ký, nâng cấp, gỡ; thư mục cài được thêm vào PATH của người dùng.
    $helper = @'
@echo off
setlocal
cd /d "%~dp0"
if "%1"=="start" docker compose up -d --remove-orphans & goto :eof
if "%1"=="stop" docker compose stop & goto :eof
if "%1"=="status" docker compose ps & goto :eof
if "%1"=="logs" docker compose logs -f --tail 100 %2 %3 %4 & goto :eof
if "%1"=="update" powershell -NoProfile -ExecutionPolicy Bypass -Command "$env:BAMBOO_HOME='%~dp0'; $env:BAMBOO_VERSION='%2'; try { $s = irm https://raw.githubusercontent.com/ThanhNLT/CTU_Bamboo/main/install.ps1 } catch { $s = gh api repos/ThanhNLT/CTU_Bamboo/contents/install.ps1 -H 'Accept: application/vnd.github.raw' | Out-String }; iex $s" & goto :eof
if "%1"=="uninstall" goto :uninstall
echo bamboo start ^| stop ^| status ^| logs [dich vu] ^| update [X.Y.Z] ^| uninstall
echo Truc tiep: cd /d %~dp0 ^&^& docker compose ^<lenh^>
goto :eof
:uninstall
set /p ok=Xoa toan bo du lieu Bamboo (CSDL, tep, khoa OpenBao) va thu muc %~dp0? Go yes de xac nhan:
if not "%ok%"=="yes" exit /b 1
docker compose down -v --remove-orphans
cd /d "%TEMP%"
rmdir /s /q "%~dp0"
'@
    [IO.File]::WriteAllText((Join-Path $Dir "bamboo.cmd"), ($helper -replace "`r?`n", "`r`n"), (New-Object Text.ASCIIEncoding))
    $path = [Environment]::GetEnvironmentVariable("Path", "User")
    if (-not (($path -split ";") -contains $Dir)) {
        [Environment]::SetEnvironmentVariable("Path", (($path.TrimEnd(";") + ";" + $Dir).TrimStart(";")), "User")
        $env:Path = "$env:Path;$Dir"
    }

    if ($env:BAMBOO_NO_START -eq "1") { Say "Đã cấu hình ở $Dir; chạy: bamboo start"; return }

    # --- 4. Tải image và chạy -------------------------------------------------------------------------------------------
    Push-Location $Dir
    try {
        Say "Tải image (lần đầu khoảng 20 GB, các lần sau chỉ tải phần thay đổi)"
        $n = 0
        while ($true) {
            docker compose pull
            if ($LASTEXITCODE -eq 0) { break }
            $n++
            # Image riêng tư trên GHCR: đăng nhập bằng token của GitHub CLI (cần quyền read:packages) rồi thử lại.
            if ($n -eq 1 -and (GhOk)) {
                gh auth token | docker login ghcr.io -u (gh api user -q .login) --password-stdin *> $null
                if ($LASTEXITCODE -eq 0) { Say "Đã đăng nhập ghcr.io bằng tài khoản GitHub CLI" }
            }
            if ($n -ge 3) { Die "tải image lỗi 3 lần liên tiếp: mạng, ổ đĩa Docker đầy (docker system df), hoặc image riêng tư (gh auth refresh -s read:packages rồi chạy lại)" }
            Warn "tải image lỗi, thử lại ($n/3); phần đã tải được giữ lại"
            Start-Sleep 5
        }
        Say "Khởi động: migration CSDL, dữ liệu demo, OpenBao, S3, BPMN, metadata Hasura tự chạy theo thứ tự"
        docker compose up -d --remove-orphans --quiet-pull
        if ($LASTEXITCODE -ne 0) { Die "docker compose up lỗi; xem: cd $Dir; docker compose ps -a" }

        # Như tools/ci/wait-ready.sh: job khởi tạo thoát 0, dịch vụ chính healthy.
        $watch = [Diagnostics.Stopwatch]::StartNew()
        $last = ""
        while ($true) {
            $st = @{}
            foreach ($l in (docker compose ps -a --format "{{.Service}}|{{.State}}|{{.Health}}|{{.ExitCode}}" 2> $null)) {
                $f = $l -split "\|"
                if ($f.Count -ge 4) { $st[$f[0]] = $f }
            }
            $pending = @()
            foreach ($job in "migrate", "seed", "openbao-init", "bootstrap") {
                $f = $st[$job]
                if ($f -and $f[1] -eq "exited" -and $f[3] -ne "0") {
                    docker compose logs --tail 40 $job
                    Die "bước khởi tạo $job lỗi (mã $($f[3])); xem: cd $Dir; docker compose logs $job"
                }
                if (-not $f -or $f[1] -ne "exited") { $pending += $job }
            }
            foreach ($svc in "db", "keycloak", "flowable", "hasura", "openbao", "seaweedfs", "actions", "web", "gateway") {
                $f = $st[$svc]
                if (-not $f -or $f[1] -ne "running" -or $f[2] -ne "healthy") { $pending += $svc }
            }
            if ($pending.Count -eq 0) { break }
            $s = [int]$watch.Elapsed.TotalSeconds
            if ($s -gt $Timeout) { Die "quá $Timeout giây vẫn chờ: $($pending -join ' '); xem: cd $Dir; docker compose ps -a" }
            $now = $pending -join " "
            if ($now -ne $last) { Write-Host "   [${s}s] đang chờ: $now"; $last = $now }
            Start-Sleep 5
        }
    } finally { Pop-Location }

    Say "Bamboo $Version đã chạy sau $([int]$watch.Elapsed.TotalSeconds) giây"
    Write-Host ""
    Write-Host "  Mở:          $Url  (dùng đúng localhost)"
    Write-Host "  Đăng nhập:   Đăng nhập bằng tài khoản tập đoàn, tài khoản tgd, mật khẩu demo-password"
    Write-Host "               (các tài khoản demo khác: https://github.com/$Repo#cơ-sở-dữ-liệu-demo)"
    Write-Host "  Điều khiển:  bamboo start | stop | status | logs | update | uninstall  (mở cửa sổ PowerShell mới)"
    Write-Host "  Thư mục:     $Dir"
    Write-Host ""
    if ($env:BAMBOO_BROWSER -ne "0") { try { Start-Process $Url } catch { } }
}

# `irm | iex` chạy trong phiên PowerShell của người dùng: lỗi dừng cài đặt mà không đóng cửa sổ.
try { Invoke-Bamboo } catch { if ($_.Exception.Message -ne "Bamboo: cài đặt dừng") { Write-Host "LỖI: $($_.Exception.Message)" -ForegroundColor Red } }
