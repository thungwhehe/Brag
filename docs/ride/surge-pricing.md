# Surge Pricing (FR-28)

TV3 – Week 5. The fare estimate and the created ride share one surge formula.
The multiplier is locked into `rides.surge_multiplier` when the ride is created
and does not change afterwards.

## 1. Formula

```text
r = demand / supply
surge = 1.0                                  if r <= 1
surge = min(2.0, round(1.0 + 0.5 * (r - 1), 1)) if r > 1
surge = 2.0                                  if supply = 0 and demand > 0
surge = 1.0                                  if demand = 0
```

- `demand`: rides in `SEARCHING` or `DISPATCHING`
  (`RideRepository.countByStatusIn`).
- `supply`: drivers with `is_online = true`, `is_approved = true`,
  `current_ride_id IS NULL` and an active user account
  (`DriverProfileRepository.countAvailableDrivers`).
- The multiplier is rounded to one decimal and capped at 2.0, matching
  `FareCalculator.calculateSurgeMultiplier`.

| demand | supply | r | surge |
|---|---|---|---|
| 5 | 10 | 0.5 | 1.0 |
| 10 | 10 | 1.0 | 1.0 |
| 11 | 10 | 1.1 | 1.1 |
| 16 | 10 | 1.6 | 1.3 |
| 20 | 10 | 2.0 | 1.5 |
| 30 | 10 | 3.0 | 2.0 |
| 5 | 0 | – | 2.0 |

Example for `CAR_4`, 2.81 km:

| surge | fare |
|---|---|
| 1.0 | 38,000 VND |
| 1.3 | 49,000 VND |
| 2.0 | 75,000 VND |

## 2. Behaviour

- `POST /api/v1/rides/estimate` returns the current multiplier and fare.
- `POST /api/v1/rides` computes the multiplier again and stores it together
  with the fare. The response shows the locked values.
- Demand and supply are global counters in version 1. Area-based pricing is a
  future improvement and is not part of the current contract.

## 3. Flutter contract

`surgeMultiplier` is part of every ride response:

- `POST /api/v1/rides/estimate`
- `POST /api/v1/rides`
- `GET /api/v1/rides/current`
- `GET /api/v1/rides/{id}`

The passenger screen renders the multiplier and the locked fare directly from
these responses. No additional endpoint is required.

## 4. Tests

- `FareCalculatorTest.calculateSurgeMultiplier_scenarios` covers the formula
  boundaries.
- `RideServiceTest.estimate_highDemand_appliesSurge` checks 16/10 → 1.3 and
  49,000 VND.
- `RideServiceTest.estimate_noSupply_appliesMaxSurge` checks the 2.0 cap.
- `RideServiceTest.estimate_demandNotAboveSupply_usesBaseSurge` checks 1.0.
- `RideServiceTest.createRide_locksSurgeAtCreation` verifies the persisted
  multiplier and fare.
