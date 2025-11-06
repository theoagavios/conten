import http from 'k6/http';
import { check } from 'k6';

export const options = {
  scenarios: {
    rps: {
      executor: 'constant-arrival-rate',
      rate: 100, // On garde vos 70 requêtes/sec
      timeUnit: '1s',
      duration: '5m',
      preAllocatedVUs: 20,
      maxVUs: 50,
    },
  },
};

export default () => {
  // On vise MAINTENANT localhost:8080 (le port-forward)
  // Et on utilise /uuid (qui consomme du CPU)
  const res = http.get('http://localhost:8080/uuid'); 
  check(res, { 'status 200': r => r.status === 200 });
};