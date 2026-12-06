# Hợp đồng kỹ thuật – Brag App (Group 16)

Bản nháp ngày 19/10/2026, chốt ngày 1/11/2026. Mỗi người đọc phần của mình và sửa trực tiếp trong tuần 1 và 2. Sau ngày chốt, mọi thay đổi phải qua Merge Request có cả Backend và Flutter review.

| File | Nội dung | Chủ |
|---|---|---|
| `postman/Brag.postman_collection.json` | 57 request REST, mỗi request có response mẫu, mã lỗi và script tự lưu token, id | Theo thư mục (xem mô tả collection) |
| `postman/Brag.local.postman_environment.json` | Biến môi trường `Brag Local` | TV4 |
| `STOMP.md` | Kênh WebSocket và format tin nhắn | TV3 (hạ tầng), TV2, TV1 |
| `../../src/main/resources/db/migration/V1__init_core.sql` | Bảng lõi và xe ghép | Theo bảng (ghi trong file) |
| `../../src/main/resources/db/migration/V2__notifications.sql` | Thông báo và token FCM | TV1 |
| `../../db/later/V3__wallet.sql` | Ví (version 3), Flyway **không** chạy | – |
| `../../db/seed/seed_dev.sql` | Dữ liệu mẫu: 1 Admin, 3 khách, 7 tài xế, 3 chuyến ghép (2 OPEN, 1 FULL). Mật khẩu `Brag@123` | TV4 |

## Đưa vào repo

1. Chép nguyên cấu trúc thư mục này vào gốc repo `brag`.
2. Thêm Flyway vào `build.gradle`:

   ```groovy
   implementation 'org.flywaydb:flyway-core'
   implementation 'org.flywaydb:flyway-database-postgresql'
   ```

3. Trong `application.properties`, để Hibernate chỉ kiểm tra schema và không tự tạo bảng:

   ```properties
   spring.jpa.hibernate.ddl-auto=validate
   spring.flyway.enabled=true
   ```

4. Chạy ứng dụng một lần để Flyway tạo bảng, rồi nạp dữ liệu mẫu:

   ```bash
   psql -h localhost -U postgres -d brag_db -f db/seed/seed_dev.sql
   ```

5. Mở Postman, import 2 file trong `postman/`, chọn environment `Brag Local`, rồi chạy thư mục `01 Auth`.

## Đã kiểm tra

- Migration V1, V2 (và V3) chạy sạch trên PostgreSQL 16. Seed chạy lại 2 lần liên tiếp không lỗi.
- 16 ca kiểm tra ràng buộc cho kết quả đúng. Các ca gồm:
    - chuyến thứ hai của cùng một khách
    - lời mời thứ hai cùng lúc cho một chuyến
    - mời lại cùng một tài xế
    - đặt vượt số ghế
    - email trùng khi khác hoa thường
    - biển số trùng khi khác khoảng trắng
    - tài xế chưa duyệt bật online
    - gán tài xế khi chuyến đang SEARCHING
    - thanh toán trùng
- Khoảng cách từ điểm đón chuẩn (cổng ĐHBK) tới 6 tài xế mẫu, tính bằng Haversine: 2, 2, 4, 4, 6 và 8 km.
- Collection chạy hết 56/56 request trên mock server dựng từ chính các response mẫu: script và biến truyền đúng. Chưa chạy với Backend thật. Ca thứ 57 (Admin tự khóa mình, thêm 30/10) chưa chạy mock.

## Ràng buộc CSDL đáng nhớ khi viết code

| Ràng buộc | Lỗi Postgres khi vi phạm | Service nên trả |
|---|---|---|
| `ux_rides_active_passenger` | unique violation | 409 `ACTIVE_RIDE_EXISTS` (nhưng Service phải kiểm tra trước, đây chỉ là lớp cuối) |
| `ux_rides_active_driver`, `ux_attempt_pending_driver` | unique violation | Lỗi lập trình: Dispatch đang mời tài xế bận |
| `ck_rides_driver_state` | check violation | Lỗi lập trình: gán `driver_id` và `status` phải nằm trong cùng một câu UPDATE |
| `ck_trip_available_seats` | check violation | 409 `NOT_ENOUGH_SEATS` |
| `ux_booking_trip_passenger_active` | unique violation | 409 `ALREADY_BOOKED` |
| `ck_driver_online_requires_approval` | check violation | 409 `DRIVER_NOT_APPROVED` |
