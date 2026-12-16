# Ride module (TV3)

Owner: TV3. This directory documents the ride booking, pricing and
cancellation APIs. Code lives in `src/main/java/com/example/Brag/ride`.

## Documents

| Document | Scope |
|---|---|
| [week-3-tv3.md](./week-3-tv3.md) | Week 3: fare estimation, ride creation, FR-29, ride detail and current ride |
| [ride-lifecycle-and-tracking.md](./ride-lifecycle-and-tracking.md) | Week 4: driver lifecycle transitions and driver location polling |
| [surge-pricing.md](./surge-pricing.md) | Week 5: demand/supply surge pricing (FR-28) |
| [week-5-load-test-report.md](./week-5-load-test-report.md) | Week 5: first k6 baseline for the ride API |
| [final-load-report.md](./final-load-report.md) | Week 8: final k6 run after all TV3 features |
| [location-rate-limiting.md](./location-rate-limiting.md) | Week 6: driver location rate limiting (NFR-08) |
| [availability-and-ride-history.md](./availability-and-ride-history.md) | Gap-fill: driver online toggle (UC-08) and passenger ride history (FR-03) |
| [test-cases.md](./test-cases.md) | Week 6: test plan and traceability table for UC-08 to UC-13 |

## Naming conventions

- Branch: `feature/ride-<topic>`.
- MR title: `[TV3] <English capability name>`.
- REST resources use plural nouns (`/rides`); actions are verbs after the id
  (`/rides/{id}/cancel`).
- DTOs end with `Request` or `Response`; domain classes use singular nouns
  (`Ride`, `CancelReason`).
- Each domain package owns its controller, service, repository and tests.
  Changes outside `ride/` require the package owner's review.
