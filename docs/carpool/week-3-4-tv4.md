# TV4 — danh sách và đặt chỗ xe ghép (đến 15/11)

## UC-18: Xem chuyến ghép

- Tác nhân: người dùng đã đăng nhập; yêu cầu FR-22.
- `GET /api/v1/carpool/trips?page=0&size=20` trả danh sách phân trang, chỉ gồm chuyến OPEN có giờ khởi hành trong tương lai, theo thứ tự giờ khởi hành. Hợp đồng Postman còn có `from` và `to` để lọc gần đúng, không phân biệt chữ hoa/thường; lọc theo ngày chưa làm (version 3).
- `GET /api/v1/carpool/trips/{id}` trả chi tiết hoặc 404 `NOT_FOUND`.

## UC-19: Đặt chỗ

- Tác nhân: hành khách đã đăng nhập; yêu cầu FR-23, NFR-02.
- Tiền điều kiện: chuyến tồn tại; số chỗ 1–8 và điểm đón hợp lệ.
- `POST /api/v1/carpool/trips/{id}/bookings`, body `{"seats": 2, "pickup": {"text": "Cổng trường", "lat": 21.005, "lng": 105.843}}`.
- Service khóa dòng chuyến bằng `PESSIMISTIC_WRITE` trong giao dịch, kiểm tra lần lượt bảng dưới, tạo booking CONFIRMED, trừ chỗ và chuyển FULL nếu còn 0. HTTP 201 trả booking, thông tin hành khách và tổng tiền.
- Service phát `CarpoolBookingConfirmedEvent` trong giao dịch; Notification khi được triển khai cần nghe bằng `@TransactionalEventListener` sau commit. Hiện chưa có bộ xử lý thông báo.

| Chuyến OPEN | Chưa đến giờ | Đủ chỗ | Chưa đặt | Kết quả |
|---|---|---|---|---|
| Không | — | — | — | 409 `TRIP_NOT_OPEN` |
| Có | Không | — | — | 409 `TRIP_DEPARTED` |
| Có | Có | Không | — | 409 `NOT_ENOUGH_SEATS` |
| Có | Có | Có | Không | 409 `ALREADY_BOOKED` |
| Có | Có | Có | Có | 201 `CONFIRMED`, trừ số chỗ |

Các điều kiện được kiểm tra theo thứ tự trong bảng; lỗi dữ liệu đầu vào trả 400, sai vai trò trả 403. Chỉ số duy nhất trong schema là lớp bảo vệ bổ sung đối với booking còn hiệu lực.

## Kiểm thử và bàn giao

- Unit test bao gồm bốn nhánh bị từ chối và đặt đủ chỗ chuyển FULL.
- Integration test gọi API với JWT thật, kiểm tra danh sách, chi tiết, đặt trùng và sai vai trò; test cạnh tranh thả 5 luồng cùng lúc cho 2 chỗ và lặp 20 lần trên PostgreSQL.
- Chạy `gradlew.bat clean build` và `gradlew.bat integrationTest jacocoTestReport` với Docker đang chạy. Các integration test kế thừa `IntegrationTestBase`, dùng PostgreSQL 16 riêng do Testcontainers tạo; không cần bật database dev.
- Ứng dụng Flutter hiện nằm tại `mobile/` sau khi cập nhật từ `main`. Mockup đăng chuyến tại `create-trip-mockup.html`; màn hình xe ghép và API tài xế xem điểm đón, bắt đầu, đón khách, hoàn thành chuyến không thuộc MR danh sách/đặt chỗ này.
