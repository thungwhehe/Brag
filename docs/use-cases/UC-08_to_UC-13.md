# TÀI LIỆU ĐẶC TẢ USE CASE – PHÂN HỆ RIDE VÀ LOCATION (TV3)

**Dự án:** Hệ thống Đặt xe và Điều phối Thời gian thực – Brag App (Group 16)  
**Chủ trách nhiệm:** TV3 · Huy Quang (Ride & Pricing; Location & Kênh WebSocket)  
**Phạm vi yêu cầu phụ trách:** FR-03, FR-04, FR-05, FR-06, FR-07, FR-09, FR-28, FR-29, NFR-01, NFR-07, NFR-08  
**Tài liệu tham chiếu:**
- Hợp đồng REST API: `docs/contracts/postman/Brag.postman_collection.json`
- Hợp đồng STOMP WebSocket: `docs/contracts/STOMP.md`
- Schema CSDL: `src/main/resources/db/migration/V1__init_core.sql`
- Kế hoạch tuần 1 (Mục 10 bản đề xuất môn học)

---

## Danh mục Use Case Phân hệ Ride & Location

| Mã UC | Tên Use Case | Actor chính | Mã yêu cầu (Traceability) | Endpoint REST / Kênh STOMP |
|---|---|---|---|---|
| **UC-08** | Bật / Tắt trạng thái Sẵn sàng nhận cuốc | Tài xế (Driver) | FR-09 | `PATCH /api/v1/drivers/me/availability` |
| **UC-09** | Cập nhật vị trí tài xế định kỳ | Tài xế (Client Background) | FR-09, NFR-01, NFR-08 | `PUT /api/v1/drivers/me/location` / `/app/driver.location` |
| **UC-10** | Ước tính cước phí và quãng đường | Hành khách (Passenger) | FR-04, FR-28 | `POST /api/v1/rides/estimate` |
| **UC-11** | Tạo chuyến xe (Tìm tài xế) | Hành khách (Passenger) | FR-05, FR-28, FR-29 | `POST /api/v1/rides` |
| **UC-12** | Theo dõi vị trí tài xế & chi tiết chuyến | Hành khách, Tài xế | FR-03, FR-06, NFR-01 | `GET /api/v1/rides/{id}/driver-location`, `GET /rides/{id}` |
| **UC-13** | Hủy chuyến xe | Hành khách (Passenger) | FR-07 | `POST /api/v1/rides/{id}/cancel` |

---

## UC-08: Bật / Tắt trạng thái Sẵn sàng nhận cuốc (Driver Availability)

### 1. Thông tin chung
- **Mã Use Case:** `UC-08`
- **Tên Use Case:** Bật / Tắt trạng thái Sẵn sàng nhận cuốc (Toggle Driver Availability)
- **Tác nhân chính:** Tài xế (Driver)
- **Tác nhân phụ:** Dispatch Service (TV2), Notification Service (TV1)
- **Mục tiêu:** Cho phép tài xế chuyển đổi trạng thái làm việc giữa trực tuyến (ONLINE - sẵn sàng nhận lời mời cuốc xe) và ngoại tuyến (OFFLINE - nghỉ ngơi, không nhận lời mời).
- **Mã yêu cầu:** `FR-09`

### 2. Tiền điều kiện
- Tài xế đã đăng nhập thành công vào ứng dụng và sở hữu JWT hợp lệ với quyền `ROLE_DRIVER`.
- Hồ sơ tài xế (`driver_profiles`) đã được quản trị viên phê duyệt (`is_approved = TRUE`).

### 3. Hậu điều kiện
- **Thành công:** Cột `is_online` trong bảng `driver_profiles` được cập nhật thành `TRUE` hoặc `FALSE`. Dispatch Engine cập nhật danh sách ứng viên sẵn sàng.
- **Thất bại:** Trạng thái tài xế giữ nguyên, thông báo lỗi được hiển thị trên giao diện ứng dụng.

### 4. Luồng sự kiện chính (Basic Flow)
| Bước | Hành động của Tài xế | Phản hồi của Hệ thống |
|---|---|---|
| 1 | Tài xế gạt công tắc "Sẵn sàng" trên màn hình chính của ứng dụng. | |
| 2 | Ứng dụng gửi yêu cầu `PATCH /api/v1/drivers/me/availability` kèm body `{"online": true}` (hoặc `false`). | |
| 3 | | Hệ thống xác thực danh tính tài xế từ Token JWT. |
| 4 | | Hệ thống truy vấn `driver_profiles` của tài xế và kiểm tra: <br>a. `is_approved == true`. <br>b. Nếu yêu cầu tắt (`online = false`), kiểm tra tài xế có đang trong chuyến đi hoạt động (`current_ride_id != null`) hay không. |
| 5 | | Hệ thống cập nhật `is_online = :online` và `location_updated_at = now()`. |
| 6 | | Hệ thống trả về mã `200 OK` kèm dữ liệu: <br>`{"online": true, "updatedAt": "2026-11-03T02:15:00Z"}`. |
| 7 | Giao diện tài xế đổi sang chế độ radar tìm cuốc hoặc trạng thái nghỉ. | |

### 5. Luồng ngoại lệ (Exception Flows)
- **4a. Tài xế chưa được duyệt (`is_approved == false`):**
  - Hệ thống từ chối cập nhật.
  - Trả về mã lỗi HTTP `409 Conflict`, JSON:
    `{"status": 409, "code": "DRIVER_NOT_APPROVED", "message": "Tài khoản tài xế chưa được duyệt"}`.
  - Client hiển thị thông báo yêu cầu chờ Admin duyệt hồ sơ.
- **4b. Tài xế đang trong chuyến đi cố gắng tắt trạng thái sẵn sàng:**
  - Hệ thống kiểm tra thấy `current_ride_id IS NOT NULL` hoặc có chuyến ở trạng thái `ACCEPTED`, `ARRIVED`, `IN_PROGRESS`.
  - Trả về mã lỗi HTTP `409 Conflict`, JSON:
    `{"status": 409, "code": "USER_HAS_ACTIVE_RIDE", "message": "Không thể tắt khi đang có chuyến"}`.
- **3a. Token không hợp lệ hoặc hết hạn:**
  - Trả về HTTP `401 Unauthorized` (`UNAUTHORIZED`).

### 6. Quy tắc nghiệp vụ & Ràng buộc
- Ràng buộc CSDL: `CONSTRAINT ck_driver_online_requires_approval CHECK (NOT is_online OR is_approved)`.
- Khi bật `online = true`, thiết bị tài xế bắt đầu kích hoạt dịch vụ chạy ngầm gửi tọa độ GPS định kỳ (UC-09).

---

## UC-09: Cập nhật vị trí tài xế định kỳ (Driver Location Update)

### 1. Thông tin chung
- **Mã Use Case:** `UC-09`
- **Tên Use Case:** Cập nhật vị trí tài xế định kỳ (Update Driver GPS Location)
- **Tác nhân chính:** Ứng dụng Tài xế (Flutter Foreground Service)
- **Tác nhân phụ:** Location Service (TV3), Dispatch Service (TV2), Hành khách (theo dõi)
- **Mục tiêu:** Cập nhật tọa độ thực tế của phương tiện lên máy chủ phục vụ tính khoảng cách điều phối và theo dõi hành trình.
- **Mã yêu cầu:** `FR-09`, `NFR-01` (Độ trễ < 2s), `NFR-08` (Rate Limiting)

### 2. Tiền điều kiện
- Tài xế đã đăng nhập, tài khoản hợp lệ.
- Ứng dụng được cấp quyền truy cập vị trí nền (`ACCESS_FINE_LOCATION`, `ACCESS_BACKGROUND_LOCATION`).
- Tài xế đang ở trạng thái `is_online = true` hoặc đang thực hiện chuyến đi.

### 3. Hậu điều kiện
- **Thành công:** Tọa độ `lat`, `lng` và thời gian `location_updated_at` trong `driver_profiles` được ghi nhận mới nhất.
- **Thất bại:** Tọa độ cũ được giữ nguyên, hệ thống ghi log cảnh báo hoặc chặn yêu cầu nếu vượt ngưỡng tần suất.

### 4. Luồng sự kiện chính (Basic Flow)
| Bước | Hành động của Ứng dụng Tài xế | Phản hồi của Hệ thống |
|---|---|---|
| 1 | Dịch vụ Foreground Service thu thập tọa độ GPS mới từ phần cứng (mỗi 5 giây ở Version 1, mỗi 3 giây ở Version 3). | |
| 2 | Ứng dụng gửi `PUT /api/v1/drivers/me/location` kèm body `{"lat": 21.0055, "lng": 105.8432}`. | |
| 3 | | Bộ lọc Rate Limiter kiểm tra tần suất gửi của tài xế (NFR-08: tối đa 30 requests/phút). |
| 4 | | Hệ thống kiểm tra tọa độ hợp lệ (-90 <= lat <= 90 và -180 <= lng <= 180). |
| 5 | | Hệ thống cập nhật bản ghi `driver_profiles`: <br>`UPDATE driver_profiles SET lat = :lat, lng = :lng, location_updated_at = now() WHERE user_id = :driverId`. |
| 6 | | Hệ thống trả về HTTP `204 No Content`. |
| 7 | | *(Version 3)* Nếu tài xế đang có `current_ride_id`, hệ thống phát tin nhắn STOMP tới topic `/topic/rides.{rideId}.location`. |

### 5. Luồng ngoại lệ (Exception Flows)
- **3a. Tài xế gửi quá tần suất (Spam GPS > 30 requests/phút):**
  - Hệ thống chặn xử lý tại bộ lọc Rate Limiter.
  - Trả về HTTP `429 Too Many Requests`, kèm header `Retry-After: <số giây>` và JSON:
    `{"status": 429, "code": "RATE_LIMITED", "message": "Bạn gửi quá nhiều yêu cầu, thử lại sau 12 giây"}`.
- **4a. Tọa độ nằm ngoài phạm vi địa lý:**
  - Trả về HTTP `400 Bad Request`, JSON:
    `{"status": 400, "code": "VALIDATION_ERROR", "message": "Dữ liệu không hợp lệ", "details": [{"field": "lat", "message": "lat phải nằm trong khoảng -90 đến 90"}]}`.

### 6. Quy tắc nghiệp vụ & Ràng buộc
- Tọa độ lưu trữ theo hệ chuẩn WGS84 dạng số thực chính xác kép (Double precision).
- Ràng buộc CSDL: `CONSTRAINT ck_driver_lat CHECK (lat BETWEEN -90 AND 90)`, `CONSTRAINT ck_driver_lng CHECK (lng BETWEEN -180 AND 180)`.

---

## UC-10: Ước tính cước phí và quãng đường (Ride Fare & Distance Estimation)

### 1. Thông tin chung
- **Mã Use Case:** `UC-10`
- **Tên Use Case:** Ước tính cước phí và quãng đường (Estimate Ride Distance and Fare)
- **Tác nhân chính:** Hành khách (Passenger)
- **Tác nhân phụ:** Pricing Service (TV3), Location Service (TV3)
- **Mục tiêu:** Giúp hành khách biết trước quãng đường di chuyển và chi phí ước tính theo từng loại phương tiện trước khi đưa ra quyết định đặt xe.
- **Mã yêu cầu:** `FR-04`, `FR-28` (Surge Pricing)

### 2. Tiền điều kiện
- Hành khách đã đăng nhập vào hệ thống (Bearer Token hợp lệ).
- Đã chọn xong tọa độ điểm đón (Pickup) và điểm đến (Dropoff).

### 3. Hậu điều kiện
- **Thành công:** Trả về thông số quãng đường (`distanceKm`), chi tiết biểu giá (`baseFare`, `perKmRate`), hệ số cao điểm (`surgeMultiplier`), và tổng tiền cước dự kiến (`estimatedFare`). Không làm thay đổi dữ liệu trong CSDL.
- **Thất bại:** Báo lỗi dữ liệu không hợp lệ.

### 4. Luồng sự kiện chính (Basic Flow)
| Bước | Hành động của Hành khách | Phản hồi của Hệ thống |
|---|---|---|
| 1 | Hành khách nhập hoặc chọn điểm đón và điểm đến trên bản đồ; chọn phương tiện (`CAR_4`). | |
| 2 | Ứng dụng gửi `POST /api/v1/rides/estimate` kèm JSON: <br>`{"pickup": {"lat": 21.005, "lng": 105.843}, "dropoff": {"lat": 21.0288, "lng": 105.8522}, "vehicleType": "CAR_4"}`. | |
| 3 | | Hệ thống tính khoảng cách giữa điểm đón và điểm trả theo công thức Haversine (`GeoUtils.haversineKm`): `distanceKm = 2.81`. |
| 4 | | Hệ thống tính toán hệ số cao điểm theo tỷ lệ nhu cầu/nguồn cung `r = demand/supply` trong khu vực: nếu `r ≤ 1.0` thì `surgeMultiplier = 1.0`; ngược lại `surgeMultiplier = min(2.0, round(1.0 + 0.5 × (r − 1.0), 1))` (công thức tại mục 6). |
| 5 | | Hệ thống lấy bảng giá từ `PricingProperties` tương ứng với `vehicleType`: <br>CAR_4: `baseFare = 12000`, `perKmRate = 9000`. |
| 6 | | Hệ thống tính toán cước phí bằng `FareCalculator`: <br>`fare = ceil(((baseFare + distanceKm * perKmRate) * surgeMultiplier) / 1000) * 1000`. <br>Ví dụ: `(12000 + 2.81 * 9000) * 1.0 = 37290` -> làm tròn lên `38000 VND`. |
| 7 | | Hệ thống trả về mã `200 OK` kèm JSON: <br>`{"distanceKm": 2.81, "vehicleType": "CAR_4", "baseFare": 12000, "perKmRate": 9000, "surgeMultiplier": 1.0, "estimatedFare": 38000, "currency": "VND"}`. |
| 8 | Ứng dụng hiển thị số km và số tiền cước ước tính trên giao diện. | |

### 5. Luồng ngoại lệ (Exception Flows)
- **2a. Tọa độ điểm đón hoặc điểm trả không hợp lệ:**
  - Trả về HTTP `400 Bad Request` (`VALIDATION_ERROR`).
- **2b. Loại xe không hỗ trợ:**
  - Nếu `vehicleType` không nằm trong danh mục (`MOTORBIKE`, `CAR_4`, `CAR_7`):
  - Trả về HTTP `400 Bad Request` (`VALIDATION_ERROR`).

### 6. Quy tắc nghiệp vụ & Bảng giá
- **Bảng giá chuẩn (định nghĩa trong `PricingProperties`):**
  - `MOTORBIKE`: Giá mở cửa 10.000 VND, Đơn giá 5.000 VND/km.
  - `CAR_4`: Giá mở cửa 12.000 VND, Đơn giá 9.000 VND/km.
  - `CAR_7`: Giá mở cửa 15.000 VND, Đơn giá 11.000 VND/km.
- **Công thức tính Surge Multiplier (FR-28):**
  - $r = \frac{\text{Số chuyến đang tìm xe}}{\text{Số tài xế online sẵn sàng}}$
  - Nếu $r \le 1.0 \Rightarrow \text{surgeMultiplier} = 1.0$
  - Nếu $r > 1.0 \Rightarrow \text{surgeMultiplier} = \min(2.0, \text{round}(1.0 + 0.5 \times (r - 1.0), 1))$
- **Nguồn demand/supply (version 1):** demand = số chuyến `SEARCHING` + `DISPATCHING`; supply = số tài xế
  `is_online`, `is_approved`, `current_ride_id IS NULL` và tài khoản đang hoạt động. Hệ số được chốt vào
  `rides.surge_multiplier` khi tạo chuyến.

---

## UC-11: Tạo chuyến xe và tìm tài xế (Ride Creation & Request)

### 1. Thông tin chung
- **Mã Use Case:** `UC-11`
- **Tên Use Case:** Tạo chuyến xe và tìm tài xế (Create Ride & Trigger Dispatch)
- **Tác nhân chính:** Hành khách (Passenger)
- **Tác nhân phụ:** Dispatch Engine (TV2), WebSocket Service (TV3)
- **Mục tiêu:** Tạo bản ghi chuyến xe mới ở trạng thái `SEARCHING`, chốt giá cước và hệ số cao điểm, kích hoạt tiến trình điều phối thác đổ (Cascade Dispatch) tìm tài xế gần nhất.
- **Mã yêu cầu:** `FR-05`, `FR-28`, `FR-29` (Mỗi khách tối đa 1 chuyến đang hoạt động)

### 2. Tiền điều kiện
- Hành khách đã đăng nhập với vai trò `ROLE_PASSENGER`.
- Hành khách hiện **không** có bất kỳ chuyến đi nào chưa kết thúc (không ở các trạng thái: `SEARCHING`, `DISPATCHING`, `ACCEPTED`, `ARRIVED`, `IN_PROGRESS`).

### 3. Hậu điều kiện
- **Thành công:** Bản ghi chuyến xe được thêm vào bảng `rides` với trạng thái `SEARCHING`. Tiến trình Dispatch bắt đầu tìm tài xế trong bán kính 3 km.
- **Thất bại:** Không có bản ghi chuyến xe nào được tạo; trả về mã lỗi 409 nếu khách đang có chuyến khác.

### 4. Luồng sự kiện chính (Basic Flow)
| Bước | Hành động của Hành khách | Phản hồi của Hệ thống |
|---|---|---|
| 1 | Hành khách bấm nút "Đặt xe" sau khi xem thông tin cước ước tính. | |
| 2 | Ứng dụng gửi `POST /api/v1/rides` kèm tọa độ, địa chỉ điểm đón/trả và loại phương tiện. | |
| 3 | | Hệ thống kiểm tra ràng buộc nghiệp vụ FR-29: Hành khách có đang có chuyến hoạt động không? |
| 4 | | Hệ thống tính toán lại khoảng cách và chốt cứng `surge_multiplier` và `fare` tại thời điểm tạo. |
| 5 | | Hệ thống lưu chuyến đi vào CSDL: <br>`status = 'SEARCHING'`, `search_radius_km = 3`, `created_at = now()`. |
| 6 | | Hệ thống kích hoạt tác vụ Cascade Dispatch (bất đồng bộ) chuyển chuyến đi sang `DISPATCHING` để quét tìm ứng viên tài xế gần nhất. |
| 7 | | Hệ thống trả về mã `201 Created` kèm thông tin chuyến đi vừa tạo. |
| 8 | Ứng dụng chuyển sang màn hình chờ tài xế và đăng ký lắng nghe kênh `/user/queue/ride-updates` qua WebSocket. | |

### 5. Luồng ngoại lệ (Exception Flows)
- **3a. Hành khách đang có chuyến đi chưa hoàn thành (Vi phạm FR-29):**
  - Hệ thống phát hiện khách đang có chuyến ở trạng thái `SEARCHING`, `DISPATCHING`, `ACCEPTED`, `ARRIVED`, hoặc `IN_PROGRESS`.
  - Trả về mã lỗi HTTP `409 Conflict`, JSON:
    `{"status": 409, "code": "ACTIVE_RIDE_EXISTS", "message": "Bạn đang có một chuyến chưa kết thúc"}`.
- **5a. Lỗi tranh chấp đồng thời (hai luồng cùng gọi tạo chuyến cho một khách):**
  - Service chủ động kiểm tra chuyến đang hoạt động trước khi tạo (`existsBy...`) và ném `ApiException.conflict(ErrorCodes.ACTIVE_RIDE_EXISTS, "Bạn đang có một chuyến chưa kết thúc")`.
  - Unique index `ux_rides_active_passenger` là lớp chặn cuối ở CSDL; nếu xảy ra tranh chấp đồng thời, Service tự bắt `DataIntegrityViolationException` khi lưu và ném `ApiException.conflict(ErrorCodes.ACTIVE_RIDE_EXISTS, "Bạn đang có một chuyến chưa kết thúc")` để trả về HTTP `409 Conflict` (GlobalExceptionHandler không bắt lỗi này, xem `docs/contracts/README.md` và tham khảo `AdminDriverService.createDriver`).

### 6. Quy tắc nghiệp vụ & Ràng buộc
- Ràng buộc CSDL: `CREATE UNIQUE INDEX ux_rides_active_passenger ON rides (passenger_id) WHERE status IN ('SEARCHING', 'DISPATCHING', 'ACCEPTED', 'ARRIVED', 'IN_PROGRESS');`.
- Giá cước và hệ số cao điểm sau khi tạo chuyến là cố định (không thay đổi dù thời gian đón xe kéo dài).

---

## UC-12: Theo dõi vị trí tài xế và tiến trình chuyến đi (Ride Tracking & Details)

### 1. Thông tin chung
- **Mã Use Case:** `UC-12`
- **Tên Use Case:** Theo dõi vị trí tài xế và tiến trình chuyến đi (Track Driver Location & Ride Details)
- **Tác nhân chính:** Hành khách (Passenger)
- **Tác nhân phụ:** Tài xế (Driver), Location Service (TV3)
- **Mục tiêu:** Cung cấp tọa độ thời gian thực của tài xế và trạng thái chuyến đi để hiển thị chuyển động của xe trên bản đồ ứng dụng khách.
- **Mã yêu cầu:** `FR-03`, `FR-06`, `NFR-01` (Độ trễ cập nhật < 2s)

### 2. Tiền điều kiện
- Chuyến xe đã được tài xế chấp nhận (`status` thuộc `ACCEPTED`, `ARRIVED`, `IN_PROGRESS`) và đã có `driver_id`.
- Người yêu cầu phải là Hành khách đặt chuyến hoặc Tài xế nhận chuyến (hoặc Admin).

### 3. Hậu điều kiện
- **Thành công:** Tọa độ GPS mới nhất của tài xế được trả về; marker xe trên bản đồ của hành khách di chuyển tương ứng.
- **Thất bại:** Trả về thông báo lỗi nếu chuyến xe chưa có tài xế hoặc người gọi không có quyền truy cập.

### 4. Luồng sự kiện chính (Basic Flow)
| Bước | Hành động của Hành khách | Phản hồi của Hệ thống |
|---|---|---|
| 1 | Ứng dụng khách gửi yêu cầu lấy vị trí tài xế: `GET /api/v1/rides/{rideId}/driver-location` (định kỳ mỗi 5s ở Version 1, hoặc nhận đẩy qua STOMP `/topic/rides.{rideId}.location` ở Version 3). | |
| 2 | | Hệ thống kiểm tra quyền truy cập: Caller ID phải trùng với `passenger_id` hoặc `driver_id` của chuyến. |
| 3 | | Hệ thống kiểm tra trạng thái chuyến: Chuyến phải ở một trong các trạng thái `ACCEPTED`, `ARRIVED`, `IN_PROGRESS`. |
| 4 | | Hệ thống truy vấn bảng `driver_profiles` lấy `lat`, `lng`, `location_updated_at` của tài xế phụ trách. |
| 5 | | Hệ thống trả về mã `200 OK` kèm JSON: <br>`{"lat": 21.0055, "lng": 105.8432, "updatedAt": "2026-11-03T02:15:30Z"}`. |
| 6 | Bản đồ trên ứng dụng khách dịch chuyển marker tài xế mượt mà tới tọa độ mới. | |

### 5. Luồng ngoại lệ (Exception Flows)
- **2a. Người dùng không thuộc chuyến xe:**
  - Trả về HTTP `403 Forbidden` (`FORBIDDEN`).
- **3a. Chuyến xe chưa có tài xế nhận (đang `SEARCHING` hoặc `DISPATCHING`):**
  - Trả về HTTP `409 Conflict`, JSON:
    `{"status": 409, "code": "INVALID_STATE_TRANSITION", "message": "Chuyến chưa có tài xế"}`.
- **3b. Chuyến xe đã hoàn thành hoặc đã bị hủy:**
  - Trả về HTTP `409 Conflict` (`INVALID_STATE_TRANSITION`).

### 6. Quy tắc nghiệp vụ & Kênh truyền tải
- **Version 1:** REST Polling qua endpoint `GET /api/v1/rides/{rideId}/driver-location` mỗi 5 giây.
- **Version 3:** WebSocket STOMP Topic `/topic/rides.{rideId}.location` (chỉ cho phép passenger và driver của chuyến subscribe tại frame SUBSCRIBE).

---

## UC-13: Hủy chuyến xe (Ride Cancellation)

### 1. Thông tin chung
- **Mã Use Case:** `UC-13`
- **Tên Use Case:** Hủy chuyến xe (Cancel Ride)
- **Tác nhân chính:** Hành khách (Passenger)
- **Tác nhân phụ:** Tài xế (Driver), Dispatch Engine (TV2), Notification Service (TV1)
- **Mục tiêu:** Cho phép hành khách hủy chuyến xe khi chưa đón xe hoặc khi chờ quá lâu.
- **Mã yêu cầu:** `FR-07`

### 2. Tiền điều kiện
- Chuyến xe đang ở một trong các trạng thái cho phép hủy: `SEARCHING`, `DISPATCHING`, hoặc `ACCEPTED`.
- Người thực hiện phải là chính hành khách đã tạo chuyến xe đó.

### 3. Hậu điều kiện
- **Thành công:** Trạng thái chuyến chuyển thành `CANCELLED`, ghi nhận `cancel_reason` và `cancelled_at = now()`. Nếu chuyến đã có tài xế nhận (`ACCEPTED`), tài xế được giải phóng và thông báo hủy được đẩy về app tài xế qua WebSocket.
- **Thất bại:** Chuyến xe giữ nguyên trạng thái; báo lỗi không được phép hủy nếu tài xế đã đến điểm đón.

### 4. Luồng sự kiện chính (Basic Flow)
| Bước | Hành động của Hành khách | Phản hồi của Hệ thống |
|---|---|---|
| 1 | Hành khách bấm "Hủy chuyến" trên màn hình chuyến xe và chọn lý do hủy (`CHANGED_MIND`, `WAIT_TOO_LONG`, `WRONG_ADDRESS`, `OTHER`). | |
| 2 | Ứng dụng gửi `POST /api/v1/rides/{rideId}/cancel` kèm body `{"reason": "CHANGED_MIND"}`. | |
| 3 | | Hệ thống mở giao dịch và khóa bản ghi chuyến xe bằng Pessimistic Write Lock. |
| 4 | | Hệ thống kiểm tra quyền sở hữu (`passenger_id == currentUserId`). |
| 5 | | Hệ thống kiểm tra trạng thái chuyến đi: <br>- Nếu `SEARCHING`: Hủy chuyến, dừng tiến trình điều phối. <br>- Nếu `DISPATCHING`: Đóng lời mời đang chờ (`PENDING -> CANCELLED`), hủy chuyến. <br>- Nếu `ACCEPTED`: Đổi trạng thái tài xế `current_ride_id = NULL`, gửi tin nhắn `RIDE_STATUS_CHANGED` (lý do `PASSENGER_CANCELLED`) tới kênh STOMP `/user/queue/ride-updates` của tài xế. |
| 6 | | Hệ thống cập nhật chuyến: <br>`status = 'CANCELLED'`, `cancel_reason = :reason`, `cancelled_at = now()`. |
| 7 | | Hệ thống trả về mã `200 OK` kèm chi tiết chuyến xe đã hủy. |
| 8 | Ứng dụng hành khách quay trở về màn hình trang chủ gọi xe. | |

### 5. Luồng ngoại lệ (Exception Flows)
- **5a. Tài xế đã tới điểm đón (`ARRIVED`) hoặc chuyến đã bắt đầu (`IN_PROGRESS`):**
  - Hệ thống từ chối quyền tự hủy của khách để bảo vệ quyền lợi tài xế.
  - Trả về mã lỗi HTTP `409 Conflict`, JSON:
    `{"status": 409, "code": "INVALID_STATE_TRANSITION", "message": "Không thể hủy khi tài xế đã tới điểm đón"}`.
- **5b. Chuyến xe đã kết thúc hoặc đã hủy từ trước:**
  - Trả về HTTP `409 Conflict` (`INVALID_STATE_TRANSITION`).
- **4a. Người gọi không phải chủ sở hữu chuyến xe:**
  - Trả về HTTP `403 Forbidden` (`FORBIDDEN`).

### 6. Quy tắc nghiệp vụ & Trạng thái (FSM)
- State Machine chuyển đổi hợp lệ:
  - `SEARCHING` $\xrightarrow{\text{CANCEL}}$ `CANCELLED`
  - `DISPATCHING` $\xrightarrow{\text{CANCEL}}$ `CANCELLED`
  - `ACCEPTED` $\xrightarrow{\text{CANCEL}}$ `CANCELLED`
- Các trạng thái cấm hủy: `ARRIVED`, `IN_PROGRESS`, `COMPLETED`, `CANCELLED`.
- Danh mục lý do hủy chuẩn: `CHANGED_MIND`, `WAIT_TOO_LONG`, `WRONG_ADDRESS`, `OTHER`.

---

## Ma trận truy vết yêu cầu (Traceability Matrix)

| Yêu cầu | Tên yêu cầu | Use Case | Lớp Code / Thành phần | Test Case kiểm thử |
|---|---|---|---|---|
| **FR-04** | Tính cước ước tính theo khoảng cách | UC-10 | `FareCalculator`, `PricingProperties` | `FareCalculatorTest.calculateFare_car4_standard_matchesPostman` |
| **FR-28** | Tính giá cước cao điểm (Surge Multiplier) | UC-10 | `FareCalculator.calculateSurgeMultiplier`, `RideService.currentSurgeMultiplier` | `FareCalculatorTest.calculateSurgeMultiplier_scenarios`, `RideServiceTest.estimate_highDemand_appliesSurge` |
| **FR-05** | Tạo chuyến xe và tìm xe | UC-11 | `RideController`, `RideService` | `RideApiIT`, `RideServiceTest.createRide_ok_persistsSearchingAndStartsDispatch` |
| **FR-29** | Tối đa 1 chuyến đang hoạt động / hành khách | UC-11 | `ux_rides_active_passenger`, `RideService` | `RideServiceTest.createRide_activeExists_throws409` |
| **FR-09** | Trạng thái Sẵn sàng & cập nhật vị trí GPS | UC-08, UC-09 | `LocationController`, `LocationService`, `DriverAvailabilityService` | `LocationControllerTest`, `DriverAvailabilityServiceTest`, `DriverAvailabilityIT` |
| **FR-03** | Xem chi tiết và lịch sử chuyến đi | UC-12 | `RideController.getRide`, `RideService.getHistory` | `RideServiceTest.getRide_owner_ok`, `RideServiceTest.getHistory_returnsPassengerPageWithDriver`, `RideHistoryIT` |
| **FR-06** | Theo dõi vị trí tài xế theo thời gian thực | UC-12 | `RideService.getDriverLocation`, `DriverLocationResponse`, `GeoUtils` | `DriverLocationTest.acceptedRide_withFreshLocation_isNotStale`, `DriverLocationTest.oldLocation_isStale` |
| **FR-07** | Hủy chuyến xe (khi chưa tới điểm đón) | UC-13 | `RideService.cancelRide`, `RideStateMachine` | `RideCancelTest.cancel_beforeArrive_ok` |
| **NFR-01** | Độ trễ cập nhật GPS < 2 giây | UC-09, UC-12 | `GeoUtils`, `RideService.getDriverLocation`, Kênh STOMP WebSocket | `DriverLocationTest`, `WebSocketLocationBenchmark` |
| **NFR-08** | Giới hạn tần suất GPS (30 req/phút) | UC-09 | `LocationRateLimitFilter`, `LocationRateLimiter` | `LocationRateLimiterTest.firstThirtyRequestsAllowed_thirtyFirstRejected`, `LocationRateLimitIT.thirtyFirstLocationUpdateInOneMinute_returns429WithRetryAfter` |
