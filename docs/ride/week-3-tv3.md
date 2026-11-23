# Tuần 3 – TV3: API ước tính cước và tạo chuyến

Phạm vi: FR-03, FR-04, FR-05, FR-28, FR-29. Code bám hợp đồng Postman thư mục 03.

## 1. Endpoint

| Endpoint | Vai trò | Mã thành công | Ghi chú |
|---|---|---|---|
| `POST /api/v1/rides/estimate` | PASSENGER | 200 | Haversine + `FareCalculator`, chưa ghi CSDL |
| `POST /api/v1/rides` | PASSENGER | 201 | Tạo `SEARCHING`, chốt cước, kích hoạt Dispatch sau commit |
| `GET /api/v1/rides/current` | PASSENGER | 200 / 204 | Chuyến đang hoạt động, dùng khi Flutter kết nối lại |
| `GET /api/v1/rides/{id}` | Mọi vai trò đã đăng nhập | 200 | Chỉ hành khách, tài xế của chuyến hoặc Admin |

Mã lỗi dùng lại `ErrorCodes`: `ACTIVE_RIDE_EXISTS`, `FORBIDDEN`, `NOT_FOUND`, `VALIDATION_ERROR`.

## 2. Thành phần

| Lớp | Trách nhiệm |
|---|---|
| `Ride` | Ánh xạ bảng `rides`; `status` dùng `dispatch.RideStatus` |
| `RideRepository` | Kiểm tra chuyến hoạt động, lấy chuyến hiện tại |
| `RideService` | Ước tính, tạo, xem; gọi Dispatch sau khi transaction commit |
| `RideController` | REST, phân quyền bằng `@PreAuthorize` |
| `RideResponse` | Response dùng chung, khớp JSON Postman |

## 3. Quyết định thiết kế

- **Cước chốt lúc tạo**: `distance_km`, `surge_multiplier`, `fare` ghi một lần, không tính lại.
- **FR-28 tuần 5**: tuần 3 dùng hệ số `1.0`; công thức surge thật làm ở tuần 5.
- **FR-29**: kiểm tra trước bằng `existsByPassengerIdAndStatusIn`, unique index
  `ux_rides_active_passenger` là lớp chặn cuối; bắt `DataIntegrityViolationException` và trả 409.
- **Dispatch sau commit**: `TransactionSynchronization.afterCommit` để không mời tài xế cho chuyến bị rollback.
- **Ánh xạ CSDL**: `distance_km` và `surge_multiplier` dùng `BigDecimal` đúng precision/scale,
  `search_radius_km` dùng `Short` để khớp `SMALLINT` khi Hibernate `validate`.

## 4. Kiểm thử

| Test | Nội dung |
|---|---|
| `RideServiceTest` | Ước tính khớp Postman; tạo chuyến; FR-29; tranh chấp unique index; phân quyền xem |
| `RideControllerTest` | 201/200/204, 400 validate, 401 thiếu token, 403 sai vai trò |
| `RideApiIT` | PostgreSQL thật: ánh xạ entity, tạo lần hai trả 409, `GET /current` |
