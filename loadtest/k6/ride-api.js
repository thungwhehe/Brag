import http from 'k6/http';
import { check, sleep } from 'k6';

// First baseline load test for the version 1 ride API (TV3, week 5).
// The scenario only calls the read-only estimate endpoint, so it does not
// create rides or change the demand/supply counters used by surge pricing.

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';

export const options = {
  scenarios: {
    fare_estimate: {
      executor: 'ramping-vus',
      startVUs: 1,
      stages: [
        { duration: '30s', target: 10 },
        { duration: '1m', target: 20 },
        { duration: '30s', target: 0 },
      ],
      gracefulRampDown: '10s',
    },
  },
  thresholds: {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<500'],
  },
};

export function setup() {
  const email = __ENV.PASSENGER_EMAIL || 'khach1@brag.local';
  const password = __ENV.PASSENGER_PASSWORD || 'Brag@123';
  const response = http.post(
    `${BASE_URL}/api/v1/auth/login`,
    JSON.stringify({ email, password }),
    { headers: { 'Content-Type': 'application/json' }, tags: { name: 'POST /auth/login' } },
  );

  if (response.status !== 200 || !response.json('accessToken')) {
    throw new Error(`Login failed: HTTP ${response.status} ${response.body}`);
  }
  return { token: response.json('accessToken') };
}

export default function (data) {
  const payload = JSON.stringify({
    pickup: { lat: 21.005, lng: 105.843 },
    dropoff: { lat: 21.0288, lng: 105.8522 },
    vehicleType: 'CAR_4',
  });

  const response = http.post(`${BASE_URL}/api/v1/rides/estimate`, payload, {
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${data.token}`,
    },
    tags: { name: 'POST /rides/estimate' },
  });

  check(response, {
    'status is 200': (r) => r.status === 200,
    'distance is 2.81 km': (r) => r.json('distanceKm') === 2.81,
    'fare is positive': (r) => r.json('estimatedFare') > 0,
    'surge is within 1.0-2.0': (r) => r.json('surgeMultiplier') >= 1.0 && r.json('surgeMultiplier') <= 2.0,
  });

  sleep(1);
}
