# TV4 — xe ghép, tuần 2 (26/10–1/11)

## Phạm vi tuần này

Triển khai bước tài xế đăng chuyến ghép (FR-18), ánh xạ entity/repository theo schema V1, và dùng chung Postman collection cùng dữ liệu mẫu của nhánh contracts. Luồng đặt chỗ và quản lý hành khách được đặc tả để dùng chung hợp đồng ở các tuần tiếp theo.

## Use case: tài xế đăng chuyến

**Tác nhân:** tài xế đã đăng nhập bằng JWT và có quyền `ROLE_DRIVER`.

1. Tài xế nhập điểm đi/đến, giờ khởi hành, số chỗ và giá mỗi chỗ.
2. Backend xác thực người dùng và kiểm tra dữ liệu: tọa độ hợp lệ, giờ khởi hành sau hiện tại ít nhất 30 phút, số chỗ từ 1 đến 8, giá là số nguyên VND không âm.
3. Backend tạo chuyến ở trạng thái `OPEN`; `availableSeats` ban đầu bằng `totalSeats`.
4. Backend trả HTTP 201 cùng bản ghi chuyến vừa tạo.

## Hợp đồng API

`POST /api/v1/carpool/trips` yêu cầu bearer token của tài xế. Request không nhận `driverId` từ client; mã tài xế lấy từ principal đã xác thực.

```json
{
  "origin": {
    "text": "Đại học Bách khoa Hà Nội",
    "lat": 21.005,
    "lng": 105.843
  },
  "destination": {
    "text": "Sân bay Nội Bài",
    "lat": 21.2212,
    "lng": 105.8072
  },
  "departureTime": "2026-11-03T02:15:00Z",
  "totalSeats": 3,
  "pricePerSeat": 120000
}
```

Phản hồi thành công gồm `id`, thông tin tài xế, `origin`/`destination`, giờ khởi hành, `totalSeats`, `availableSeats`, `pricePerSeat`, `currency`, `status` và `createdAt`. Lỗi validation dùng định dạng chung của API (`VALIDATION_ERROR`); thiếu đăng nhập trả `UNAUTHORIZED`, sai vai trò trả `FORBIDDEN`, tài xế chưa được Admin duyệt trả 409 `DRIVER_NOT_APPROVED`.

Controller lấy mã tài xế bằng `@AuthenticationPrincipal AuthUser me` (`me.id()`) và chặn vai trò bằng `@PreAuthorize("hasRole('DRIVER')")`, giống các module khác. Giờ khởi hành kiểm tra bằng `@MinLeadTime(minutes = 30)` để lỗi 400 có `details[].field = "departureTime"` như Postman.

## Trình tự tạo chuyến

```mermaid
sequenceDiagram
    actor Driver as Tài xế
    participant Filter as JwtAuthFilter
    participant API as CarpoolTripController
    participant Service as CarpoolTripService
    participant DB as PostgreSQL
    Driver->>Filter: POST /api/v1/carpool/trips + JWT + thông tin chuyến
    Filter->>API: AuthUser (id, role DRIVER)
    API->>Service: createTrip(me.id(), request)
    Service->>DB: SELECT hồ sơ tài xế (users + driver_profiles)
    Service->>DB: INSERT carpool_trips (status=OPEN, available_seats=total_seats)
    DB-->>Service: chuyến mới
    Service-->>API: CarpoolTripResponse
    API-->>Driver: 201 Created + dữ liệu chuyến
```

## Mô hình dữ liệu

```mermaid
erDiagram
    USERS ||--o{ CARPOOL_TRIPS : drives
    USERS ||--o{ CARPOOL_BOOKINGS : books
    CARPOOL_TRIPS ||--o{ CARPOOL_BOOKINGS : contains
    USERS {
        bigint id PK
    }
    CARPOOL_TRIPS {
        bigint id PK
        bigint driver_id FK
        string origin_text
        double origin_lat
        double origin_lng
        string destination_text
        double dest_lat
        double dest_lng
        timestamptz departure_time
        smallint total_seats
        smallint available_seats
        bigint price_per_seat
        string status
        timestamptz created_at
        timestamptz updated_at
        timestamptz started_at
        timestamptz completed_at
        timestamptz cancelled_at
    }
    CARPOOL_BOOKINGS {
        bigint id PK
        bigint trip_id FK
        bigint passenger_id FK
        smallint seats
        string pickup_text
        double pickup_lat
        double pickup_lng
        string status
        timestamptz created_at
        timestamptz updated_at
        timestamptz picked_up_at
        timestamptz cancelled_at
    }
```

Các ràng buộc dữ liệu: tổng chỗ từ 1 đến 8; chỗ còn lại từ 0 đến tổng chỗ; giá mỗi chỗ không âm; tọa độ nằm trong giới hạn địa lý. Mỗi hành khách chỉ có một đặt chỗ chưa hủy trên một chuyến.

## Mockup bàn giao cho Flutter

Repo clone hiện tại chỉ chứa backend, không có `pubspec.yaml` hay ứng dụng Flutter. [Mockup HTML](create-trip-mockup.html) chốt trường và hành vi để TV5 tích hợp vào repo mobile:

```text
ĐĂNG CHUYẾN GHÉP
Điểm đi                 [Tìm địa điểm / chọn trên bản đồ]
Điểm đến                [Tìm địa điểm / chọn trên bản đồ]
Ngày, giờ khởi hành     [Chọn ngày] [Chọn giờ]
Số chỗ                  [-]  5  [+]       (1–8)
Giá mỗi chỗ (VND)       [                    ]
                                      [Đăng chuyến]

Sau khi thành công: Chuyến đã được đăng · 5 chỗ còn trống
```

## Điểm tích hợp

- Các bảng `carpool_trips` và `carpool_bookings` đã có trong `V1__init_core.sql`; không tạo migration bổ sung cho ticket này.
- Seed dùng chung `db/seed/seed_dev.sql` đã có chuyến và đặt chỗ mẫu.
- Collection Postman dùng chung nằm tại `docs/contracts/postman/Brag.postman_collection.json`.
- Danh sách chuyến, đặt chỗ, danh sách hành khách và cập nhật trạng thái chuyến vẫn thuộc hợp đồng xe ghép nhưng chưa được triển khai trong lát cắt tuần 2 này.
