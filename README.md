# Centralized Observability Platform

[![CI](https://github.com/amen9999/observability-platform/actions/workflows/ci.yml/badge.svg)](https://github.com/amen9999/observability-platform/actions/workflows/ci.yml)
![Prometheus](https://img.shields.io/badge/Prometheus-E6522C?logo=prometheus&logoColor=white)
![Grafana](https://img.shields.io/badge/Grafana-F46800?logo=grafana&logoColor=white)
![Docker Compose](https://img.shields.io/badge/Docker_Compose-2496ED?logo=docker&logoColor=white)

Metrics, logs and email alerts for a Flask application and its host, in one Docker Compose stack.
GitHub Actions checks every push and deploys the application to Amazon EC2 on demand.

- **Metrics:** Prometheus collects the application metrics, and the CPU and memory of the host.
- **Logs:** Promtail sends the application logs to Loki.
- **Dashboards as code:** Grafana starts with its data sources and dashboards already in place.
- **Alerts:** Alertmanager sends an email when a target is down, and another when it is back.
- **Safe deployments:** each image is tagged with its commit, and a failed health check restores the previous one.
- **No stored AWS keys:** the pipeline signs in with OIDC and deploys through Systems Manager, without SSH.

## Architecture

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/architecture-dark.svg">
  <img src="docs/images/architecture-light.svg" alt="GitHub Actions validates, builds and deploys the Flask image to EC2. Prometheus collects metrics, Promtail and Loki collect logs, Grafana shows both, and Alertmanager sends emails.">
</picture>

In GitHub Actions, the arrows show the order of the steps. In the stack, they show where the data goes.
Prometheus also collects its own metrics.

## Screenshots

**Flask dashboard:** requests and application logs on one page.

![Grafana dashboard with the total number of requests, the requests per second and the application logs](screenshots/02-flask-monitoring-dashboard.png)

| Host metrics | Log search in Loki |
|---|---|
| ![Node Exporter Full dashboard in Grafana](screenshots/01-grafana-system-dashboard.png) | ![Flask logs in Grafana Explore](screenshots/04-loki-logs.png) |

**Email alerts:** a test alert sent from EC2, firing then resolved.

| Firing | Resolved |
|---|---|
| ![Email for a firing alert](screenshots/09-email-firing-alert.png) | ![Email for a resolved alert](screenshots/10-email-resolved-alert.png) |

More in [`screenshots/`](screenshots).

## Quick start

Requires Docker with Docker Compose.

```bash
git clone https://github.com/amen9999/observability-platform.git
cd observability-platform
docker compose up -d --build
```

| Service | URL |
|---|---|
| Grafana (`admin` / `admin`, to change at first login) | http://localhost:3000 |
| Flask application | http://localhost:5000 |
| Prometheus | http://localhost:9090 |
| Alertmanager | http://localhost:9093 |
| Loki | http://localhost:3100 |
| Node Exporter | http://localhost:9100 |

Email alerts are off by default. To receive them, copy `.env.example` to `.env`, fill in your SMTP settings and
run `docker compose up -d` again.

Stop the platform with `docker compose down`.

## Alerts

| Alert | Severity | Fires when |
|---|---|---|
| `FlaskApplicationDown` | critical | the application has been unreachable for 1 minute |
| `PrometheusTargetDown` | critical | Prometheus has failed to read its own metrics for 1 minute |
| `NodeExporterDown` | warning | Node Exporter has been unreachable for 1 minute |

## Deployment

Every push runs the checks. To deploy, open **Actions → CI → Run workflow** on `main`:

1. Check the Compose file, the Prometheus configuration and rules, and the Alertmanager configuration.
2. Build the Flask image and push it to Amazon ECR, tagged with the commit SHA.
3. Send the deployment command to EC2 through Systems Manager.
4. Start the new image and wait for its health check.
5. If the health check fails, restore the previous image and mark the deployment as failed.

The SMTP settings stay in a `.env` file on the server and are never committed. The pipeline updates only the
Flask container once the stack is running.

## Repository layout

```text
.
├── .github/              # CI/CD workflow and EC2 deployment script
├── alertmanager/         # Email routing
├── app/                  # Flask application and its Dockerfile
├── grafana/
│   ├── dashboards/       # Dashboards in JSON
│   └── provisioning/     # Data sources and dashboard loading
├── loki/                 # Log storage
├── prometheus/           # Scrape targets and alert rules
├── promtail/             # Log collection
└── docker-compose.yml
```
