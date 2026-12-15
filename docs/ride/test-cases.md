# Ride & Location Test Plan (TV3)

Week 6 test plan for UC-08 to UC-13. The table doubles as the traceability
source for the test report. "Result" is filled when the suite is executed.

## 1. Techniques

| Area | Technique |
|---|---|
| Surge multiplier (FR-28) | Equivalence partitioning and boundary values on `r = demand/supply` |
| Fare (FR-04) | Boundary values for 0 km, rounding to the next 1,000 VND |
| Ride cancellation (FR-07) | State-transition table and negative ownership tests |
| Rate limiting (NFR-08) | Boundary values at request 30 and 31 |
| Coordinates (FR-09) | Boundary values at lat ±90, lng ±180 |

### Surge equivalence classes

| Class | Condition | Expected surge |
|---|---|---|
| A | demand = 0 or r ≤ 1 | 1.0 |
| B | 1 < r < 2 | `round(1 + 0.5 × (r - 1), 1)` |
| C | r ≥ 2 | 2.0 |
| D | supply = 0 and demand > 0 | 2.0 |

### Boundary values

| Field | Valid | Invalid |
|---|---|---|
| `lat` | -90, 0, 90 | -90.01, 90.01, null |
| `lng` | -180, 0, 180 | -180.01, 180.01, null |
| `distanceKm` | 0 | negative (rejected by `FareCalculator`) |
| Location requests | 30 in a minute | 31st in a minute |

## 2. Test cases

| Mã test case | Mã yêu cầu | Kỹ thuật | Tiền điều kiện | Các bước và dữ liệu | Kết quả mong đợi | Người viết, người chạy |
|---|---|---|---|---|---|---|
| TC-RIDE-01 | FR-04 | Giá trị biên | Passenger đăng nhập | `POST /rides/estimate`, CAR_4, 2.81 km | 200, fare 38.000đ | TV3, TV2 |
| TC-RIDE-02 | FR-04 | Giá trị biên | Quãng đường 0 km | `POST /rides/estimate`, pickup = dropoff | 200, fare = giá mở cửa | TV3, TV2 |
| TC-RIDE-03 | FR-28 | Phân lớp tương đương | demand/supply = 10/10 | Gọi estimate | surge = 1.0, fare 38.000đ | TV3, TV2 |
| TC-RIDE-04 | FR-28 | Giá trị biên | demand/supply = 16/10 | Gọi estimate | surge = 1.3, fare 49.000đ | TV3, TV2 |
| TC-RIDE-05 | FR-28 | Giá trị biên | demand/supply = 30/10 | Gọi estimate | surge = 2.0 | TV3, TV2 |
| TC-RIDE-06 | FR-28 | Giá trị biên | demand = 5, supply = 0 | Gọi estimate | surge = 2.0, fare 75.000đ | TV3, TV2 |
| TC-RIDE-07 | FR-05, FR-29 | Luồng chính + âm | Passenger chưa có chuyến | Tạo chuyến lần 1, rồi lần 2 | 201 SEARCHING, rồi 409 `ACTIVE_RIDE_EXISTS` | TV3, TV2 |
| TC-RIDE-08 | FR-28 | Kiểm thử trạng thái | demand/supply = 16/10 | Tạo chuyến | `rides.surge_multiplier = 1.3`, fare 49.000đ | TV3, TV2 |
| TC-RIDE-09 | FR-07 | Bảng quyết định | Chuyến SEARCHING/DISPATCHING/ACCEPTED | `POST /rides/{id}/cancel` | 200 CANCELLED, `cancel_reason` đúng | TV3, TV2 |
| TC-RIDE-10 | FR-07 | Bảng quyết định | Chuyến ARRIVED/IN_PROGRESS | `POST /rides/{id}/cancel` | 409 `INVALID_STATE_TRANSITION` | TV3, TV2 |
| TC-RIDE-11 | FR-07 | Test âm | Passenger khác gọi hủy | `POST /rides/{id}/cancel` | 403 `FORBIDDEN` | TV3, TV2 |
| TC-RIDE-12 | FR-06 | Luồng chính | Chuyến ACCEPTED, có tài xế | `POST /rides/{id}/arrive`, `/start`, `/complete` | 200 ARRIVED → IN_PROGRESS → COMPLETED | TV3, TV2 |
| TC-RIDE-13 | FR-06 | Kiểm thử trạng thái | Chuyến ACCEPTED | Gọi `/start` | 409 `INVALID_STATE_TRANSITION` | TV3, TV2 |
| TC-RIDE-14 | FR-06 | Giá trị biên | `location_updated_at` = now | `GET /rides/{id}/driver-location` | 200, `stale = false` | TV3, TV2 |
| TC-RIDE-15 | FR-06 | Giá trị biên | `location_updated_at` = now − 31s | `GET /rides/{id}/driver-location` | 200, `stale = true` | TV3, TV2 |
| TC-RIDE-16 | FR-06 | Test âm | Chuyến chưa có tài xế | `GET /rides/{id}/driver-location` | 409 `INVALID_STATE_TRANSITION` | TV3, TV2 |
| TC-RIDE-17 | FR-03 | Luồng chính | Passenger có 2 chuyến (COMPLETED, CANCELLED) | `GET /rides/history?page=0&size=10` | 200, content 2, totalElements 2 | TV3, TV2 |
| TC-RIDE-18 | FR-03 | Test âm | Passenger chưa có chuyến | Gọi history | 200, content rỗng, totalElements 0 | TV3, TV2 |
| TC-RIDE-19 | FR-28 | Giá trị biên | demand/supply = 11/10 | Gọi estimate | surge = 1.1, fare 42.000đ | TV3, TV2 |
| TC-DRV-01 | FR-09 | Luồng chính | Tài xế đã duyệt, offline | `PATCH /drivers/me/availability` online = true | 200, online = true | TV3, TV1 |
| TC-DRV-02 | FR-09 | Luồng chính | Tài xế đã duyệt, online, không có chuyến | PATCH online = false | 200, online = false | TV3, TV1 |
| TC-DRV-03 | FR-09 | Test âm | Tài xế chưa duyệt | PATCH online = true | 409 `DRIVER_NOT_APPROVED` | TV3, TV1 |
| TC-DRV-04 | FR-09 | Bảng quyết định | Tài xế có chuyến ACCEPTED | PATCH online = false | 409 `USER_HAS_ACTIVE_RIDE` | TV3, TV1 |
| TC-DRV-05 | FR-09 | Test âm | Passenger gọi PATCH | PATCH availability | 403 `FORBIDDEN` | TV3, TV1 |
| TC-LOC-01 | NFR-08 | Giá trị biên | Driver online, chưa gửi request nào | Gửi 30 request `PUT /drivers/me/location` | Cả 30 trả 204 | TV3, TV1 |
| TC-LOC-02 | NFR-08 | Giá trị biên | Đã gửi 30 request trong phút | Gửi request thứ 31 | 429 `RATE_LIMITED`, `Retry-After: 2` | TV3, TV1 |
| TC-LOC-03 | NFR-08 | Test âm | Hai tài xế khác nhau | Mỗi người gửi 30 request | Không tài xế nào bị chặn oan | TV3, TV1 |
| TC-LOC-04 | FR-09 | Giá trị biên | Driver đăng nhập | `PUT /drivers/me/location` với lat = 91 | 400 `VALIDATION_ERROR`, field `lat` | TV3, TV1 |
| TC-LOC-05 | FR-09 | Giá trị biên | Driver đăng nhập | `PUT /drivers/me/location` với lng = -181 | 400 `VALIDATION_ERROR`, field `lng` | TV3, TV1 |
| TC-LOC-06 | FR-09 | Test âm | Không có token | `PUT /drivers/me/location` | 401 `UNAUTHORIZED` | TV3, TV1 |
| TC-LOC-07 | NFR-08 | Giá trị biên | Đã dùng hết 30 token | Chờ 2 giây rồi gửi request tiếp | Request kế tiếp được chấp nhận (204) | TV3, TV1 |

## 3. Cancellation decision table

| Current state | Passenger cancels | Result |
|---|---|---|
| SEARCHING | Yes | CANCELLED |
| DISPATCHING | Yes | CANCELLED, pending offer closed |
| ACCEPTED | Yes | CANCELLED, driver released |
| ARRIVED | Yes | 409 INVALID_STATE_TRANSITION |
| IN_PROGRESS | Yes | 409 INVALID_STATE_TRANSITION |
| COMPLETED | Yes | 409 INVALID_STATE_TRANSITION |
| CANCELLED | Yes | 409 INVALID_STATE_TRANSITION |

## 4. Driver availability decision table

| Approved | Active ride | Requested online | Result |
|---|---|---|---|
| Yes | No | true | 200, online |
| Yes | No | false | 200, offline |
| Yes | Yes | false | 409 `USER_HAS_ACTIVE_RIDE` |
| No | No | true | 409 `DRIVER_NOT_APPROVED` |
| No | No | false | 200, offline |
