# Hợp đồng kỹ thuật – Brag App (Group 16)

Bản nháp ngày 19/10/2026, chốt ngày 1/11/2026. Mỗi người đọc phần của mình và sửa trực tiếp trong tuần 1 và 2. Sau ngày chốt, mọi thay đổi phải qua Merge Request có cả Backend và Flutter review.

| File | Nội dung | Chủ |
|---|---|---|
| `postman/Brag.postman_collection.json` | 53 request V1/V2 cho 41 API REST, 8 mẫu V3 được bỏ qua | Theo thư mục (xem mô tả collection) |
| `postman/Brag.local.postman_environment.json` | Biến môi trường `Brag Local` | TV4 |
| `STOMP.md` | Kênh WebSocket và format tin nhắn | TV3 (hạ tầng), TV2, TV1 |
| `../../src/main/resources/db/migration/V1__init_core.sql` | Bảng lõi và xe ghép | Theo bảng (ghi trong file) |
| `../../src/main/resources/db/migration/V2__notifications.sql` | Thông báo và token FCM | TV1 |
| `../../db/later/V3__wallet.sql` | Ví (version 3), Flyway **không** chạy | – |
| `../../db/seed/seed_dev.sql` | Dữ liệu mẫu: 1 Admin, 3 khách, 7 tài xế, 3 chuyến ghép (2 OPEN, 1 FULL). Mật khẩu `Brag@123` | TV4 |

## Chạy bộ kiểm thử V1/V2

Ai thay đổi API cập nhật request, response mẫu và assertion trong cùng Merge Request. Đề nghị cả Backend và Flutter review. Không xuất token thật vào environment trong Git.

Dùng [hướng dẫn cài đặt](../install.md) để khởi động backend và nạp seed vào CSDL demo riêng. **Seed xóa dữ liệu cũ.** Import hai file JSON trong `postman/`, chọn `Brag Local`, chỉnh `baseUrl` và chạy một vòng theo thứ tự mặc định. Mỗi lượt cần seed mới.

Thư mục 01 lưu JWT và 02 đặt tài xế 1 gần điểm đón. Thư mục 03 lưu báo giá để tạo chuyến. Nhận cuốc ở 04 rồi thử từ chối lại phải trả `409 OFFER_NOT_ACTIVE`. Thư mục 05 hoàn thành chuyến đó, tạo chuyến khác (`cancelRideId`), từ chối thành công rồi hủy. Admin dùng `rideId` ban đầu để xem lịch sử. Xe ghép ở 07 kiểm tra cả thiếu ghế lẫn đặt sau khởi hành. Thư mục 09 giữ ví dụ cho V3, không gửi request.

Để xuất kết quả, chạy từ gốc repo với Node.js và npm. Runner chỉ nhận HTTP local, mặc định cổng 8088. Ví dụ PowerShell cho Docker Compose mặc định:

```powershell
npm install --prefix build/tv4-tooling --no-save newman@6.2.3
$env:BRAG_CHECK_URL = 'http://127.0.0.1:8080'
node docs/contracts/postman/run-local.cjs
```

Runner ghi `build/postman-run.md` và trả mã lỗi nếu chạy thiếu, sai thứ tự hoặc có assertion lỗi. Báo cáo chỉ chứa tên ca, mã HTTP, số assertion và kết quả. Dùng bản này thay cho log thô có thể chứa JWT. Sau khi kiểm tra, cập nhật [bản lưu trong báo cáo](../release/postman-run.md).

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
- Newman 6.2.3 chạy trên Spring Boot và PostgreSQL 16 thật. Cả hai lượt đều đạt 53/53 request, 82/82 assertion. Ca Admin tự khóa mình trả 403. Riêng thư mục 07 đạt 12/12 request, 25/25 assertion.

## Ràng buộc CSDL đáng nhớ khi viết code

| Ràng buộc | Lỗi Postgres khi vi phạm | Service nên trả |
|---|---|---|
| `ux_rides_active_passenger` | unique violation | 409 `ACTIVE_RIDE_EXISTS` (nhưng Service phải kiểm tra trước, đây chỉ là lớp cuối) |
| `ux_rides_active_driver`, `ux_attempt_pending_driver` | unique violation | Lỗi lập trình: Dispatch đang mời tài xế bận |
| `ck_rides_driver_state` | check violation | Lỗi lập trình: gán `driver_id` và `status` phải nằm trong cùng một câu UPDATE |
| `ck_trip_available_seats` | check violation | 409 `NOT_ENOUGH_SEATS` |
| `ux_booking_trip_passenger_active` | unique violation | 409 `ALREADY_BOOKED` |
| `ck_driver_online_requires_approval` | check violation | 409 `DRIVER_NOT_APPROVED` |
