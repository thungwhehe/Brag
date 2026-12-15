# Defense Slides – TV3 Outline

Use 5–6 slides. Keep screenshots and numbers on the slide; details stay in the
speaker notes.

## Slide 1 – Ownership and scope

- TV3 owns Ride/Pricing and Location/WebSocket.
- Requirements: FR-03..FR-07, FR-09, FR-28, FR-29, NFR-01, NFR-07, NFR-08.
- Also co-reviews Dispatch (TV2).
- One package per service: controller, service, repository, tests.

## Slide 2 – Architecture and data flow

- Passenger: estimate → create → status updates → history.
- Dispatch: candidate scoring → STOMP offer → accept → lifecycle.
- `rides` and `driver_profiles` are the shared tables; Flyway owns the schema.
- REST is the source of truth; STOMP is only a fast notification channel.

## Slide 3 – Pricing and surge

- Haversine distance, rounded to 2 decimals.
- Fare = ceil((base + km × rate) × surge / 1000) × 1000.
- Surge from demand/supply, capped at 2.0, locked at ride creation.
- Screenshot: estimate normal vs high demand; test table r = 1, 1.1, 3, 5, supply 0.

## Slide 4 – Location, rate limit and WebSocket

- Driver location polling every 5 seconds; `stale` after 30 seconds.
- Bucket4j: 30 requests/minute/driver, 429 + `Retry-After`.
- STOMP: CONNECT authenticated with JWT, Principal = userId; channels for
  offers, ride updates, notifications and errors.
- Screenshot/terminal: 31st request returns 429.

## Slide 5 – Quality evidence

- Unit + MockMvc + PostgreSQL Testcontainers integration tests.
- Boundary tests: surge r = 1.1, rate limiter 30/31 + refill.
- k6 final: 20 VUs, p95 15.91 ms, 0% errors, max 162 ms.
- Traceability matrix links every FR to a test class.

## Slide 6 – Limitations and next steps

- Surge is global, not per area.
- Rate-limit buckets are in memory; Redis needed for multi-instance.
- WebSocket location channel is planned for version 3.
- If we had more time: constant-arrival k6 capacity test, Redis buckets,
  area-based surge.
