# SH Speed Guard (iOS Native)

Ứng dụng cảnh báo tốc độ đi phượt theo mô hình **Hybrid (Chủ động + Geofencing Offline)** tối ưu cho **iPhone 15 Pro** & xe **Honda SH160i 2027**, chuẩn tốc độ xe máy (`50 | 60 | 70 km/h`), kèm sẵn bộ dữ liệu tham khảo tuyến **QL20 (Đồng Nai → Đà Lạt)** và **ĐT725**.

---

## Tính năng chính
- **Đo tốc độ GPS 100% Offline** (tận dụng GPS băng tần kép L1+L5 trên iPhone 15 Pro, không cần 4G khi lên đèo Bảo Lộc / ĐT725).
- **Lọc nhiễu + Hysteresis chống báo ảo:** Không rung loạn xạ khi kim lắc lư quanh ngưỡng 50–60.
- **Hybrid Zone-ID:**
  - *Lớp 1 (Chủ động):* 3 nút khổng lồ `50 | 60 | 70` (hoặc nút Next/Prev trên tai nghe Bluetooth) để đổi ngay khi thấy biển báo thực tế.
  - *Lớp 2 (Tự động):* Geofence offline báo sớm `300m` và tự đổi ngưỡng khi vào/ra vùng KDC. Bấm đè chỉ khóa riêng **Zone-ID hiện tại**, sang vùng kế tiếp dù cách vài chục mét vẫn nhảy ngưỡng mới bình thường.
- **2 Profile đi phượt:**
  - *Đi 1 mình (Tai nghe BT):* Giọng đọc tiếng Việt TTS + tự hạ nhỏ nhạc.
  - *Đi 2 người (Không tai nghe):* **Pocket Mode** màn hình đen OLED khóa cảm ứng (giữ 1.5s để mở) để iOS cho phép **rung CoreHaptics cực mạnh** trong túi áo khoác + tùy chọn tiếng bíp loa ngoài khi bỏ hộc sạc USB-C.
- **Tích hợp SH160i 2027:** Hỗ trợ **Apple Shortcuts App Intents** tự động bật khi kết nối Bluetooth SH160i và tự dừng khi tắt máy.

---

## Cách Build file `.ipa` và Cài lên iPhone 15 Pro từ máy Windows (Không cần máy Mac)

### Bước 1: Push code lên GitHub để build tự động trên macOS
1. Tạo 1 repository mới trên GitHub (để **Public** hoặc **Private** đều có phút chạy miễn phí cho GitHub Actions).
2. Mở PowerShell trong thư mục dự án này và push lên GitHub:
   ```powershell
   git init
   git add .
   git commit -m "Initial SH Speed Guard iOS app"
   git branch -M main
   git remote add origin https://github.com/<username>/<repo-name>.git
   git push -u origin main
   ```
3. Vào tab **Actions** trên GitHub → chọn workflow **Build iOS Unsigned IPA** đang chạy (~3–5 phút).
4. Khi chạy xanh (đã chạy cả Unit Test + build Release), kéo xuống mục **Artifacts** và tải file **`SHSpeedGuard-iOS-IPA`** về máy Windows → giải nén ra file **`SHSpeedGuard-unsigned.ipa`**.

### Bước 2: Cài `.ipa` lên iPhone 15 Pro bằng Sideloadly (Windows)
1. Tải **Sideloadly** (từ `sideloadly.io`) và **iTunes bản web** (không phải bản Microsoft Store) trên máy Windows.
2. Cắm iPhone 15 Pro vào máy tính bằng cáp USB-C → bấm **Tin cậy (Trust)** trên iPhone.
3. Mở Sideloadly:
   - Kéo thả file `SHSpeedGuard-unsigned.ipa` vào ô IPA.
   - Nhập Apple ID của bạn (Sideloadly dùng để ký chứng chỉ cá nhân, miễn phí hoàn toàn).
   - Bấm **Start** → đợi ~30 giây báo *Done*.
4. Trên iPhone 15 Pro:
   - Vào **Cài đặt → Cài đặt chung → Quản lý VPN & Thiết bị** → chạm vào Apple ID của bạn → bấm **Tin cậy (Trust)**.
   - Nếu iOS yêu cầu bật **Chế độ nhà phát triển (Developer Mode)**: vào **Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển** → bật ON và khởi động lại iPhone.
5. Mở app **SH Speed Guard**, cấp quyền Vị trí **Luôn luôn (Always)** và **Vị trí chính xác (Precise Location)**.

> **Lưu ý về Apple ID miễn phí:** Chứng chỉ ký miễn phí có hạn **7 ngày** (hết 7 ngày cắm cáp hoặc bật Wi-Fi Refresh trên Sideloadly / dùng SideStore để tự gia hạn trên iPhone chỉ mất 10 giây, dữ liệu tuyến đường vẫn giữ nguyên). Trước ngày đi phượt tháng 1 bạn chỉ cần refresh lại 1 lần là chạy phà phà nguyên chuyến!

### Bước 3: Gắn tự động bật/tắt theo Bluetooth SH160i 2027
1. Mở app **Phím tắt (Shortcuts)** có sẵn trên iPhone → tab **Tự động hóa (Automation)** → dấu `+`.
2. Chọn **Bluetooth** → Thiết bị: chọn **SH160i** → chọn **Được kết nối** + **Chạy ngay lập tức**.
3. Chọn hành động **Bắt đầu giám sát tốc độ** (của *SH Speed Guard*).
4. Tạo thêm 1 tự động hóa tương tự khi **Ngắt kết nối** SH160i → gọi **Dừng giám sát tốc độ**.
