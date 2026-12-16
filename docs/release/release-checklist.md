# Release Checklist – Week 9

## 1. Merge order

Merge the TV3 MRs in this order and retarget the next one to `main` after each
merge:

1. `!38` Surge Pricing & Version 1 Load Baseline
2. `!37` Location Rate Limiting & Test Plan
3. `!39` Driver Availability & Ride History
4. `!40` Final Load Test Report

After the last merge, confirm `main` contains all four and CI is green.

## 2. Pre-freeze verification

```bash
git checkout main
git pull --ff-only
./gradlew clean test integrationTest
```

- CI pipeline on `main` is green.
- No open issue labelled `nghiêm trọng`.
- Postman collection still matches the merged code (TV4 + TV1).

## 3. Code freeze and tag v2.0 (Monday 14/12)

```bash
git checkout main
git pull --ff-only
git tag -a v2.0 -m "Brag App v2.0"
git push origin v2.0
```

After the tag, only critical fixes are allowed. Each fix goes through a
`fix/<viec>` branch and a new MR; no feature commits.

## 4. Package contents

| Item | Owner | Status |
|---|---|---|
| `schema.sql` / Flyway migrations | TV1 | |
| Postman Collection + environment | TV4 | [Files](../contracts/postman/) and [local results](postman-run.md) |
| Test report, traceability matrix, coverage | TV1 / TV2 / TV4 | [Matrix](traceability-matrix.md) and [TV4 regression report](test-report-tv4.md) |
| Load test report | TV3 | `docs/ride/final-load-report.md` |
| APK | TV5 | |
| Demo video (backup) | TV5 | |
| Defense slides | whole team | |
| Q&A answers | each member | [TV3](defense-qa-tv3.md), [TV4](demo-script-tv4.md) |

TV3 also hands over:

- `docs/ride/` design notes and test plan.
- `loadtest/k6/` script and run instructions.
- Demo script `docs/release/demo-script-tv3.md`.

## 5. Live demo checklist

- PostgreSQL running and seed loaded.
- Application started on `http://localhost:8080`.
- Two emulators (passenger and driver) logged in; or Postman fallback ready.
- Driver approved and online (demo account).
- Backup video opened in a second tab.
- Phone hotspot / network fallback tested.

## 6. Rehearsal

- Run the full demo script at least twice with the team.
- Timebox each section and decide who speaks.
- Verify the backup video plays without network.
- Prepare the migration/rollback answer if the live demo fails.

## 7. Q&A preparation

Every member must answer for:

- The service they own.
- The service they co-review.

TV3 owns Ride/Pricing and Location/WebSocket, and co-reviews Dispatch. See
[defense-qa-tv3.md](./defense-qa-tv3.md).
