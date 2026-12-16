# Driver Availability & Ride History

TV3 – gap-fill before v2.0. Scope: UC-08 (FR-09) and FR-03.

## 1. Driver availability (UC-08)

`PATCH /api/v1/drivers/me/availability`

```json
{ "online": true }
```

Response:

```json
{ "online": true, "updatedAt": "2026-11-03T02:15:00Z" }
```

Rules:

| Rule | Result |
|---|---|
| Driver not approved and `online = true` | `409 DRIVER_NOT_APPROVED` |
| Driver has an active ride and `online = false` | `409 USER_HAS_ACTIVE_RIDE` |
| Other role | `403 FORBIDDEN` |
| Unknown driver profile | `404 NOT_FOUND` |

The `driver_profiles` row is locked with `PESSIMISTIC_WRITE` before the checks,
so a concurrent ride acceptance cannot slip between the active-ride check and
the update. The `updatedAt` field is the row's `updated_at`, refreshed by the
`@PreUpdate` hook.

## 2. Ride history (FR-03)

`GET /api/v1/rides/history?page=0&size=10` – PASSENGER only.

- Returns the passenger's rides, newest first (`created_at DESC`).
- Uses the shared `PageResponse`: `content`, `page`, `size`, `totalElements`,
  `totalPages`.
- `size` is clamped to 1..100; negative `page` is clamped to 0.
- Driver profiles for the page are loaded in one `findAllById` call.

```json
{
  "content": [
    {
      "id": 101,
      "status": "COMPLETED",
      "passenger": { "id": 2, "fullName": "Nguyễn Văn Khách", "phone": "0900000002" },
      "driver": {
        "id": 5, "fullName": "Phạm Tài Một", "phone": "0910000001",
        "vehiclePlate": "29A-111.11", "vehicleType": "CAR_4"
      },
      "pickup": { "lat": 21.005, "lng": 105.843, "address": "Cổng Parabol" },
      "dropoff": { "lat": 21.0288, "lng": 105.8522, "address": "Hồ Hoàn Kiếm" },
      "distanceKm": 2.81, "surgeMultiplier": 1.0, "fare": 38000, "currency": "VND",
      "searchRadiusKm": 3,
      "createdAt": "2026-11-03T02:15:00Z", "completedAt": "2026-11-03T02:34:12Z"
    }
  ],
  "page": 0, "size": 10, "totalElements": 1, "totalPages": 1
}
```

## 3. Components

| Class | Responsibility |
|---|---|
| `DriverAvailabilityService` | Lock profile, validate approval/active ride, toggle online |
| `LocationController` | `PATCH /drivers/me/availability` and `PUT /drivers/me/location` |
| `RideService.getHistory` | Pagination, batch driver profiles, map to `RideResponse` |
| `RideRepository.findByPassengerId` | Passenger history query |

## 4. Tests

| Test | Coverage |
|---|---|
| `DriverAvailabilityServiceTest` | Online/offline, unapproved, active ride, unknown driver |
| `DriverAvailabilityIT` | Real HTTP/PostgreSQL flow for all four rules |
| `RideServiceTest.getHistory_returnsPassengerPageWithDriver` | Pagination and driver mapping |
| `RideHistoryIT` | Two rides for one passenger, empty history for another |
