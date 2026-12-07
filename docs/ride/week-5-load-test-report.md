# Week 5 – First k6 Baseline

First load-test baseline for the version 1 ride API, run with
`loadtest/k6/ride-api.js`. This is a smoke/baseline run, not a capacity test.

## Run metadata

| Field | Value |
|---|---|
| Date | 2026-12-07 |
| Commit | `feature/ride-surge-pricing` (surge pricing changes) |
| Machine | Intel Core i7-1185G7, 8 vCPU, 15 GiB RAM, Fedora 44 (kernel 6.19) |
| Scenario | ramping VUs 1 → 10 → 20 → 0 |
| Duration | 2 minutes |
| Endpoint | `POST /api/v1/rides/estimate` |
| Seed data | `db/seed/seed_dev.sql` |

## Results

| Metric | Result | Threshold |
|---|---|---|
| Throughput (req/s) | 11.02 | – |
| p50 latency | 6.84 ms | – |
| p95 latency | 15.92 ms | < 500 ms |
| p99 latency | not exported | – |
| Max latency | 293.39 ms | – |
| Error rate | 0.00% (0/1332) | < 1% |
| Max VUs | 20 | – |
| Checks | 100% (5324/5324) | – |

## Observations

- All four checks passed: status 200, distance 2.81 km, positive fare and a
  surge multiplier inside 1.0–2.0.
- p95 is far below the 500 ms threshold and no request failed or timed out.
- Throughput is capped by the 1-second sleep in each iteration. This is a
  baseline for endpoint health, not a capacity test.
- Seed drivers are offline, so the surge multiplier is 1.0 during this run.
  The test measures estimate latency, not surge behaviour under load.

## Follow-up for week 8

- Re-run after the location rate limiter (NFR-08) and notification work land.
- Switch to a `constant-arrival-rate` scenario to find the real capacity limit.
- Compare p95 and error rate with this baseline.
- Keep the same machine configuration so the numbers are comparable.
