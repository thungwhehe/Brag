# Brag App · Flutter TV5

Xem [TV5_README.md](../TV5_README.md) để biết phạm vi, tài khoản demo, cách chạy, kiểm thử và các hợp đồng API còn phụ thuộc nhóm.

```sh
flutter pub get
flutter analyze
flutter test
```

Google Maps trên web đọc key từ file `.env.local.json` (không commit):

```json
{"GOOGLE_MAPS_WEB_API_KEY": "YOUR_RESTRICTED_WEB_KEY"}
```

Build rồi xem bản web:

```sh
python3 tool/build_web.py
python3 tool/serve_web.py
```

Nếu Flutter chưa có trong PATH, truyền `--flutter /path/to/flutter/bin/flutter`
cho `build_web.py`. SDK dùng trên máy này: `/Users/lenangson/.cache/tooling/flutter-3.47.8/bin/flutter`.

Mở `http://localhost:5173`. Server chỉ nghe trên máy local và thêm phiên bản
vào mã web để tránh dùng cache cũ. Loader tải Maps JavaScript API trước Flutter;
lỗi cấu hình, kết nối hoặc xác thực sẽ hiển thị trạng thái lỗi trong vùng bản đồ.
Key được đưa vào `maps-config.json` trong thư mục build đã bỏ qua Git; key web
có thể được trình duyệt nhìn thấy, nên giới hạn key theo website và API.
Cho phép `http://localhost:5173/*` và `http://127.0.0.1:5173/*`, bật Maps JavaScript API.
Không dùng key giới hạn Websites này cho Android/iOS: hai nền tảng native hiện
vẫn dùng OpenStreetMap cho tới khi được cấu hình SDK/key riêng.

Chọn điểm đón/đến, marker và đường nối vẫn hoạt động với dữ liệu mock. Đường
nối hai điểm chưa phải chỉ đường theo đường bộ; chưa gọi Places hoặc Routes API.

Kiểm tra loader: `node --test tool/google_maps_loader_test.cjs`.
