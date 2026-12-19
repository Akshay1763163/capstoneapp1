// k6 run -e BASE_URL=http://HOST -e RATE=5 -e DURATION=5m scripts/load.js
import http from 'k6/http';
import { check } from 'k6';
export const options = { scenarios: { steady: { executor: 'constant-arrival-rate', rate: Number(__ENV.RATE || 5),
  timeUnit: '1s', duration: __ENV.DURATION || '5m', preAllocatedVUs: 10, maxVUs: 50 } } };
export default function () {
  const r = http.post(`${__ENV.BASE_URL}/claims`, JSON.stringify({ policyNo: 'POL-12345678', incidentDate: '2026-10-10',
    description: 'load claim' }), { headers: { 'Content-Type': 'application/json' } });
  check(r, { 'status 201': (x) => x.status === 201 });
}
