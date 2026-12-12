# Hướng dẫn cài đặt và chạy Brag App

Tài liệu cho người chấm và thành viên mới: chạy backend, nạp dữ liệu mẫu, chạy ứng dụng Flutter và bộ kiểm thử.
Cách nhanh nhất chỉ cần **Docker**: một lệnh dựng cả CSDL và backend.

## 1. Yêu cầu

| Thành phần | Phiên bản | Cần khi |
|---|---|---|
| Docker Desktop (kèm Docker Compose) | 24 trở lên | Luôn cần: CSDL, backend chạy bằng Docker, integration test |
| JDK | 21 | Chạy backend ngoài Docker, chạy test |
| Flutter | 3.47.8 (Dart 3.13.7) | Chạy ứng dụng di động / web |
| Node.js | 18 trở lên | Chỉ để chạy Postman bằng `npx newman` |

Không cần cài PostgreSQL trên máy: CSDL chạy trong container `postgres:16`, mở ra máy thật ở cổng **55432**
(tránh đụng PostgreSQL có sẵn ở 5432).

## 2. Chạy nhanh bằng Docker

Từ thư mục gốc repo:

```sh
docker compose up -d --build                     # dựng CSDL + backend, Flyway tự tạo bảng
docker compose --profile seed run --rm seed      # nạp dữ liệu mẫu (xóa dữ liệu cũ)
```

Backend chạy ở `http://localhost:8080`. Thử nhanh:

```sh
curl -X POST http://localhost:8080/api/v1/auth/login \
  -H "Content-Type: application/json" \
  -d '{"email":"khach1@brag.local","password":"Brag@123"}'
```

Kết quả là JSON có `accessToken`. Các lệnh khác:

| Việc | Lệnh |
|---|---|
| Xem log backend | `docker compose logs -f app` |
| Dừng | `docker compose down` |
| Xóa sạch CSDL rồi làm lại | `docker compose down -v` rồi chạy lại hai lệnh trên |
| Cổng 8080 đã bị chiếm | `APP_PORT=8081 docker compose up -d --build` (PowerShell: `$env:APP_PORT=8081; docker compose up -d --build`) |

### Tài khoản mẫu

Mọi tài khoản dùng mật khẩu `Brag@123`.

| Vai trò | Email | Ghi chú |
|---|---|---|
| Quản trị viên | `admin@brag.local` | |
| Hành khách | `khach1@brag.local`, `khach2@brag.local`, `khach3@brag.local` | khach1 đã đặt chỗ một chuyến ghép |
| Tài xế | `taixe1@brag.local` … `taixe6@brag.local` | Đã duyệt; taixe1 ở gần điểm đón mẫu (ĐH Bách khoa) |
| Tài xế chưa duyệt | `taixe7@brag.local` | Dùng để thử chức năng duyệt tài xế |

Dữ liệu mẫu còn có 3 chuyến ghép (2 OPEN, 1 FULL), giờ khởi hành tính từ lúc nạp seed.

## 3. Chạy backend khi lập trình

Chỉ chạy CSDL trong Docker, backend chạy bằng Gradle hoặc IntelliJ:

```sh
docker compose up -d db
./gradlew bootRun          # Windows: gradlew.bat bootRun
```

Cấu hình đọc từ biến môi trường, đều có giá trị mặc định nên không bắt buộc. Muốn đổi thì chép `.env.example` thành `.env`.

| Biến | Mặc định | Ý nghĩa |
|---|---|---|
| `DB_URL` | `jdbc:postgresql://localhost:55432/brag_db` | Địa chỉ CSDL (khi chạy ngoài Docker) |
| `DB_USERNAME`, `DB_PASSWORD` | `postgres`, `postgres` | Tài khoản CSDL |
| `DB_PORT` | `55432` | Cổng CSDL mở ra máy thật (Docker Compose) |
| `APP_PORT` | `8080` | Cổng backend (Docker Compose) |
| `JWT_SECRET` | chuỗi dành cho môi trường dev | Khóa ký JWT, tối thiểu 32 ký tự; môi trường demo nên đặt chuỗi ngẫu nhiên riêng |

Một số cấu hình khác trong `src/main/resources/application.properties`:

| Thuộc tính | Mặc định | Ý nghĩa |
|---|---|---|
| `brag.pricing.rates.<LOẠI_XE>.*` | MOTORBIKE 10.000 + 5.000/km; CAR_4 12.000 + 9.000/km; CAR_7 15.000 + 11.000/km | Bảng giá cước |
| `brag.cors.allowed-origins` | `http://localhost:5173,http://127.0.0.1:5173` | Địa chỉ ứng dụng Flutter web được gọi API |
| `brag.notification.departure-reminder.enabled` | `true` | Nhắc chuyến ghép khởi hành trong 30 phút tới, chạy mỗi 5 phút |

Đẩy thông báo qua Firebase (FCM) chưa bật: backend lưu token thiết bị và ghi log thay cho việc gửi push.
Thông báo trong ứng dụng (REST `/api/v1/notifications` và WebSocket `/user/queue/notifications`) hoạt động đầy đủ.

## 4. Chạy ứng dụng Flutter

Từ thư mục `mobile`:

```sh
flutter pub get
flutter run -d chrome --web-port=5173 --dart-define-from-file=.env.local.json
```

- Bản đồ dùng Goong. Tạo `mobile/.env.local.json` (đã bỏ qua Git) theo mẫu `mobile/.env.example.json` với
  `GOONG_API_KEY` và `GOONG_MAPTILES_KEY`. Không có key thì thêm `--dart-define=MAP_TILES=false`.
- Phần xe ghép gọi backend thật: thêm `--dart-define=BRAG_CARPOOL_API_URL=http://localhost:8080`
  (Android emulator: `http://10.0.2.2:8080`). Thêm `--dart-define=BRAG_CARPOOL_MODE=true` để mở thẳng xe ghép.
- Chạy web phải dùng cổng 5173 (hoặc khai báo địa chỉ khác trong `brag.cors.allowed-origins`).
- Chi tiết các màn hình và tài khoản dùng thử của ứng dụng: `mobile/README.md`, `mobile/DEMO_ACCOUNTS.md`.

## 5. Kiểm thử

| Loại | Lệnh | Cần |
|---|---|---|
| Unit test + build | `./gradlew clean build` | JDK 21 |
| Integration test (PostgreSQL thật, tự bật container) | `./gradlew integrationTest` | Docker đang chạy |
| Độ phủ (JaCoCo) | `./gradlew test integrationTest jacocoTestReport`, mở `build/reports/jacoco/test/html/index.html` | Docker đang chạy |
| Kiểm thử API theo hợp đồng | xem dưới | Backend đang chạy + đã nạp seed |
| Ứng dụng Flutter | `cd mobile && flutter analyze && flutter test` | Flutter |

Chạy Postman Collection bằng Newman (backend ở cổng 8080, vừa nạp seed):

```sh
cd docs/contracts/postman
npx -y newman@6.2.3 run Brag.postman_collection.json -e Brag.local.postman_environment.json \
  --folder "01 Auth (TV1)" --folder "02 Tài xế: trạng thái và vị trí (TV3)" \
  --folder "03 Đặt chuyến và cước (TV3)" --folder "04 Điều phối: lời mời cuốc (TV2)" \
  --folder "05 Vòng đời chuyến (TV3 + TV2)" --folder "06 Admin (TV1)" --folder "07 Xe ghép (TV4)" --folder "08 Thông báo (TV1)"
```

- Luôn chạy kèm `01 Auth` (lưu token cho các thư mục sau) và `02` (đặt vị trí taixe1 sát điểm đón để luồng đặt
  xe có tài xế nhận).
- Hai request "Từ chối cuốc" (sau khi đã nhận) và "Hủy chuyến" (sau khi đã hoàn thành) được viết để chạy riêng,
  nên báo lỗi khi chạy cả collection.
- Chạy lần hai thì nạp lại seed trước (taixe7 đã được duyệt ở lần đầu). Backend ở cổng khác thì thêm
  `--env-var baseUrl=http://localhost:8081`.

## 6. Cơ sở dữ liệu

- Bảng được tạo bằng Flyway khi backend khởi động: `src/main/resources/db/migration/V1__init_core.sql`,
  `V2__notifications.sql`. Không sửa file đã gộp vào `main`; thay đổi schema là một file `V3__...` mới.
- `db/schema.sql`: toàn bộ schema (8 bảng) xuất bằng `pg_dump --schema-only`, để nộp và để đọc.
  Tạo lại một CSDL trống: `psql -U postgres -d <db> -f db/schema.sql`, rồi `-f db/seed/seed_dev.sql` nếu cần dữ liệu mẫu.
- `db/seed/seed_dev.sql` xóa dữ liệu cũ trước khi nạp. Chỉ dùng cho CSDL dev hoặc demo.

## 7. Lỗi thường gặp

| Hiện tượng | Nguyên nhân và cách xử lý |
|---|---|
| `Connection to localhost:55432 refused` | Docker Desktop chưa chạy, hoặc chưa `docker compose up -d db` |
| Integration test báo `Could not find a valid Docker environment` | Docker Desktop chưa chạy |
| `Port 8080 was already in use` / container app không lên | Có chương trình khác (ví dụ Apache của XAMPP) dùng cổng 8080: tắt nó hoặc đặt `APP_PORT` |
| `FATAL: invalid value for parameter "TimeZone": "Asia/Saigon"` | JVM trên Windows đặt múi giờ cũ. `bootRun` và test đã cố định `Asia/Ho_Chi_Minh`; chạy jar tay thì thêm `-Duser.timezone=Asia/Ho_Chi_Minh` |
| Ứng dụng web báo lỗi CORS | Chạy Flutter web ở cổng 5173, hoặc thêm địa chỉ vào `brag.cors.allowed-origins` |
| Đăng nhập trả `ACCOUNT_LOCKED` | Tài khoản bị Admin khóa: mở lại bằng `PATCH /api/v1/admin/users/{id}/status` với `{"active": true}` |
| Newman lỗi ở "Duyệt tài xế" khi chạy lần hai | Nạp lại seed: `docker compose --profile seed run --rm seed` |
