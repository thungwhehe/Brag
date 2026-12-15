# Final Load Report – Version 1 Ride API

Week 8 final k6 run after all TV3 features (surge, lifecycle, cancellation,
history, availability and rate limiting). Same machine and scenario as the
week-5 baseline so the numbers are comparable.

## Run metadata

| Field | Value |
|---|---|
| Date | 2026-12-13 |
| Commit | `fdd2ff7` (gap-fill branch, all TV3 features) |
| Machine | Intel Core i7-1185G7, 8 vCPU, 15 GiB RAM, Fedora 44 (kernel 6.19) |
| Scenario | ramping VUs 1 → 10 → 20 → 0, 2 minutes |
| Endpoint | `POST /api/v1/rides/estimate` |
| Script | `loadtest/k6/ride-api.js` |
| Seed data | `db/seed/seed_dev.sql` |
| Regression | `./gradlew test integrationTest` green on the same commit |

## Results

| Metric | Week 8 | Week 5 baseline | Threshold |
|---|---|---|---|
| Throughput (req/s) | 11.04 | 11.02 | – |
| p50 latency | 7.40 ms | 6.84 ms | – |
| p90 latency | 13.43 ms | 12.28 ms | – |
| p95 latency | 15.91 ms | 15.92 ms | < 500 ms |
| Max latency | 162.15 ms | 293.39 ms | – |
| Error rate | 0.00% (0/1332) | 0.00% (0/1332) | < 1% |
| Max VUs | 20 | 20 | – |
| Checks | 100% (5324/5324) | 100% (5324/5324) | – |

## Observations

- p95 is unchanged (15.91 ms vs 15.92 ms) after adding surge, lifecycle,
  history, availability and the location rate limiter. The estimate endpoint
  is unaffected by the location filter.
- Max latency dropped from 293 ms to 162 ms; no request failed or timed out.
- Throughput stays at ~11 req/s because each iteration sleeps 1 second. This
  remains an endpoint-health baseline, not a capacity limit.
- Seed drivers are offline, so surge is 1.0 and the scenario measures the
  estimate path (Haversine + fare + 2 count queries).
- All thresholds passed with a wide margin.

## Conclusion

The version 1 read path meets the NFR target (p95 < 500 ms) with 0% errors at
20 VUs. For a real capacity test, switch to `constant-arrival-rate` and raise
the arrival rate until p95 crosses the threshold.
