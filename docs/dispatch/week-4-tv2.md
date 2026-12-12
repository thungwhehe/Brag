# Tuần 4 — Dispatch (TV2)

Phạm vi: đọc lời mời hiện tại sau khi reconnect, nhận/từ chối lời mời điều phối, chống nhận trùng, timeout và kiểm thử. Bám theo Collection đã chốt: `GET /api/v1/drivers/me/offers/current`, `POST /api/v1/rides/{rideId}/accept` và `POST /api/v1/rides/{rideId}/reject`.

## Luồng nhận cuốc

```mermaid
sequenceDiagram
    actor Driver as Tài xế
    participant API as DispatchController
    participant Service as DispatchService (transaction)
    participant Ride as RideRepository
    participant Offer as RideDispatchAttemptRepository
    participant Profile as DriverProfileRepository
    participant Cascade as CascadeDispatchService

    Driver->>API: POST /api/v1/rides/{id}/accept
    API->>Service: acceptRide(driverId, rideId)
    Service->>Ride: findByIdForUpdate (PESSIMISTIC_WRITE)
    Ride-->>Service: Ride đã khóa
    Service->>Offer: findForUpdate(rideId, driverId, PENDING)
    Offer-->>Service: Lời mời đang chờ
    Service->>Service: Kiểm tra trạng thái và expiresAt
    Service->>Profile: findByIdForUpdate(driverId)
    Profile-->>Service: Hồ sơ đã khóa
    Service->>Service: Gán driver, ACCEPTED, currentRideId; đánh dấu offer ACCEPTED
    Service-->>API: RideResponse (200)
    Service-->>Cascade: Sau commit: hủy timer, dừng dispatch
```

## Luồng từ chối và timeout

```mermaid
sequenceDiagram
    actor Driver as Tài xế
    participant API as DispatchController
    participant Service as DispatchService (transaction)
    participant Ride as RideRepository
    participant Offer as RideDispatchAttemptRepository
    participant Cascade as CascadeDispatchService

    Driver->>API: POST /api/v1/rides/{id}/reject
    API->>Service: rejectRide(driverId, rideId)
    Service->>Ride: findByIdForUpdate (PESSIMISTIC_WRITE)
    Service->>Offer: findForUpdate(rideId, driverId, PENDING)
    Service->>Service: Kiểm tra expiresAt; đánh dấu REJECTED
    Service-->>API: 204 No Content
    Service-->>Cascade: Sau commit: hủy timer hiện tại, mời ứng viên kế tiếp

    Note over Cascade,Offer: Timeout nền khóa chuyến và offer, ghi TIMEOUT trước khi chuyển ứng viên.
```

## Mô hình lớp liên quan

```mermaid
classDiagram
    class DispatchController {
      +accept(currentUser, rideId) RideResponse
      +reject(currentUser, rideId) 204
    }
    class CurrentOfferController {
      +current(currentUser) CurrentOfferResponse or 204
    }
    class DispatchService {
      +acceptRide(driverId, rideId) RideResponse
      +rejectRide(driverId, rideId) void
    }
    class RideRepository {
      +findByIdForUpdate(id) Optional~Ride~
    }
    class RideDispatchAttemptRepository {
      +findForUpdate(rideId, driverId, result) Optional~Attempt~
    }
    class DispatchPersistenceService {
      +createOffer(...) Optional~Attempt~
      +expireOffer(...) boolean
      +cancelPendingOffers(rideId) void
    }
    class DispatchOfferQueryRepository {
      +findCurrentForDriver(driverId, now) Optional~CurrentOfferResponse~
    }
    class CascadeDispatchService {
      +startDispatch(rideId, pickupLat, pickupLng) void
      +handleDriverAcceptance(rideId, driverId) void
      +handleDriverRejectionOrTimeout(rideId, driverId) void
    }
    class RideDispatchAttempt {
      +rideId Long
      +driverId Long
      +expiresAt Instant
      +result DispatchAttemptResult
    }
    CurrentOfferController --> DispatchService
    DispatchService --> DispatchOfferQueryRepository
    DispatchController --> DispatchService
    DispatchService --> RideRepository
    DispatchService --> RideDispatchAttemptRepository
    DispatchService --> CascadeDispatchService
    CascadeDispatchService --> DispatchPersistenceService
    DispatchPersistenceService --> RideRepository
    DispatchPersistenceService --> RideDispatchAttemptRepository
    RideDispatchAttemptRepository --> RideDispatchAttempt
```

## Quy tắc dữ liệu và API

- Lời mời được ghi vào bảng đã chốt `ride_dispatch_attempts` với `PENDING`, `ACCEPTED`, `REJECTED`, `TIMEOUT` hoặc `CANCELLED`, cùng `expires_at`; không tạo bảng mới.
- Mỗi chuyến chỉ có một lời mời `PENDING` tại một thời điểm (unique index hiện hữu). Vì vậy kiểm thử 10 tài xế cạnh tranh dùng một lời mời hợp lệ; chín tài xế không được mời phải nhận `409 OFFER_NOT_ACTIVE`. Kiểm thử bổ sung gửi 10 yêu cầu đồng thời từ tài xế đã được mời để chứng minh chỉ một transaction commit.
- `GET /api/v1/drivers/me/offers/current` chỉ trả lời lời mời của tài xế đang đăng nhập khi `result = PENDING` và `expires_at > now`; nếu không có lời mời hợp lệ, trả `204`. Response REST và payload `RIDE_OFFER` dùng chung cấu trúc cùng `expiresAt` và `ttlSeconds` từ server.
- Nhận thành công khóa hàng `rides` và `driver_profiles`, cập nhật `rides.driver_id/status/accepted_at`, `driver_profiles.current_ride_id`, và kết quả lời mời trong cùng transaction.
- Từ chối hoặc timeout đánh dấu lời mời trong DB trước; Cascade chỉ mời người tiếp theo sau khi transaction commit. Nhận thành công cũng hủy `ScheduledFuture` sau commit.
- Mã HTTP theo Collection: đọc offer `200` hoặc `204`, accept thành công `200`, reject thành công `204`, chuyến không tồn tại `404 NOT_FOUND`, thiếu/hết hạn/không thuộc tài xế `409 OFFER_NOT_ACTIVE`; phân quyền sai `403 FORBIDDEN`.

## Kiểm thử và DoD

- `RideStateMachine.next(...)`: mọi cặp trạng thái/hành động hợp lệ và không hợp lệ được kiểm thử.
- `DispatchService.acceptRide(...)`: bao gồm chuyến không tồn tại/không DISPATCHING, thiếu hoặc hết hạn lời mời, hồ sơ thiếu/chưa duyệt/tài khoản khóa, tài xế đang bận, nhận thành công và tranh chấp đồng thời.
- Mã test truy vết: `TC-DIS-01` nhận lời mời hợp lệ (FR-11); `TC-DIS-02` hết hạn/không thuộc tài xế (FR-11); `TC-DIS-03` 10 luồng tranh chấp (NFR-02); `TC-DIS-04` từ chối và mời người kế tiếp (FR-17); `TC-DIS-05` tài xế bị khóa/chưa duyệt hoặc đang bận (FR-11).
- `RideAcceptConcurrencyIT` dùng PostgreSQL Testcontainers, 10 worker thread, `CountDownLatch` và Spring bean đã inject để mỗi lời gọi chạy qua transaction proxy.
- Postman Collection có request/response mẫu cho current offer (200, 204, 403), accept (200, 403, 404, 409) và reject (204, 403, 404, 409). 401/403 cũng được rà trong `RoleMatrixIT`.
- Chạy trên Windows: `gradlew.bat test integrationTest jacocoTestReport`. Xem HTML JaCoCo tại `build/reports/jacoco/test/html/index.html`; mục tiêu branch coverage 100% cho hai hàm lõi nêu trên.
- Việc chỉ được bàn giao khi code, test, Postman, tài liệu và review đã hoàn tất. Giữ MR nhỏ theo quy ước nhóm; tách MR khi phần test độc lập và vẫn review được riêng.
