#!/bin/sh
set -eu

PROJECT_DIR='/opt/observability-platform'
STACK_INITIALIZED_MARKER='/var/lib/observability-platform/stack-initialized'
EXPECTED_IMAGE="552595042236.dkr.ecr.us-east-1.amazonaws.com/observability-platform-flask:${DEPLOY_SHA}"

if [ "$FLASK_IMAGE" != "$EXPECTED_IMAGE" ]; then
  echo "ERROR: deployment image does not match the requested commit."
  exit 1
fi

if [ "$(id -u)" -ne 0 ]; then
  echo "ERROR: SSM deployment command requires root to manage /opt and Docker."
  exit 1
fi

if ! command -v aws >/dev/null 2>&1; then
  echo "ERROR: AWS CLI is required to authenticate to ECR with the EC2 instance role."
  exit 1
fi

cd "$PROJECT_DIR"

if [ ! -f .env ] || [ -L .env ]; then
  echo "ERROR: /opt/observability-platform/.env is missing or is not a regular file; provision it before deployment."
  exit 1
fi

if git ls-files --error-unmatch -- .env >/dev/null 2>&1 || ! git check-ignore -q .env; then
  echo "ERROR: .env must be ignored and untracked by Git."
  exit 1
fi

if ! awk '
  function trim(value) {
    sub(/^[[:space:]]+/, "", value)
    sub(/[[:space:]]+$/, "", value)
    return value
  }
  BEGIN {
    required["SMTP_SMARTHOST"] = 1
    required["SMTP_FROM"] = 1
    required["SMTP_TO"] = 1
    required["SMTP_USERNAME"] = 1
    required["SMTP_PASSWORD"] = 1
  }
  {
    line = $0
    sub(/^[[:space:]]*export[[:space:]]+/, "", line)
    if (line ~ /^[[:space:]]*#/) next

    separator = index(line, "=")
    if (separator == 0) next
    key = trim(substr(line, 1, separator - 1))
    if (!(key in required)) next

    value = trim(substr(line, separator + 1))
    if ((substr(value, 1, 1) == "\"" && substr(value, length(value), 1) == "\"") ||
        (substr(value, 1, 1) == "\047" && substr(value, length(value), 1) == "\047")) {
      value = substr(value, 2, length(value) - 2)
    } else {
      sub(/[[:space:]]+#.*/, "", value)
      value = trim(value)
    }

    normalized = tolower(value)
    usable = length(value) > 0 &&
      normalized != "localhost:1025" &&
      normalized !~ /example\.(com|invalid)/ &&
      normalized !~ /your-smtp/
    present[key] = usable
  }
  END {
    missing = 0
    for (key in required) {
      if (!present[key]) {
        printf "ERROR: %s is missing, empty, or still a placeholder in .env.\n", key > "/dev/stderr"
        missing = 1
      }
    }
    exit missing
  }
' .env; then
  echo "ERROR: valid SMTP settings are required before production deployment."
  exit 1
fi

if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  echo "ERROR: tracked project files have local changes; refusing to overwrite them."
  exit 1
fi

git fetch --no-tags origin main
if ! git merge-base --is-ancestor "$DEPLOY_SHA" origin/main; then
  echo "ERROR: requested deployment commit is not on the fetched main branch."
  exit 1
fi
git checkout --detach "$DEPLOY_SHA"

export FLASK_IMAGE
if ! docker compose --env-file .env config --quiet >/dev/null 2>&1; then
  echo "ERROR: Docker Compose configuration validation failed."
  exit 1
fi

if ! ecr_password="$(aws ecr get-login-password --region us-east-1 2>/dev/null)"; then
  echo "ERROR: could not obtain ECR credentials from the EC2 instance role."
  exit 1
fi
if ! printf '%s' "$ecr_password" | docker login \
  --username AWS \
  --password-stdin 552595042236.dkr.ecr.us-east-1.amazonaws.com >/dev/null 2>&1; then
  unset ecr_password
  echo "ERROR: Docker could not authenticate to ECR."
  exit 1
fi
unset ecr_password

PREVIOUS_CONTAINER="$(docker compose --env-file .env ps --all -q flask-app | head -n 1)"
PREVIOUS_IMAGE_ID=''
if [ -n "$PREVIOUS_CONTAINER" ]; then
  PREVIOUS_IMAGE_ID="$(docker inspect --format '{{.Image}}' "$PREVIOUS_CONTAINER" 2>/dev/null || true)"
fi

if ! docker compose --env-file .env pull flask-app; then
  echo "ERROR: failed to pull the requested Flask image."
  exit 1
fi

wait_for_flask_health() {
  attempt=0
  while [ "$attempt" -lt 60 ]; do
    container_id="$(docker compose --env-file .env ps --all -q flask-app | head -n 1)"
    if [ -n "$container_id" ]; then
      state="$(docker inspect --format '{{.State.Status}}' "$container_id" 2>/dev/null || true)"
      health="$(docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}missing{{end}}' "$container_id" 2>/dev/null || true)"
      if [ "$state" = running ] && [ "$health" = healthy ]; then
        return 0
      fi
      if [ "$state" = exited ] || [ "$state" = dead ] || [ "$health" = unhealthy ] || [ "$health" = missing ]; then
        return 1
      fi
    fi
    attempt=$((attempt + 1))
    sleep 5
  done
  return 1
}

rollback_flask() {
  if [ -z "$PREVIOUS_IMAGE_ID" ]; then
    echo "ROLLBACK_UNAVAILABLE: no previous Flask container image was found."
    docker compose --env-file .env stop flask-app >/dev/null 2>&1 || true
    return 1
  fi

  rollback_image="observability-platform-flask:rollback-${DEPLOY_SHA}"
  if ! docker image tag "$PREVIOUS_IMAGE_ID" "$rollback_image"; then
    echo "ROLLBACK_FAILED: could not tag the previous Flask image."
    return 1
  fi

  export FLASK_IMAGE="$rollback_image"
  if ! docker compose --env-file .env up -d --no-deps --no-build --pull never flask-app; then
    echo "ROLLBACK_FAILED: Compose could not restart the previous Flask image."
    return 1
  fi
  if ! wait_for_flask_health; then
    echo "ROLLBACK_FAILED: the previous Flask image did not become healthy."
    return 1
  fi

  echo "ROLLBACK_SUCCEEDED: previous Flask image restored; deployment remains failed."
  return 0
}

if [ -L "$STACK_INITIALIZED_MARKER" ] ||
  { [ -e "$STACK_INITIALIZED_MARKER" ] && [ ! -f "$STACK_INITIALIZED_MARKER" ]; }; then
  echo "ERROR: stack initialization marker is not a regular file."
  exit 1
fi

FIRST_STACK_SETUP=false
if [ ! -e "$STACK_INITIALIZED_MARKER" ]; then
  FIRST_STACK_SETUP=true
fi

if [ "$FIRST_STACK_SETUP" = true ]; then
  if ! docker compose --env-file .env pull \
    grafana prometheus node-exporter loki promtail alertmanager; then
    echo "ERROR: failed to pull one or more monitoring service images."
    exit 1
  fi
  if ! docker compose --env-file .env up -d --no-build --pull never; then
    echo "ERROR: Compose failed while starting the monitoring stack."
    rollback_flask || true
    exit 1
  fi
  for service in grafana prometheus node-exporter loki promtail alertmanager; do
    service_container="$(docker compose --env-file .env ps --all -q "$service" | head -n 1)"
    if [ -z "$service_container" ] ||
      [ "$(docker inspect --format '{{.State.Status}}' "$service_container" 2>/dev/null || true)" != running ]; then
      echo "ERROR: monitoring service ${service} is not running after initial stack setup."
      rollback_flask || true
      exit 1
    fi
  done
else
  if ! docker compose --env-file .env up -d --no-deps --no-build --pull never flask-app; then
    echo "ERROR: Compose failed while updating Flask."
    rollback_flask || true
    exit 1
  fi
fi

if ! wait_for_flask_health; then
  echo "ERROR: new Flask image failed its healthcheck."
  rollback_flask || true
  exit 1
fi

if [ "$FIRST_STACK_SETUP" = true ]; then
  marker_directory="$(dirname "$STACK_INITIALIZED_MARKER")"
  marker_temporary="${STACK_INITIALIZED_MARKER}.tmp.$$"
  if ! mkdir -p "$marker_directory" ||
    ! (umask 022 && printf '%s\n' initialized > "$marker_temporary") ||
    ! mv -f "$marker_temporary" "$STACK_INITIALIZED_MARKER"; then
    rm -f "$marker_temporary"
    echo "ERROR: could not persist the stack initialization marker."
    rollback_flask || true
    exit 1
  fi
fi

echo "DEPLOYMENT_SUCCEEDED: Flask image for commit ${DEPLOY_SHA} is healthy."
