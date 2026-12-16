# k6 baseline – ride API

First baseline for the version 1 ride API (TV3, week 5). The script calls
`POST /api/v1/rides/estimate` only, so the database is not modified and the
surge counters stay stable during the run.

## Prerequisites

- PostgreSQL and the application running on `http://localhost:8080`.
- Seed data loaded (the script logs in as `khach1@brag.local` / `Brag@123`).
- k6 installed (or use the Docker image).

```bash
docker compose up -d db
./gradlew bootRun
# In another terminal, after the application has started:
docker compose --profile seed run --rm seed
```

## Run

```bash
k6 run loadtest/k6/ride-api.js
```

Override the target or credentials:

```bash
BASE_URL=http://localhost:8080 \
PASSENGER_EMAIL=khach1@brag.local \
PASSENGER_PASSWORD='Brag@123' \
k6 run loadtest/k6/ride-api.js
```

Docker alternative (Linux, shares the host network):

```bash
docker run --rm -i --network host grafana/k6 run - < loadtest/k6/ride-api.js
```

## Thresholds

| Metric | Threshold |
|---|---|
| `http_req_failed` | `< 1%` |
| `http_req_duration` p95 | `< 500 ms` |

Record the result in [week-5-load-test-report.md](../../docs/ride/week-5-load-test-report.md).
This is a baseline, not a capacity test; run it again in week 8 after the
rate limiter and notification work land.
