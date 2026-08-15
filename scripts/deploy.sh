#!/bin/bash

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

UPSTREAM_FILE="./nginx/upstream.conf"
ACTIVE_FILE="./active_env.txt"

banner "Starting Blue-Green Deployment"

# =========================================
# 0️⃣ Ensure Docker and Docker Compose are available
# =========================================
require_command "Docker not found. Please install Docker first." command -v docker
require_command "Docker Compose not found. Please install Docker Compose v2." docker compose version

# =========================================
# 1️⃣ Ensure active_env file exists
# =========================================
if [ ! -f "$ACTIVE_FILE" ]; then
    log "active_env.txt not found. Initializing with fastapi_blue"
    echo "fastapi_blue" > $ACTIVE_FILE
fi

# =========================================
# 2️⃣ Determine NEW and OLD
# =========================================
ACTIVE=$(cat $ACTIVE_FILE)

if [ "$ACTIVE" = "fastapi_blue" ]; then
    NEW="fastapi_green"
    OLD="fastapi_blue"
else
    NEW="fastapi_blue"
    OLD="fastapi_green"
fi

log "Current LIVE: $ACTIVE"
log "Deploying NEW version to: $NEW"

# =========================================
# 3️⃣ Ensure infra is running
# =========================================
log "Ensuring redis and nginx are running..."
docker compose up -d redis nginx

# =========================================
# 4️⃣ Login to ECR (IMPORTANT)
# =========================================
log "Logging into ECR..."

aws ecr get-login-password --region us-east-2 | \
docker login --username AWS --password-stdin 367418456369.dkr.ecr.us-east-2.amazonaws.com

# =========================================
# 5️⃣ Pull latest image
# =========================================
log "Pulling latest image..."
docker compose pull $NEW

# =========================================
# 6️⃣ Start new container
# =========================================
log "Starting $NEW container..."
docker compose up -d --force-recreate --no-deps $NEW

# =========================================
# 7️⃣ Wait for Docker health check
# =========================================
log "Waiting for Docker health check..."

is_healthy() {
    local status
    status=$(docker inspect --format='{{.State.Health.Status}}' "$1" 2>/dev/null || echo "starting")
    log "Current status: $status"
    [ "$status" = "healthy" ]
}

if retry 20 2 is_healthy "$NEW"; then
    log "$NEW is healthy"
else
    log "Health check failed for $NEW"
    docker logs $NEW
    exit 1
fi

# =========================================
# 8️⃣ Ensure nginx is ready
# =========================================
log "Ensuring nginx is ready..."

nginx_is_ready() {
    docker exec nginx nginx -t >/dev/null 2>&1
}

if retry 10 2 nginx_is_ready; then
    log "nginx is ready"
else
    log "Waiting for nginx timed out"
fi

# =========================================
# 9️⃣ Switch traffic
# =========================================
log "Switching traffic to $NEW..."

cat <<EOF > $UPSTREAM_FILE
upstream fastapi_app {
    server $NEW:8080;
}
EOF

docker exec nginx nginx -s reload || {
  log "Nginx reload failed"
  docker logs nginx
  exit 1
}

# =========================================
# 🔟 Update active environment
# =========================================
echo "$NEW" > $ACTIVE_FILE

# =========================================
# 1️⃣1️⃣ Stop old container
# =========================================
log "Stopping old container: $OLD"
docker compose stop $OLD

banner "Deployment Successful 🚀
Now LIVE: $NEW"
