const express = require('express');
const client = require('prom-client');

const app = express();

// Seguridad: no revelar que el servidor usa Express
app.disable('x-powered-by');

// Headers de seguridad (detectados por OWASP ZAP)
app.use((req, res, next) => {
  res.set({
    'X-Content-Type-Options': 'nosniff',
    'Content-Security-Policy': "default-src 'none'; frame-ancestors 'none'",
    'Permissions-Policy': 'geolocation=(), camera=(), microphone=()',
    'Cross-Origin-Resource-Policy': 'same-origin',
    'Cache-Control': 'no-store',
  });
  next();
});

// ----- Métricas para Prometheus -----
const register = new client.Registry();

// Métricas automáticas de Node: CPU, memoria, event loop
client.collectDefaultMetrics({ register });

// Métrica propia: cuenta cada request HTTP
const httpRequests = new client.Counter({
  name: 'http_requests_total',
  help: 'Cantidad total de requests HTTP',
  labelNames: ['method', 'route', 'status'],
  registers: [register],
});

// Middleware: cada vez que termina un request, suma 1 al contador
app.use((req, res, next) => {
  res.on('finish', () => {
    httpRequests.inc({ method: req.method, route: req.path, status: res.statusCode });
  });
  next();
});

// ----- Endpoints -----
app.get('/', (req, res) => {
  res.json({ message: 'Hola desde el pipeline CI/CD', version: process.env.APP_VERSION || 'dev' });
});

// Kubernetes lo usa para saber si el pod está sano
app.get('/health', (req, res) => {
  res.json({ status: 'ok' });
});

// Prometheus lee las métricas desde acá
app.get('/metrics', async (req, res) => {
  res.set('Content-Type', register.contentType);
  res.end(await register.metrics());
});

module.exports = app;