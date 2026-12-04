# Centralized Observability Platform

A production-oriented observability platform built with Docker Compose, Prometheus, Grafana, Loki, Promtail, Alertmanager and Flask.

The project combines infrastructure monitoring, application metrics, centralized logging, alert notifications and an automated AWS deployment pipeline using GitHub Actions.

## Architecture

![Observability Platform Architecture](https://github.com/user-attachments/assets/4c56e4b9-5336-4535-b8ec-787c212b59ce)

### Platform Components

- **Flask:** Application exposing health and Prometheus metrics endpoints.
- **Prometheus:** Collects application and infrastructure metrics.
- **Node Exporter:** Exposes host-level infrastructure metrics.
- **Grafana:** Monitoring dashboards and log exploration.
- **Loki:** Centralized log storage and querying.
- **Promtail:** Collects and forwards Flask application logs to Loki.
- **Alertmanager:** Handles alert notifications, including firing and resolved email notifications.

## Technology Stack

| Category | Technologies |
|---|---|
| Application | Python, Flask, Gunicorn |
| Containers | Docker, Docker Compose |
| Monitoring | Prometheus, Node Exporter |
| Visualization | Grafana |
| Logging | Loki, Promtail |
| Alerting | Prometheus Alert Rules, Alertmanager |
| CI/CD | GitHub Actions |
| Container Registry | Amazon ECR |
| Cloud Infrastructure | AWS EC2, IAM, Systems Manager |
| Authentication | GitHub Actions OIDC |

## Features

### Infrastructure Monitoring

- CPU usage
- Memory usage
- Disk usage
- Network traffic
- Host metrics through Node Exporter

### Application Monitoring

- Flask health endpoint: `/health`
- Prometheus metrics endpoint: `/metrics`
- Total HTTP requests
- Requests per second
- Application health monitoring

### Centralized Logging

- Flask application log collection
- Promtail log forwarding
- Loki centralized log storage
- Log exploration through Grafana

### Alerting and Email Notifications

Prometheus evaluates configured alert rules and forwards alerts to Alertmanager.

Configured alerts:

- `PrometheusTargetDown` — critical
- `FlaskApplicationDown` — critical
- `NodeExporterDown` — warning

Alertmanager supports:
- Email notifications through Gmail SMTP
- Firing alert notifications
- Resolved alert notifications
- TLS-enabled SMTP delivery

### Automated CI/CD Deployment

GitHub Actions automates the application deployment process whenever changes are pushed to the `main` branch.

Deployment workflow:

1. Validate Docker Compose and monitoring configurations.
2. Build the Flask Docker image.
3. Push the image to Amazon ECR, tagged with the Git commit SHA.
4. Authenticate to AWS using GitHub Actions OIDC.
5. Send deployment commands through AWS Systems Manager.
6. Pull and deploy the new image on EC2.
7. Perform application health checks.
8. Roll back to the previous Flask image if deployment health checks fail.

The deployment process uses IAM roles and OIDC rather than long-lived AWS access keys stored in GitHub Secrets.

## AWS Deployment Architecture

Production deployment uses:

- **Amazon EC2:** Runs the Docker Compose observability platform.
- **Amazon ECR:** Stores versioned Flask application images.
- **IAM:** Controls deployment and image-pull permissions.
- **GitHub Actions OIDC:** Provides temporary AWS credentials.
- **AWS Systems Manager:** Executes deployment commands without requiring SSH access.

Production configuration and SMTP credentials are stored on the EC2 instance and are not committed to the repository.

## Quick Start — Local Deployment

### Prerequisites

- Docker
- Docker Compose

### Start the platform

```bash
docker compose up -d --build
```

### Check running services

```bash
docker compose ps
```

### Stop the platform

```bash
docker compose down
```

## Services

| Service | Local URL |
|---|---|
| Grafana | http://localhost:3000 |
| Prometheus | http://localhost:9090 |
| Flask Application | http://localhost:5000 |
| Loki | http://localhost:3100 |
| Alertmanager | http://localhost:9093 |
| Node Exporter | http://localhost:9100 |

These URLs are for local deployment. Production monitoring services are not intended to be publicly exposed.

## Screenshots

### Monitoring Dashboards

**Grafana System Dashboard**

![Grafana System Dashboard](screenshots/01-grafana-system-dashboard.png)

**Flask Monitoring Dashboard**

![Flask Monitoring Dashboard](screenshots/02-flask-monitoring-dashboard.png)

**Prometheus Targets**

![Prometheus Targets](screenshots/03-prometheus-targets.png)

**Loki Logs**

![Loki Logs](screenshots/04-loki-logs.png)

### Production Deployment and Alerting

**GitHub Actions CI/CD Success**

![GitHub Actions Success](screenshots/05-github-actions-success.png)

**EC2 Containers**

![EC2 Containers](screenshots/06-ec2-containers.png)

**Flask Production Health Check**

![Flask Health](screenshots/07-flask-health.png)

**Alertmanager Status**

![Alertmanager Status](screenshots/08-alertmanager-status.png)

**Production Firing Email**

![Firing Email](screenshots/09-email-firing-alert.png)

**Production Resolved Email**

![Resolved Email](screenshots/10-email-resolved-alert.png)

**Automatic Production Deployment**

![Automatic Deployment](screenshots/11-automatic-deployment.png)

## Security and Reliability

- GitHub Actions authenticates to AWS through OIDC.
- IAM permissions restrict deployment and ECR access.
- AWS Systems Manager is used instead of SSH deployment.
- SMTP credentials are kept outside version control.
- Persistent Docker volumes preserve monitoring data.
- Deployment health checks help detect failed releases.
- Rollback logic restores the previous Flask image when an update fails.

## Repository

GitHub: https://github.com/amen9999/observability-platform
