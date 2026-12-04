<!--
  Bamboo - DX-OS Open-Core
  @version 1.0.1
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

# Dùng thử Bamboo trên máy của mình

Hướng dẫn cho ban giám khảo và người muốn xem Bamboo chạy thật mà không cần đội dự thi bật máy chủ: cài bằng một lệnh, đăng
nhập bằng tài khoản demo, rồi đi qua một luồng nghiệp vụ trọn vẹn trong khoảng 15 phút. Mọi dữ liệu là dữ liệu giả lập của
**Tập đoàn X** hư cấu; mọi dịch vụ, kể cả AI, chạy trên chính máy dùng thử.

## 1. Chuẩn bị máy

| | Cần có |
|---|---|
| Phần mềm | Docker Desktop (Windows 10/11 với WSL2, macOS) hoặc Docker Engine 25+ với Docker Compose v2 (Linux) |
| RAM Docker thấy được | Từ 8 GB; 16 GB thì AI trả lời nhanh hơn. Windows: WSL2 mặc định chỉ cấp nửa RAM máy, máy 16 GB đặt `memory=12GB` trong `%UserProfile%\.wslconfig` rồi `wsl --shutdown` |
| Ổ đĩa | 40 GB trống (Docker Desktop: Settings → Resources → Advanced, giới hạn đĩa ảo từ 40 GB) |
| Mạng | Chỉ lần cài đầu: tải khoảng 20 GB image và mô hình AI |

Cấu hình chi tiết: README, mục [Yêu cầu cấu hình máy tính](https://github.com/ThanhNLT/CTU_Bamboo#yêu-cầu-cấu-hình-máy-tính).

## 2. Cài và khởi động

Mở Terminal (Windows: PowerShell) và chạy một lệnh:

```bash
curl -fsSL https://raw.githubusercontent.com/ThanhNLT/CTU_Bamboo/main/install.sh | sh
```

```powershell
irm https://raw.githubusercontent.com/ThanhNLT/CTU_Bamboo/main/install.ps1 | iex
```

Trình cài kiểm Docker, RAM, ổ đĩa; tải bản phát hành mới nhất cùng image dựng sẵn; chọn cấu hình theo máy; khởi động toàn bộ
hệ thống, nạp dữ liệu demo rồi chờ đến khi đăng nhập được. Lần đầu mất khoảng 15–30 phút tùy mạng, các lần sau khoảng 2–3 phút.
Tải bị ngắt thì chạy lại lệnh, phần đã tải được giữ.

Khi trình cài báo xong, mở **<http://localhost:8000>** (dùng đúng `localhost`, không dùng `127.0.0.1`), bấm **Đăng nhập**.
Mọi tài khoản dùng mật khẩu **`demo-password`**. Giao diện mặc định tiếng Việt; đổi sang tiếng Anh bằng nút **EN** trên thanh
trên cùng.

## 3. Luồng dùng thử 15 phút

Đổi người dùng bằng **Đăng xuất** ở thanh bên trái (hoặc mở thêm cửa sổ ẩn danh cho người thứ hai).

| Bước | Đăng nhập | Làm gì | Nên thấy |
|---|---|---|---|
| 1 | `tgd` (Tổng giám đốc) | Trang chủ, lướt menu bốn không gian H-P-D-I; mở **Trung tâm điều hành** (`/d/ops`) | Một cổng vào duy nhất; menu theo quyền; số liệu điều hành và bản đồ các công ty lấy từ dữ liệu thật, cập nhật thời gian thực |
| 2 | `nv.muahang.dienthoai` (chuyên viên mua hàng Điện thoại X) | **Đề nghị mua sắm** (`/p/documents`) → **Lập đề nghị**: chọn nhà cung cấp, thêm dòng hàng khoảng 60 triệu đồng, đính kèm một tệp báo giá (PDF, ảnh) rồi **Lưu và gửi duyệt**. Mở **Trợ lý đa năng** (`/i/assistant`), hỏi "Đề nghị mua sắm từ 50 triệu đồng do ai duyệt?" | Tệp đi qua kiểm dịch trước khi nhận; chuỗi duyệt tự tính theo hạn mức (trưởng phòng rồi giám đốc công ty); trợ lý trả lời kèm văn bản quy chế được trích dẫn, chỉ đọc tài liệu người hỏi được xem |
| 3 | `tp.muahang.dienthoai`, rồi `gd.dienthoai` | **Hộp việc** → mở đề nghị vừa gửi → **Duyệt**; người thứ hai duyệt bước 2; in phiếu PDF | Quy trình chạy trên Flowable, việc duyệt hiện ngay; phiếu PDF sinh từ mẫu |
| 4 | `tp.muahang.dienthoai`, rồi `gd.taichinh` | **Nhận hàng & công nợ** (`/p/payables`) → ghi nhận hàng cho đề nghị đã duyệt; `gd.taichinh` ghi hóa đơn, thanh toán, mở tab đối trừ nội bộ | Không nhận quá số lượng; hóa đơn đối chiếu với hàng đã nhận; công nợ hai chiều giữa các công ty trong tập đoàn được đối trừ |
| 5 | `qd.phongsach.chip`, rồi `tgd` | **Bản sao số** (`/d/twin`): phòng sạch có sự cố vượt ngưỡng; `tgd` mở **Phả hệ dữ liệu** (`/d/lineage`) và **Phân tích BI** (`/i/bi`) | Số đo thiết bị (MQTT, NGSI-LD) vào bản sao số; thay đổi dữ liệu chảy qua CDC → Kafka → Iceberg → Trino; phả hệ cho biết số liệu đến từ đâu |
| 6 | `tk.duoc.benhvien`, rồi `gd.taichinh` | Bệnh viện X mở **Đề nghị mua sắm**; `gd.taichinh` mở **Kiểm toán** (`/admin/audit-logs`) → đối soát chuỗi hash | Bệnh viện X là tenant riêng, không thấy dữ liệu tập đoàn; nhật ký kiểm toán chuỗi hash có neo ký số, sửa lén sẽ bị phát hiện |

Thêm nếu còn thời gian:

- `cdo`: **Quản trị → Hạn mức duyệt** (đổi mức 50 triệu), **Thiết kế quy trình** (`/p/process`, vẽ BPMN và chạy thử), dự án
  DX-2027 với Gantt (`/p/projects`).
- `kiemnhiem`: một tài khoản thuộc hai tenant, chọn đơn vị làm việc khi đăng nhập.
- `ns.dienthoai`: **Tiếp nhận nhân sự**, số CCCD được mã hóa và che, bấm xem đầy đủ thì có ghi nhật ký.
- Trang đăng nhập → **Tạo tài khoản →**: đăng ký một doanh nghiệp mới, dùng song song với dữ liệu demo.

Danh sách đủ 30 tài khoản và việc nên thử với từng tài khoản: README, mục [Tài khoản demo](https://github.com/ThanhNLT/CTU_Bamboo#tài-khoản-demo).

## 4. Khi có trục trặc

| Hiện tượng | Xử lý |
|---|---|
| Lượt hỏi AI đầu tiên chậm (vài chục giây) | Mô hình đang được nạp vào bộ nhớ; các lượt sau nhanh hơn. Máy dưới 8 GB RAM cho Docker thì AI tự tắt và giao diện báo lý do |
| "Không lấy được danh sách tenant" (503) | Dịch vụ còn đang khởi động; đợi khoảng một phút rồi tải lại trang |
| 502 Bad Gateway sau khi khởi động lại máy | `bamboo start`; dịch vụ tự mở khóa OpenBao trong vài giây |
| Muốn dữ liệu demo theo giờ hiện tại | Trong thư mục cài: `docker compose run --rm seed python -m app.demo_load --refresh` |
| Cần xem dịch vụ nào lỗi | `bamboo status`, `bamboo logs <tên dịch vụ>` |

Lỗi khác: báo ở [GitHub Issues](https://github.com/ThanhNLT/CTU_Bamboo/issues).

## 5. Tắt và gỡ

```bash
bamboo stop        # tắt, giữ dữ liệu; bật lại bằng bamboo start
bamboo uninstall   # gỡ hệ thống và toàn bộ dữ liệu (hỏi xác nhận); image Docker xóa thêm bằng docker image prune -a
```

Thư mục cài: `~/.bamboo` (Windows: `%LOCALAPPDATA%\Bamboo`). Muốn dịch từ mã nguồn thay vì dùng image dựng sẵn: [Dịch và cài
đặt từ mã nguồn](dich-tu-ma-nguon.md).
