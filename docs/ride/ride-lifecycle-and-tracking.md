# Ride Lifecycle & Driver Location Tracking

TV3 – Week 4. Scope: FR-06, FR-09, NFR-01. Contract: Postman folder 05 and UC-12.

## 1. Endpoints

| Endpoint | Role | Success | Notes |
|---|---|---|---|
| `POST /api/v1/rides/{id}/arrive` | DRIVER | 200 | `ACCEPTED` → `ARRIVED` |
| `POST /api/v1/rides/{id}/start` | DRIVER | 200 | `ARRIVED` → `IN_PROGRESS` |
| `POST /api/v1/rides/{id}/complete` | DRIVER | 200 | `IN_PROGRESS` → `COMPLETED`, releases driver |
| `GET /api/v1/rides/{id}/driver-location` | PASSENGER, DRIVER, ADMIN | 200 | Polled every 5 seconds in version 1 |

All transitions return the shared `RideResponse`. `driver-location` returns
`DriverLocationResponse`:

```json
{
  "rideId": 101,
  "driverId": 5,
  "lat": 21.0055,
  "lng": 105.8432,
  "updatedAt": "2026-11-03T02:15:00Z",
  "stale": false
}
```

## 2. State machine

```text
ACCEPTED --ARRIVE--> ARRIVED --START--> IN_PROGRESS --COMPLETE--> COMPLETED
```

- The ride row is locked with `PESSIMISTIC_WRITE` before every transition.
- Only the assigned driver may transition the ride; otherwise `403 FORBIDDEN`.
- `RideStateMachine` rejects invalid transitions with
  `409 INVALID_STATE_TRANSITION`.
- `COMPLETE` also clears `driver_profiles.current_ride_id` so the driver becomes
  available again.

## 3. Driver location

- Allowed ride statuses: `ACCEPTED`, `ARRIVED`, `IN_PROGRESS`.
- No assigned driver → `409 INVALID_STATE_TRANSITION` with
  `"Chuyến chưa có tài xế"`.
- Ride already finished or not started → `409 INVALID_STATE_TRANSITION`.
- `stale = true` when `location_updated_at` is null or older than 30 seconds,
  matching the Postman contract.
- Access is limited to the ride passenger, the ride driver and Admin.

## 4. Tests

| Test | Coverage |
|---|---|
| `RideLifecycleTest` | Arrive/start/complete, timestamps, driver release, wrong driver, invalid state |
| `DriverLocationTest` | Fresh/stale/missing location, no driver, finished ride, ownership, Admin |
| `RideLifecycleControllerTest` | 200/403/401 and driver-location response |
| `RideLifecycleIT` | Full driver lifecycle and location against PostgreSQL |
