# Hợp đồng WebSocket (STOMP) – Brag App

Bản chốt: 1/11/2026. Sau ngày này, mọi thay đổi phải báo cả Backend và Flutter (rủi ro R5).
REST đi kèm: `docs/contracts/postman/Brag.postman_collection.json`.

Chủ sở hữu: TV3 dựng hạ tầng WebSocket. TV2 sở hữu kênh lời mời cuốc. TV3 sở hữu kênh vị trí. TV1 sở hữu kênh thông báo. TV5 viết client Flutter.

## 1. Kết nối

| Mục | Giá trị |
|---|---|
| URL | `ws://<host>:8080/ws` (WebSocket thuần, **không** SockJS) |
| Client Flutter | gói `stomp_dart_client` |
| Xác thực | header `Authorization: Bearer <accessToken>` trong frame **CONNECT** |
| Heartbeat | 10000 ms hai chiều (`heart-beat: 10000,10000`) |
| Tiền tố gửi từ client | `/app` |
| Broker | Simple broker in-memory, tiền tố `/topic` và `/queue` |
| Tiền tố đích theo người dùng | `/user` (Spring tự định tuyến tới phiên của đúng user) |

Phía Spring:

- `ChannelInterceptor` đọc JWT ở frame CONNECT và gán `Principal` có `name` = userId. Token sai thì từ chối CONNECT.
- Server gửi tới một người dùng bằng `convertAndSendToUser(userId, "/queue/ride-offers", msg)`.
- Kênh `/topic/rides.{rideId}.location` có kiểm tra ở frame SUBSCRIBE: chỉ hành khách và tài xế của chuyến được subscribe.

```java
// gợi ý cấu hình, TV3
registry.addEndpoint("/ws").setAllowedOriginPatterns("*");
config.enableSimpleBroker("/topic", "/queue").setHeartbeatValue(new long[]{10000, 10000}).setTaskScheduler(scheduler);
config.setApplicationDestinationPrefixes("/app");
config.setUserDestinationPrefix("/user");
```

## 2. Phong bì tin nhắn (mọi kênh)

Mọi tin nhắn server gửi có cùng một lớp vỏ. Client đọc `type` để quyết định xử lý.

```json
{
  "type": "RIDE_OFFER",
  "version": 1,
  "id": "6f1c2a9e-1d2b-4b8e-9a51-3c0f7d1e2a10",
  "sentAt": "2026-11-03T02:15:02Z",
  "payload": { }
}
```

| Trường | Ý nghĩa |
|---|---|
| `type` | Loại tin nhắn, xem bảng mục 3 |
| `version` | Phiên bản format của `type` đó. Đổi cấu trúc payload thì tăng số này |
| `id` | UUID của tin nhắn. Client bỏ qua tin trùng `id` (có thể nhận lại sau khi kết nối lại) |
| `sentAt` | Thời điểm server gửi, ISO-8601 UTC |
| `payload` | Nội dung, dạng JSON giống REST (camelCase, tiền VND, tọa độ lat/lng) |

**Quy tắc vàng:** WebSocket chỉ để báo nhanh. Nguồn sự thật luôn là REST. Khi kết nối lại, client gọi:

- `GET /api/v1/rides/current`
- `GET /api/v1/drivers/me/offers/current` (nếu là tài xế)
- `GET /api/v1/notifications/unread-count`

Sau đó mới tin vào tin nhắn mới (rủi ro R7).

## 3. Danh sách kênh

| # | Đích (destination) | Chiều | Ai subscribe hoặc gửi | type | Version | Chủ | Yêu cầu |
|---|---|---|---|---|---|---|---|
| 1 | `/user/queue/ride-offers` | server → client | Tài xế | `RIDE_OFFER`, `OFFER_CLOSED` | 1 | TV2 | FR-10, FR-17 |
| 2 | `/user/queue/ride-updates` | server → client | Hành khách và tài xế của chuyến | `RIDE_STATUS_CHANGED` | 1 | TV2 (phát), TV3 | FR-05 đến FR-07, FR-12 |
| 3 | `/user/queue/notifications` | server → client | Mọi người dùng | `NOTIFICATION_CREATED` | 2 | TV1 | FR-30 |
| 4 | `/user/queue/errors` | server → client | Mọi người dùng | `ERROR` | 1 | TV3 | |
| 5 | `/topic/rides.{rideId}.location` | server → client | Hành khách của chuyến | `DRIVER_LOCATION` | 3 | TV3 | FR-06 nâng cấp, NFR-01 |
| 6 | `/app/driver.location` | client → server | Tài xế | (payload thuần, không vỏ) | 3 | TV3 | FR-09 nâng cấp |

Cột "Version" cho biết kênh được làm ở version nào của sản phẩm. Ở version 1, vị trí tài xế đi bằng REST: tài xế `PUT /drivers/me/location`, hành khách `GET /rides/{id}/driver-location` mỗi 5 giây. Kênh 5 và 6 để dành cho version 3.

Client subscribe ngay sau khi CONNECT thành công:

- **Tài xế:** kênh 1, 2, 3, 4
- **Hành khách:** kênh 2, 3, 4, và kênh 5 khi có chuyến ACCEPTED (version 3)
- **Admin:** kênh 3, 4

## 4. Payload từng loại tin nhắn

### 4.1 `RIDE_OFFER`, kênh 1

Server mời một tài xế nhận cuốc (Cascade Dispatch, bước 4). Đồng hồ đếm ngược trên app tính từ `expiresAt` của server, không tự đếm 15 giây. Tài xế trả lời bằng REST `POST /api/v1/rides/{rideId}/accept` hoặc `/reject`.

```json
{
  "type": "RIDE_OFFER",
  "version": 1,
  "id": "6f1c2a9e-1d2b-4b8e-9a51-3c0f7d1e2a10",
  "sentAt": "2026-11-03T02:15:02Z",
  "payload": {
    "offerId": 9001,
    "rideId": 101,
    "pickup":  { "lat": 21.005, "lng": 105.843, "address": "Cổng Parabol, Đại học Bách khoa Hà Nội" },
    "dropoff": { "lat": 21.0288, "lng": 105.8522, "address": "Hồ Hoàn Kiếm" },
    "pickupDistanceKm": 0.06,
    "tripDistanceKm": 2.81,
    "fare": 38000,
    "surgeMultiplier": 1.0,
    "currency": "VND",
    "passenger": { "fullName": "Nguyễn Văn Khách" },
    "offeredAt": "2026-11-03T02:15:02Z",
    "expiresAt": "2026-11-03T02:15:17Z",
    "ttlSeconds": 15
  }
}
```

### 4.2 `OFFER_CLOSED`, kênh 1

Lời mời không còn hiệu lực. App đóng hộp thoại lời mời có `offerId` tương ứng.

```json
{
  "type": "OFFER_CLOSED",
  "version": 1,
  "id": "0b7e4f3c-9a0d-4e1f-8b2a-5c6d7e8f9a01",
  "sentAt": "2026-11-03T02:15:17Z",
  "payload": {
    "offerId": 9001,
    "rideId": 101,
    "reason": "TIMEOUT"
  }
}
```

`reason` có các giá trị:

- `TIMEOUT`: hết 15 giây
- `RIDE_CANCELLED`: khách hủy
- `ACCEPTED`: tài xế đã nhận thành công, gửi kèm để app đóng hộp thoại ở mọi thiết bị
- `REJECTED`: tài xế đã từ chối

### 4.3 `RIDE_STATUS_CHANGED`, kênh 2

Gửi cho cả hành khách và tài xế (nếu có) mỗi khi chuyến đổi trạng thái, kể cả khi đổi bậc bán kính. `ride` có đúng format của `GET /api/v1/rides/{id}`, nên app thay luôn object đang hiển thị mà không cần gọi lại REST.

```json
{
  "type": "RIDE_STATUS_CHANGED",
  "version": 1,
  "id": "2c9d1e8f-7a6b-4c5d-9e0f-1a2b3c4d5e6f",
  "sentAt": "2026-11-03T02:15:09Z",
  "payload": {
    "rideId": 101,
    "previousStatus": "DISPATCHING",
    "status": "ACCEPTED",
    "reason": null,
    "ride": {
      "id": 101,
      "status": "ACCEPTED",
      "passenger": { "id": 2, "fullName": "Nguyễn Văn Khách", "phone": "0900000002" },
      "driver": { "id": 5, "fullName": "Phạm Tài Một", "phone": "0910000001", "vehiclePlate": "29A-111.11", "vehicleType": "CAR_4" },
      "pickup":  { "lat": 21.005, "lng": 105.843, "address": "Cổng Parabol, Đại học Bách khoa Hà Nội" },
      "dropoff": { "lat": 21.0288, "lng": 105.8522, "address": "Hồ Hoàn Kiếm" },
      "distanceKm": 2.81, "surgeMultiplier": 1.0, "fare": 38000, "currency": "VND",
      "searchRadiusKm": 3,
      "createdAt": "2026-11-03T02:15:00Z", "acceptedAt": "2026-11-03T02:15:09Z",
      "arrivedAt": null, "startedAt": null, "completedAt": null, "cancelledAt": null, "cancelReason": null
    }
  }
}
```

Các trường hợp phát tin:

| Từ → Đến | `reason` | Gửi cho |
|---|---|---|
| SEARCHING → DISPATCHING | `null` | Hành khách |
| DISPATCHING → DISPATCHING (mở rộng bán kính) | `RADIUS_EXPANDED`, `ride.searchRadiusKm` = 5 hoặc 7 | Hành khách |
| DISPATCHING → ACCEPTED | `null` | Hành khách, tài xế |
| ACCEPTED → ARRIVED → IN_PROGRESS → COMPLETED | `null` | Hành khách, tài xế |
| SEARCHING hoặc DISPATCHING → CANCELLED | `NO_DRIVER` hoặc `PASSENGER_CANCELLED` | Hành khách |
| ACCEPTED → CANCELLED | `PASSENGER_CANCELLED` | Hành khách, tài xế |

Lần mời lại cùng bán kính sau khi tài xế từ chối hoặc hết giờ **không** phát `RIDE_STATUS_CHANGED`, vì hành khách không cần biết.

### 4.4 `NOTIFICATION_CREATED`, kênh 3 (version 2)

Payload có đúng format một phần tử của `GET /api/v1/notifications`. App thêm vào đầu danh sách và tăng số chưa đọc lên 1.

```json
{
  "type": "NOTIFICATION_CREATED",
  "version": 1,
  "id": "9e8d7c6b-5a49-4382-9170-6f5e4d3c2b1a",
  "sentAt": "2026-11-03T02:20:00Z",
  "payload": {
    "id": 55,
    "type": "CARPOOL_BOOKING_CONFIRMED",
    "title": "Đặt chỗ thành công",
    "body": "Bạn đã đặt 2 chỗ chuyến Đại học Bách khoa Hà Nội → Sân bay Nội Bài lúc 06:00 21/11.",
    "refType": "CARPOOL_BOOKING",
    "refId": 7,
    "read": false,
    "createdAt": "2026-11-03T02:20:00Z"
  }
}
```

### 4.5 `ERROR`, kênh 4

Lỗi khi xử lý tin nhắn client gửi lên (kênh 6), hoặc khi SUBSCRIBE vào kênh không được phép.

```json
{
  "type": "ERROR",
  "version": 1,
  "id": "1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d",
  "sentAt": "2026-11-03T02:15:00Z",
  "payload": { "code": "FORBIDDEN", "message": "Bạn không thuộc chuyến này", "destination": "/topic/rides.101.location" }
}
```

`code` dùng chung bảng mã lỗi của REST (xem mô tả Postman Collection).

### 4.6 `DRIVER_LOCATION`, kênh 5 (version 3)

Server phát lại vị trí mỗi khi tài xế của chuyến gửi lên kênh 6. Chỉ phát khi chuyến ở ACCEPTED, ARRIVED hoặc IN_PROGRESS.

```json
{
  "type": "DRIVER_LOCATION",
  "version": 1,
  "id": "5f4e3d2c-1b0a-4987-a6b5-c4d3e2f1a0b9",
  "sentAt": "2026-11-03T02:17:31Z",
  "payload": { "rideId": 101, "driverId": 5, "lat": 21.0123, "lng": 105.8456, "heading": 35, "updatedAt": "2026-11-03T02:17:31Z" }
}
```

### 4.7 Gửi vị trí, kênh 6 `/app/driver.location` (version 3)

Client → server, **không** bọc phong bì. Gửi mỗi 3 giây khi bật Sẵn sàng. Giới hạn tần suất giống REST (NFR-08).

```json
{ "lat": 21.0123, "lng": 105.8456, "heading": 35 }
```

## 5. Kịch bản mẫu: đặt xe đến khi tài xế nhận

```text
Hành khách                     Server                              Tài xế taixe1
    | POST /rides  ------------->| tạo ride SEARCHING                    |
    |<-- 201 ride SEARCHING -----|                                      |
    |<-- RIDE_STATUS_CHANGED ----| SEARCHING → DISPATCHING              |
    |                            |-- RIDE_OFFER (expiresAt +15s) ------>|
    |                            |<----- POST /rides/101/accept --------|
    |                            | khóa ride, kiểm tra, ACCEPTED        |
    |                            |------- 200 ride ACCEPTED ----------->|
    |                            |-- OFFER_CLOSED (ACCEPTED) ---------->|
    |<-- RIDE_STATUS_CHANGED ----|-- RIDE_STATUS_CHANGED ------------->|
    |   (ACCEPTED, kèm driver)   |                                      |
```

Nếu tài xế không trả lời: sau 15 giây server ghi TIMEOUT, gửi `OFFER_CLOSED (TIMEOUT)` cho tài xế đó, rồi gửi `RIDE_OFFER` mới cho ứng viên kế tiếp.

## 6. Kiểm thử kênh STOMP

- Backend: integration test dùng `WebSocketStompClient` của Spring. Client kết nối với JWT của taixe1, subscribe `/user/queue/ride-offers`, rồi tạo chuyến bằng REST. Chờ tối đa 2 giây để nhận `RIDE_OFFER` có `rideId` đúng.
- Test âm: kết nối không có token phải bị từ chối. Subscribe `/topic/rides.{id}.location` của chuyến người khác phải nhận `ERROR` với code `FORBIDDEN`.
- Test tay: Postman có tab WebSocket nhưng không hỗ trợ STOMP sẵn. Hãy dùng trang test STOMP đơn giản (ví dụ một file HTML với `@stomp/stompjs`), hoặc chạy app Flutter trên 2 emulator.
