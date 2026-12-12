# TV4 — quản lý khách và vòng đời chuyến ghép (16–22/11/2026)

Phạm vi tuần 5: UC-20 / FR-20 và UC-21 / FR-21. Triển khai theo thư mục `07 Xe ghép (TV4)` của Postman Collection đã chốt. API dùng JWT của tài xế, lấy mã tài xế từ principal; không nhận `driverId` từ client. Màn hình Flutter xe ghép thuộc tuần 6; hủy chuyến, hủy chỗ thuộc version 3.

## Hợp đồng API

| API | Kết quả HTTP 200 | Điều kiện |
|---|---|---|
| `GET /api/v1/carpool/trips/{tripId}/bookings` | Mảng `CarpoolBookingResponse` | Chỉ tài xế sở hữu chuyến; bỏ booking CANCELLED; sắp theo `createdAt`, rồi `id` tăng dần |
| `POST /api/v1/carpool/trips/{tripId}/start` | `CarpoolTripResponse`, IN_PROGRESS | Chuyến OPEN hoặc FULL |
| `POST /api/v1/carpool/bookings/{bookingId}/pickup` | `CarpoolBookingResponse`, PICKED_UP, có `pickedUpAt` | Chuyến IN_PROGRESS và booking CONFIRMED |
| `POST /api/v1/carpool/trips/{tripId}/complete` | `CarpoolTripResponse`, COMPLETED | Chuyến IN_PROGRESS |

Các POST không có request body. Response giữ nguyên hợp đồng hiện có; danh sách khách là mảng, không bọc phân trang. Mỗi khách gồm mã, tên, số điện thoại, số ghế, điểm đón, trạng thái và tổng tiền. Không tối ưu thứ tự điểm đón.

Theo hợp đồng, start không đặt thêm điều kiện phải tới giờ khởi hành hay có khách: chuyến OPEN/FULL có thể bắt đầu. Sau start, API đặt chỗ trả 409 `TRIP_NOT_OPEN`. Hoàn thành giữ booking của khách không lên xe ở CONFIRMED; không tự đánh dấu đã đón, hủy booking hoặc hoàn ghế.

| Tình huống | HTTP / mã lỗi |
|---|---|
| Không có JWT hợp lệ | 401 `UNAUTHORIZED` |
| Hành khách, Admin hoặc tài xế khác gọi API quản lý chuyến | 403 `FORBIDDEN` |
| Không tìm thấy chuyến hoặc booking | 404 `NOT_FOUND` |
| Start, pickup, complete sai trạng thái; gửi lại thao tác đã thành công | 409 `INVALID_STATE_TRANSITION` |

## UC-20: xem khách và điểm đón

- Tác nhân: tài xế đã đăng nhập, sở hữu chuyến.
- Kích hoạt: mở danh sách hành khách của chuyến.
- Luồng chính: kiểm tra chuyến và chủ sở hữu; lấy booking chưa hủy theo thời điểm đặt; lấy thông tin các hành khách bằng một truy vấn theo danh sách mã; trả mảng đúng format Postman. Không có khách trả `[]`.
- Luồng thay thế: thiếu đăng nhập/sai vai trò, không phải chủ chuyến, chuyến không tồn tại trả lỗi theo bảng trên. Không trả dữ liệu hành khách cho tài xế khác.

## UC-21: bắt đầu, đón khách, hoàn thành

- Tác nhân: tài xế đã đăng nhập, sở hữu chuyến.
- Tiền điều kiện: bản ghi chuyến hoặc booking tồn tại và thỏa điều kiện trạng thái trong bảng API.
- Luồng chính: khóa dòng chuyến trong giao dịch, kiểm tra chủ sở hữu và trạng thái, cập nhật trạng thái cùng timestamp UTC từ `Clock`, trả response. JPA lưu thay đổi lúc commit.
- Hậu điều kiện: start lưu `started_at`; pickup lưu `picked_up_at`; complete lưu `completed_at`. Số ghế không đổi trong các thao tác này.
- Luồng thay thế: vi phạm trạng thái trả 409 và rollback, timestamp cũ không bị ghi lại. Không bắt buộc tất cả khách đã lên xe mới được complete.

```mermaid
stateDiagram-v2
    OPEN --> IN_PROGRESS: tài xế bắt đầu
    FULL --> IN_PROGRESS: tài xế bắt đầu
    IN_PROGRESS --> COMPLETED: tài xế hoàn thành
```

Booking chỉ chuyển CONFIRMED → PICKED_UP khi chuyến IN_PROGRESS. CANCELLED không có đường pickup.

## Giao dịch và xử lý đồng thời

`CarpoolDriverService` tách khỏi service đăng chuyến và đặt chỗ. Các thao tác ghi đều dùng `CarpoolTripRepository.findByIdForUpdate` (`PESSIMISTIC_WRITE`), cùng khóa với `CarpoolBookingService.book`.

Pickup chỉ đọc `tripId` bằng projection trước khi khóa, sau đó mới đọc entity booking. Nhờ vậy, request chờ khóa không giữ một booking CONFIRMED cũ trong persistence context khi request khác đã đánh dấu PICKED_UP.

```mermaid
sequenceDiagram
    actor Driver as Tài xế
    participant API as Controller
    participant Service as CarpoolDriverService
    participant DB as PostgreSQL
    Driver->>API: POST /carpool/bookings/{id}/pickup + JWT
    API->>Service: pickUp(bookingId, me.id())
    Service->>DB: SELECT trip_id của booking
    Service->>DB: SELECT trip FOR UPDATE
    Service->>Service: Kiểm tra chủ chuyến và IN_PROGRESS
    Service->>DB: Đọc booking sau khi có khóa
    Service->>Service: Kiểm tra CONFIRMED, ghi PICKED_UP và picked_up_at
    Service->>DB: COMMIT
    Service-->>API: CarpoolBookingResponse
    API-->>Driver: 200 OK
```

Không thêm migration, không thay đổi schema V1 đã merge. Không thêm sự kiện thông báo mới ngoài hợp đồng tuần này.

## Ma trận kiểm thử và cách chạy

| Yêu cầu | Ca kiểm thử | Mã kiểm thử |
|---|---|---|
| FR-20 | Danh sách theo thứ tự đặt, bỏ booking hủy, đúng tên/điện thoại/điểm đón/cước; danh sách rỗng | `CarpoolDriverIT.driverListsPickupsAndCompletesTripLeavingNoShowConfirmed`, `ownerGetsEmptyListWhenNoBookings` |
| FR-20, FR-21, NFR-03 | Cả 4 API: không token, PASSENGER, ADMIN, tài xế khác; không lộ dữ liệu hoặc đổi trạng thái | `CarpoolDriverIT.enforcesAuthenticationRoleAndTripOwnership` |
| FR-21 | OPEN/FULL → IN_PROGRESS, đóng nhận chỗ; IN_PROGRESS → COMPLETED | `CarpoolDriverServiceTest`, `CarpoolDriverIT.startsFullTripAndRejectsFurtherBookings` |
| FR-21 | Pickup CONFIRMED đúng thời gian server; từ chối PICKED_UP/CANCELLED; không pickup trước start/sau complete | `CarpoolDriverServiceTest`, `CarpoolDriverIT.cannotPickupOrCompleteBeforeStart` |
| FR-21 | Không ghi lại timestamp khi gửi lặp; khách không lên xe giữ CONFIRMED | `CarpoolDriverIT.driverListsPickupsAndCompletesTripLeavingNoShowConfirmed` |
| FR-20, FR-21 | Chuyến/booking không tồn tại | `CarpoolDriverIT.missingResourcesReturn404` |
| FR-21, FR-23, NFR-02 | Hai luồng đặt chỗ/bắt đầu: không nhận chỗ sau start, số ghế nhất quán; lặp 5 lần | `CarpoolDriverIT.bookingRacingStartCannotReserveAfterStart` |
| FR-21, NFR-02 | Hai request pickup chỉ một thành công; lặp 5 lần | `CarpoolDriverIT.concurrentPickupOnlySucceedsOnce` |
| FR-21, NFR-02 | Pickup/complete đồng thời: pickup trước complete hoặc bị từ chối; lặp 5 lần | `CarpoolDriverIT.pickupRacingCompletePreservesValidFinalState` |

Chạy bằng Java 21 với Docker đang bật:

```powershell
./gradlew.bat clean build integrationTest jacocoTestReport
```

Integration test dùng PostgreSQL 16 riêng do `IntegrationTestBase`/Testcontainers tạo, không dùng database dev. Unit test dùng `Clock.fixed` để kiểm tra timestamp; test đồng thời dùng `CountDownLatch`, không sleep.

Kiểm thử tay: import collection và environment theo README, chạy đăng nhập lấy `driverToken` và `passengerToken`, đăng chuyến, đặt chỗ, rồi lần lượt chạy 4 request tài xế ở thư mục 07. Thử gọi lại pickup/complete để kiểm tra 409 và gọi bằng tài xế khác để kiểm tra 403. Bộ integration test gọi cùng các API với JWT thật; chạy Postman tay cần backend dev đang hoạt động.

### Kết quả ngày 22/11/2026

- `clean build` đã biên dịch và chạy unit test thành công; lần kiểm tra cuối chạy `build integrationTest jacocoTestReport`: BUILD SUCCESSFUL.
- Toàn bộ backend: 217 unit test và 67 integration test thành công, không lỗi và không bỏ qua ca nào.
- Các integration test bao gồm 20 lần tranh số ghế của tuần trước và 15 lần tranh chấp vòng đời mới (3 kịch bản × 5 lần).
- JaCoCo gộp unit và integration: `CarpoolDriverService` bao phủ 48/48 dòng, 12/12 nhánh; cả 3 service Carpool bao phủ 100% dòng.
- Báo cáo máy sinh: `build/reports/tests/test/index.html`, `build/reports/tests/integrationTest/index.html`, `build/reports/jacoco/test/html/index.html`.
- Collection Postman đã bổ sung assertion cho danh sách khách và trạng thái start/pickup/complete; chưa chạy Postman tay trong lần bàn giao này. Các endpoint đã được kiểm tra qua MockMvc/JWT thật trên PostgreSQL 16.
