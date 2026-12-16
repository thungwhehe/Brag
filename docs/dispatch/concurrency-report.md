# Báo cáo kiểm thử đồng thời nhận chuyến — TV2

## Môi trường và cơ chế khóa

- Test: `RideAcceptConcurrencyIT` kế thừa `IntegrationTestBase`; PostgreSQL 16 được cấp bằng Testcontainers.
- Bộ thực thi: `ExecutorService` có 10 worker. `CountDownLatch(10)` chờ đủ worker và `CountDownLatch(1)` nhả cùng thời điểm bắt đầu.
- Ca HTTP mới gửi đồng thời `POST /api/v1/rides/{rideId}/accept` qua Spring `MockMvc` với JWT hợp lệ cho mỗi tài xế.
- `DispatchService.acceptRide(...)` chạy trong `@Transactional`. Repository khóa pessimistic các dòng `rides`, `ride_dispatch_attempts` và `driver_profiles` bằng `@Lock(LockModeType.PESSIMISTIC_WRITE)`; với PostgreSQL, các truy vấn này được thực thi bằng khóa dòng tương đương `SELECT ... FOR UPDATE`.

## Kết quả

| Kịch bản | HTTP 200 | HTTP 409 | DB sau test |
|---|---:|---:|---|
| 10 tài xế cùng gửi REST accept cho một ride | 1 | 9 | Ride là `ACCEPTED`, chỉ gán `driver_id` của tài xế có offer; `current_ride_id` của tài xế đó trỏ tới ride; attempt duy nhất chuyển `PENDING` → `ACCEPTED`. |
| 10 request lặp từ tài xế được mời qua service bean | Không áp dụng HTTP | Một lần thành công, 9 lần `OFFER_NOT_ACTIVE` | Ride chỉ được commit một lần. |
| 10 tài xế đua qua service bean, chỉ người đầu có offer PENDING | Không áp dụng HTTP | Một lần thành công, 9 lần `OFFER_NOT_ACTIVE` | Không gán ride cho tài xế không có offer. |

Ca REST xác nhận HTTP statuses `200/409` và bất biến dữ liệu sau cạnh tranh. Cả 3 test trong `RideAcceptConcurrencyIT` đạt; full suite trên nhánh báo cáo cũng đạt 324 unit test và 252 integration test, không lỗi.

## Giới hạn cần đọc đúng

- Dispatch hiện mời tuần tự từng tài xế, nên ca REST tạo một offer PENDING cho tài xế được mời; 9 tài xế còn lại không có offer. Các request vẫn đi qua endpoint và khóa ride, nhưng đây không phải kịch bản có 10 offer PENDING hợp lệ cùng lúc.
- `OFFER_CLOSED` là sự kiện STOMP, không phải trạng thái trong `ride_dispatch_attempts`. Test đồng thời này xác nhận attempt thắng thành `ACCEPTED`; nó không tạo các offer cạnh tranh khác để kiểm tra đóng chúng.
- Ca REST đồng thời tạo attempt trực tiếp nên không khởi chạy timer nền. Hủy `ScheduledFuture` và gửi STOMP `OFFER_CLOSED(ACCEPTED)` được kiểm chứng riêng bởi unit test `CascadeDispatchServiceTest.acceptanceCancelsTimeoutAndMakesLateTimeoutHarmless`, trong đó xác nhận timer bị cancel, timeout muộn không gọi tài xế tiếp theo và event `ACCEPTED` được gửi.
- Kết quả test chứng minh tính đúng đắn với một PostgreSQL Testcontainer và một tiến trình test. Đây không phải phép đo throughput nhiều node/cluster.

## Đối chiếu schema và Postman

- Repo không có `schema.sql` riêng; migration chuẩn hiện tại là `src/main/resources/db/migration/V1__init_core.sql`.
- Bảng `ride_dispatch_attempts` lưu `PENDING`, `ACCEPTED`, `REJECTED`, `TIMEOUT` hoặc `CANCELLED`. `OFFER_CLOSED` là loại sự kiện STOMP, không phải giá trị trạng thái của cột `result`.
- Postman hiện có các response mẫu: GET current offer `200/204/403`; POST accept `200/403/404/409`; POST reject `204/403/404/409`. `204` là đúng theo controller khi chưa có offer hoặc reject thành công; không đổi endpoint này sang `200` chỉ để đồng nhất mã phản hồi.

## Tệp và cách chạy

- Test: `src/test/java/com/example/Brag/dispatch/RideAcceptConcurrencyIT.java`
- Chạy riêng: `./gradlew integrationTest --tests com.example.Brag.dispatch.RideAcceptConcurrencyIT`
- Chạy hồi quy và cập nhật coverage: `./gradlew test integrationTest jacocoTestReport`
