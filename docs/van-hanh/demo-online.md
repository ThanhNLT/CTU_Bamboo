<!--
  Bamboo - DX-OS Open-Core
  @version 1.0.0
  @author CTUBamboo
  @copyright Copyright 2026 Bamboo
  @license Apache-2.0
  @see https://github.com/ThanhNLT/CTU_Bamboo, Bamboo project

  Licensed under the Apache License, Version 2.0 (the "License");
  you may not use this file except in compliance with the License.
  You may obtain a copy of the License at

      http://www.apache.org/licenses/LICENSE-2.0

  Unless required by applicable law or agreed to in writing, software
  distributed under the License is distributed on an "AS IS" BASIS,
  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
  See the License for the specific language governing permissions and
  limitations under the License.
-->

# Demo online qua Cloudflare Tunnel

Đưa bản Bamboo đang chạy trên máy cá nhân ra Internet bằng Cloudflare quick tunnel để giám khảo mở được trên
điện thoại hoặc máy khác, không cần tên miền, không cần mở cổng router.

```text
Điện thoại / máy giám khảo ──HTTPS──> https://<ngẫu-nhiên>.trycloudflare.com
                                         │  (Cloudflare)
                                         ▼
                              cloudflared trên máy demo ──> http://127.0.0.1:8000 (gateway Bamboo)
```

## Chuẩn bị (một lần)

```bash
brew install cloudflared
cloudflared --version
```

Docker Desktop đang chạy và Bamboo đã chạy được ở máy (`make up`, mở được <http://localhost:8000>).

## Cách nhanh: script tự động

Script `docs/van-hanh/demo-tunnel.sh` làm toàn bộ các bước thủ công ở phần dưới.

| Lệnh | Việc làm |
| --- | --- |
| `docs/van-hanh/demo-tunnel.sh start` | Mở tunnel, lấy URL, ghi 6 biến vào `.env`, `make up`, chờ URL công khai trả 200 |
| `docs/van-hanh/demo-tunnel.sh start --refresh` | Như trên, thêm nạp lại dữ liệu demo |
| `docs/van-hanh/demo-tunnel.sh status` | Tunnel còn chạy không, URL hiện tại, mã HTTP cục bộ / công khai / Keycloak |
| `docs/van-hanh/demo-tunnel.sh url` | Chỉ in URL hiện tại |
| `docs/van-hanh/demo-tunnel.sh stop` | Tắt tunnel, gỡ 6 biến khỏi `.env`, tắt toàn bộ hệ thống (`make down`, dữ liệu vẫn giữ) |
| `docs/van-hanh/demo-tunnel.sh stop --keep` | Tắt tunnel, gỡ 6 biến, nhưng giữ hệ thống chạy ở `http://localhost:8000` (`make up`) |

Ghi chú:

- cloudflared chạy nền (không cần giữ cửa sổ Terminal), kèm `caffeinate` giữ máy không ngủ chừng nào tunnel còn sống.
- Nhật ký và PID nằm ở `~/.bamboo-demo-tunnel/` (`cloudflared.log`, `cloudflared.pid`); `.env` trước lần sửa đầu
  tiên được sao lưu ở `~/.bamboo-demo-tunnel/env.bak`.
- Biến trong `.env` nằm giữa hai dòng `# >>> demo-tunnel` và `# <<< demo-tunnel`; đừng sửa tay khối này.
- Chạy `start` khi tunnel đang chạy thì script chỉ in lại URL, không mở tunnel thứ hai.
- `start` chạy được cả khi hệ thống đang tắt (chỉ cần Docker Desktop mở): `make up` trong script sẽ bật hệ thống.

## Cách thủ công

### Bật

1. Mở tunnel trong một tab Terminal riêng và để nguyên tab đó:

   ```bash
   caffeinate -dimsu cloudflared tunnel --url http://127.0.0.1:8000
   ```

   Chép địa chỉ `https://….trycloudflare.com` trong khung thông báo của cloudflared.

2. Thêm vào cuối `.env` (thay `<URL>` bằng địa chỉ vừa chép, không có `/` ở cuối):

   ```text
   # Demo online qua Cloudflare Tunnel
   WEB_ORIGIN=<URL>
   KEYCLOAK_URL=<URL>
   HASURA_PUBLIC_URL=<URL>/graphql
   S3_PUBLIC_ENDPOINT=<URL>
   CORS_ORIGINS=<URL>
   SETUP_OPEN_SIGNUP=false
   ```

3. Khởi động lại stack để các dịch vụ nhận địa chỉ mới:

   ```bash
   make up
   ```

4. Kiểm tra (ra `200` là được), rồi mở URL trên điện thoại và đăng nhập bằng tài khoản demo:

   ```bash
   curl -s -o /dev/null -w '%{http_code}\n' <URL>/
   ```

### Tắt

1. Nhấn `Ctrl+C` trong tab đang chạy cloudflared.
2. Xóa khối "Demo online qua Cloudflare Tunnel" trong `.env` (các biến tự quay về `http://localhost:8000`).
3. `make down` để tắt hệ thống, hoặc `make up` nếu muốn dùng tiếp ở `http://localhost:8000`.

## Trước mỗi buổi chấm

```bash
docs/van-hanh/demo-tunnel.sh status
docker compose run --rm seed python -m app.demo_load --refresh
```

Mở URL trên điện thoại bằng 4G (không dùng Wi-Fi cùng mạng) để chắc chắn người ngoài truy cập được.

## Lưu ý

- **Dùng `127.0.0.1`, không dùng `localhost`.** Trên macOS `localhost` phân giải ra `::1` (IPv6) còn gateway chỉ nghe
  `127.0.0.1:8000`, cloudflared sẽ trả *502 Bad Gateway*.
- **URL đổi mỗi lần tunnel chạy lại** (tắt tunnel, khởi động lại máy, mất mạng lâu). Khi đó: chạy lại
  `demo-tunnel.sh start` (hoặc sửa `.env` + `make up`), rồi cập nhật dòng "Bản chạy thử trực tuyến" trong `README.md`
  và `README.en.md` vì giám khảo đọc URL từ đó.
- **Máy phải luôn bật:** cắm sạc, không gập máy (trừ khi có màn hình ngoài), không tắt Docker Desktop, không cho
  macOS tự cập nhật/khởi động lại trong thời gian chấm.
- **Quick tunnel miễn phí, không cam kết uptime**, giới hạn khoảng 200 yêu cầu đồng thời: đủ cho vài người dùng
  thử, không dùng cho tải thật. README đã ghi rõ bản demo có thể tạm ngưng.
- **Địa chỉ là công khai:** giữ `SETUP_OPEN_SIGNUP=false`, chỉ dùng dữ liệu demo, không nhập dữ liệu thật, không chia sẻ
  mật khẩu quản trị.
- **Cần địa chỉ cố định** thì dùng named tunnel (`cloudflared tunnel login`, `create`, `route dns`) với tên miền riêng
  quản lý trên Cloudflare; không cần cho đợt chấm.

## Khi có lỗi

| Hiện tượng | Nguyên nhân thường gặp | Cách xử lý |
| --- | --- | --- |
| 502 Bad Gateway | cloudflared trỏ `localhost`, hoặc stack chưa chạy | Dùng `http://127.0.0.1:8000`; `make up` |
| Trang mở được nhưng đăng nhập quay về `localhost` | `.env` chưa có URL mới hoặc chưa `make up` | Sửa `.env`, `make up` (script làm tự động) |
| `ERR_NAME_NOT_RESOLVED` vài giây đầu | DNS của quick tunnel chưa lan | Đợi 30–60 giây rồi tải lại |
| URL cũ không vào được | Tunnel đã chạy lại, URL đổi | `demo-tunnel.sh url`, cập nhật README |
| `cloudflared thoát sớm` | Mất mạng hoặc Cloudflare từ chối | Xem `~/.bamboo-demo-tunnel/cloudflared.log`, chạy lại `start` |
