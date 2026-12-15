# Demo Script – Ride Flow (TV3)

## 1. Preconditions

- PostgreSQL running and `db/seed/seed_dev.sql` loaded.
- Backend on `http://localhost:8080`.
- Two emulators or Postman tabs: passenger `khach1@brag.local`, driver
  `taixe1@brag.local` (password `Brag@123`).
- Driver approved and online.
- Backup video open in a second tab.
- If WebSocket fails, the same flow can be shown with REST polling.

## 2. Happy path: estimate → create → accept → complete

| # | Actor | Action | Expected |
|---|---|---|---|
| 1 | Passenger | Login, choose pickup/dropoff, open estimate | `distanceKm = 2.81`, `surgeMultiplier`, `estimatedFare` |
| 2 | Passenger | Press "Đặt xe" | `201`, ride `SEARCHING`, fare locked |
| 3 | Backend | Cascade Dispatch | `RIDE_STATUS_CHANGED` to `DISPATCHING` |
| 4 | Driver | Goes online and sends location | `PATCH /drivers/me/availability`, `PUT /drivers/me/location` |
| 5 | Driver | Receives `RIDE_OFFER` | Offer dialog with server countdown |
| 6 | Driver | Accepts | `200`, ride `ACCEPTED`, `OFFER_CLOSED(ACCEPTED)` |
| 7 | Driver | Arrive | `200`, ride `ARRIVED` |
| 8 | Driver | Start | `200`, ride `IN_PROGRESS` |
| 9 | Passenger | Watches driver marker | `GET /rides/{id}/driver-location` every 5 seconds |
| 10 | Driver | Complete | `200`, ride `COMPLETED`, driver released |
| 11 | Passenger | Opens history | Completed ride in `GET /rides/history` |

Talking points:

- Fare and surge are locked at creation; the estimate is only a reference.
- The ride row is locked during accept and cancel; only one driver can win.
- Completion clears `driver_profiles.current_ride_id`.

## 3. Cancellation path

| # | Actor | Action | Expected |
|---|---|---|---|
| 1 | Passenger | Create a ride | `201 SEARCHING` |
| 2 | Passenger | Cancel with `CHANGED_MIND` | `200 CANCELLED`, `cancelReason`, `cancelledAt` |
| 3 | Driver | Already holding an offer | `OFFER_CLOSED` / status update |
| 4 | Passenger | Try cancel again | `409 INVALID_STATE_TRANSITION` |

Talking points:

- `PESSIMISTIC_WRITE` prevents two cancels from racing.
- `CANCELLED` frees the passenger for a new ride (FR-29 index is partial).

## 4. Driver availability and rate limit

| # | Actor | Action | Expected |
|---|---|---|---|
| 1 | Driver | Toggle off while having an active ride | `409 USER_HAS_ACTIVE_RIDE` |
| 2 | Driver | Toggle on before approval | `409 DRIVER_NOT_APPROVED` |
| 3 | Any driver | Send 31 location updates in a minute | 30× `204`, 31st `429 RATE_LIMITED` with `Retry-After: 2` |

Talking points:

- Availability is required for Dispatch; an offline driver is never a candidate.
- The rate limit is per driver, Bucket4j greedy refill, and runs after security.

## 5. Fallbacks

- **WebSocket fails:** switch the passenger to polling
  `GET /rides/current` and `GET /rides/{id}/driver-location`; the status flow
  still works over REST.
- **Second emulator fails:** use Postman with the driver token from the
  collection (folder 04/05).
- **Backend fails:** play the backup video and continue with the architecture
  and test evidence.

## 6. Speaker split

- TV3: backend flow, pricing, locking, rate limit.
- TV5: emulator screens and UI behaviour.
- TV2: dispatch details if a question goes deeper into candidate scoring.
