# PF CI/CD - Pipeline completo con Docker, Terraform, Kubernetes y monitoreo

Proyecto final: pipeline de CI/CD que automatiza el ciclo de vida completo de una API Node.js, desde el commit hasta el despliegue en Kubernetes, con análisis de seguridad (SAST y DAST), monitoreo con Prometheus y Grafana, y prácticas de FinOps.

## Arquitectura

```
git push
   │
   ├─► Build y test (Jest) ─────────┐
   │                                ├─► Build y push de imagen a GHCR ──► Trivy (imagen)
   └─► SAST (Semgrep + Trivy) ──────┘                │
                                                     ▼
                     Minikube ─► Terraform (namespaces, cuotas, Prometheus/Grafana)
                              ─► Deploy (Deployment, Service, Ingress, HPA)
                              ─► Smoke test ─► DAST (OWASP ZAP)
```

## Stack

| Área | Herramienta |
|---|---|
| Aplicación | Node.js 24, Express 5, prom-client |
| Tests | Jest, Supertest (100% coverage) |
| Contenedores | Docker multi-stage, imagen base `node:24-alpine` |
| Registry | GitHub Container Registry (GHCR) |
| Infraestructura como código | Terraform 1.17 (providers kubernetes y helm) |
| Orquestación | Kubernetes (Minikube), Kustomize |
| CI/CD | GitHub Actions |
| SAST | Semgrep, Trivy (dependencias y configuración) |
| DAST | OWASP ZAP (baseline scan) |
| Monitoreo | kube-prometheus-stack (Prometheus, Grafana, Alertmanager) |

## Estructura del repositorio

```
.
├── app/                    API Node.js
│   ├── src/                app.js (endpoints y métricas), server.js
│   ├── tests/              tests con Jest + Supertest
│   └── Dockerfile          build multi-stage
├── terraform/              infraestructura como código
│   ├── modules/namespace   namespace + ResourceQuota + LimitRange (reutilizable)
│   └── modules/monitoring  kube-prometheus-stack vía Helm
├── k8s/                    Deployment, Service, Ingress, HPA, kustomization
├── monitoring/             ServiceMonitor, reglas de alerta, dashboard de Grafana
├── .github/workflows/
│   ├── ci-cd.yml           pipeline principal
│   └── finops-cleanup.yml  limpieza semanal de imágenes viejas
└── docs/evidencias/        capturas del funcionamiento
```

## Endpoints de la API

| Endpoint | Descripción |
|---|---|
| `GET /` | Mensaje y versión de la app |
| `GET /health` | Health check usado por las probes de Kubernetes |
| `GET /metrics` | Métricas en formato Prometheus |

## Ejecución local

### Requisitos

- Docker Desktop
- Node.js 24
- Minikube, kubectl, Terraform >= 1.6, Helm

### 1. Correr la app y los tests

```bash
cd app
npm ci
npm test
npm start          # http://localhost:3000
```

### 2. Construir y probar la imagen Docker

```bash
docker build -t pf-cicd-app:local ./app
docker run -d --name pf-app -p 3000:3000 pf-cicd-app:local
curl http://localhost:3000/health
docker rm -f pf-app
```

### 3. Levantar el cluster

```bash
minikube start --driver=docker
minikube addons enable ingress
minikube addons enable metrics-server
```

### 4. Provisionar con Terraform

La password de Grafana se pasa como variable de entorno, nunca queda escrita en el código.

```bash
cd terraform
export TF_VAR_grafana_admin_password="<password>"     # PowerShell: $env:TF_VAR_grafana_admin_password = "<password>"
terraform init
terraform plan
terraform apply
```

Crea los namespaces `pf-app` (con cuota de 2 CPU / 2Gi / 15 pods) y `monitoring`, e instala kube-prometheus-stack.

### 5. Desplegar la app

```bash
minikube image load pf-cicd-app:local
kubectl apply -k k8s
kubectl apply -f monitoring/
```

## Validar el despliegue

```bash
kubectl get all -n pf-app
kubectl get ingress,hpa -n pf-app
```

Acceso por Ingress (dejar la terminal abierta):

```bash
minikube tunnel        # luego abrir http://127.0.0.1
```

### Probar el auto-escalado

```bash
kubectl run carga -n pf-app --image=busybox:1.36 --restart=Never -- /bin/sh -c "while true; do wget -q -O- http://pf-app/ > /dev/null; done"
kubectl get hpa -n pf-app -w
kubectl delete pod carga -n pf-app
```

Con carga, la CPU supera el 60% y el HPA pasa de 2 a 3 réplicas. Al quitar la carga vuelve a 2.

## Monitoreo

```bash
kubectl port-forward -n monitoring svc/monitoring-grafana 3001:80                       # http://localhost:3001 (admin / password de Terraform)
kubectl port-forward -n monitoring svc/monitoring-kube-prometheus-prometheus 9090:9090  # http://localhost:9090
```

- **ServiceMonitor**: Prometheus scrapea `/metrics` de cada pod cada 15 segundos.
- **Dashboard "PF App"**: pods disponibles, requests por segundo, CPU y memoria por pod. Se carga automáticamente desde un ConfigMap.
- **Alertas** (PrometheusRule):
  - `PfAppCaida`: no hay réplicas disponibles durante 1 minuto (critical).
  - `PfAppCpuAlta`: CPU mayor al 80% de lo reservado durante 2 minutos (warning).
  - `PfAppMaximoReplicas`: el HPA está en el máximo durante 5 minutos, posible problema de capacidad o de costos (warning).

## Pipeline CI/CD

Se ejecuta en cada push y pull request a `main`, y también a mano (`workflow_dispatch`).

| Job | Qué hace |
|---|---|
| Build y test | `npm ci`, tests con coverage, guarda el reporte como artifact |
| SAST | Semgrep (JavaScript, Dockerfile, Kubernetes, Terraform) y Trivy (dependencias y configuración). Corta el pipeline si encuentra problemas graves |
| Build y push | Construye la imagen, la publica en GHCR con el tag del commit y `latest`, y la escanea con Trivy |
| Deploy + DAST | Levanta Minikube, aplica Terraform, despliega con la imagen recién publicada, hace smoke test y corre OWASP ZAP |

Los jobs de test y SAST corren en paralelo. El deploy usa una estrategia **rolling update** con `maxUnavailable: 0`, sin downtime.

### Secretos

| Secreto | Uso |
|---|---|
| `GRAFANA_ADMIN_PASSWORD` | Password de Grafana para Terraform (configurado en GitHub Secrets) |
| `GITHUB_TOKEN` | Automático. Login a GHCR y descarga de la imagen desde el cluster |

## Seguridad

- Imagen sin usuario root (`USER node`), con healthcheck y solo dependencias de producción.
- Pods con `runAsNonRoot`, `readOnlyRootFilesystem`, sin escalado de privilegios y sin capabilities.
- Headers de seguridad HTTP (CSP, X-Content-Type-Options, Permissions-Policy, CORP, Cache-Control).
- Archivos `.tfstate`, `.tfvars` y `.env` excluidos del repositorio.

### Resultados de los análisis

El primer run del pipeline detectó vulnerabilidades que se corrigieron en el siguiente commit:

| Análisis | Antes | Después | Corrección |
|---|---|---|---|
| Trivy (imagen) | 2 HIGH (OpenSSL) | 0 | `apk upgrade` en el Dockerfile |
| OWASP ZAP | 5 advertencias, 63 OK | 2 advertencias, 66 OK | Headers de seguridad en la app |
| Semgrep | 0 hallazgos | 0 hallazgos | - |

Las 2 advertencias restantes de ZAP se aceptan como riesgo bajo: `10049` es informativa (confirma que no se cachean respuestas) y `10055` refiere a directivas CSP de formularios, que no aplican a una API que solo devuelve JSON.

## FinOps

| Práctica | Implementación |
|---|---|
| Límites por namespace | ResourceQuota y LimitRange definidos con Terraform |
| Dimensionamiento | `requests` y `limits` en cada contenedor |
| Escalado automático | HPA 2-6 réplicas con scale-down rápido (ventana de 60 s) |
| Imagen liviana | 64 MB comprimida gracias al multi-stage y Alpine |
| Retención acotada | Métricas de Prometheus por 3 días; artifacts de CI por 7 días |
| Entornos efímeros | El cluster de CI se crea y destruye en cada ejecución |
| Minutos de CI | `concurrency` cancela runs obsoletos; `timeout-minutes` en cada job |
| Limpieza de recursos | Workflow semanal que borra imágenes viejas de GHCR (conserva las últimas 5) |
| Etiquetado | Labels `environment` y `managed-by` para atribuir costos |
| Apagado local | `minikube stop` al terminar, `terraform destroy` para eliminar todo |

## Evidencias

### Tests
![Tests](docs/evidencias/04-tests.png)

### Docker
![Build](docs/evidencias/07-docker-build.png)
![Run](docs/evidencias/08-docker-run.png)

### Terraform
![Apply](docs/evidencias/11-terraform-apply.png)
![Pods de monitoreo](docs/evidencias/12-k8s-monitoring-pods.png)

### Kubernetes
![Recursos](docs/evidencias/14-k8s-recursos.png)
![App vía Ingress](docs/evidencias/15a-app-via-ingress.png)

### Auto-escalado
![HPA escalando](docs/evidencias/16-hpa-escalando.png)
![HPA scale-down](docs/evidencias/18-hpa-scale-down.png)

### Monitoreo
![Dashboard Grafana](docs/evidencias/19-grafana-dashboard.png)
![Targets Prometheus](docs/evidencias/20-prometheus-targets.png)
![Alertas](docs/evidencias/21-prometheus-alertas.png)

### Pipeline
![Pipeline](docs/evidencias/26-pipeline-v2.png)

### Seguridad: antes y después
![Trivy antes](docs/evidencias/24-trivy-imagen-antes.png)
![Trivy después](docs/evidencias/27-trivy-imagen-despues.png)
![ZAP antes](docs/evidencias/25-zap-antes.png)
![ZAP después](docs/evidencias/28-zap-despues.png)

### FinOps
![Limpieza GHCR](docs/evidencias/29-finops-cleanup.png)

## Mejoras futuras

- Estado remoto de Terraform (S3 o Terraform Cloud) para trabajo en equipo.
- Desplegar en un cluster gestionado (EKS o GKE) reutilizando los mismos manifiestos.
- TLS en el Ingress con cert-manager.
- Notificaciones de Alertmanager a Slack o mail.
- Estrategia canary o blue-green con Argo Rollouts.