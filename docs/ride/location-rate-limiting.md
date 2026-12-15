# Location Rate Limiting (NFR-08)

TV3 – Week 6. Applies to `PUT /api/v1/drivers/me/location`.

## 1. Rule

- Each driver may send at most **30 requests per minute**.
- Bucket4j uses `refillGreedy(30, 1 minute)`, equivalent to one token every
  2 seconds.
- Every driver has an isolated `Bucket` in a `ConcurrentHashMap`.
- The filter runs after Spring Security (order 0 vs. security order -100), so
  the authenticated `AuthUser` is available.
- Only `DRIVER` requests consume tokens. Other roles fall through to the normal
  403 handler without spending a token.
- The 31st request in the window is rejected before the controller and service
  are invoked.

## 2. Rejection response

```http
HTTP/1.1 429 Too Many Requests
Retry-After: 2
Content-Type: application/json;charset=UTF-8
```

```json
{
  "timestamp": "2026-11-03T02:15:00Z",
  "status": 429,
  "code": "RATE_LIMITED",
  "message": "Bạn gửi quá nhiều yêu cầu, thử lại sau 2 giây",
  "path": "/api/v1/drivers/me/location",
  "details": []
}
```

## 3. Components

| Class | Responsibility |
|---|---|
| `LocationRateLimiter` | One Bucket4j bucket per driver, 30 tokens/minute |
| `LocationRateLimitFilter` | Path/method check, consumes a token, writes the 429 with `Retry-After` |
| `LocationRateLimitConfig` | Registers the filter as a servlet filter, order 0 |

The filter is registered through `FilterRegistrationBean` rather than a
`WebMvcConfigurer` so `@WebMvcTest` slices do not need to load it.

## 4. Tests

| Test | Coverage |
|---|---|
| `LocationRateLimiterTest.firstThirtyRequestsAllowed_thirtyFirstRejected` | Exact 30/31 boundary |
| `LocationRateLimiterTest.bucketsAreIsolatedPerDriver` | One driver cannot exhaust another's bucket |
| `LocationRateLimitIT.thirtyFirstLocationUpdateInOneMinute_returns429WithRetryAfter` | Real HTTP flow, `Retry-After` and error body |

## 5. Notes

- Buckets are in memory. Restarting the application resets the counters, which is
  acceptable for version 1; a multi-instance deployment would move the buckets
  to Redis.
- The map keeps one small bucket per driver. The project has no unbounded driver
  growth during a run, so no eviction is needed for the demo.
