#!/bin/bash

set -e

UPSTREAM_FILE="./nginx/upstream.conf"
ACTIVE_FILE="./active_env.txt"

echo "=============================="
echo "Starting Blue-Green Deployment"
echo "=============================="

# =========================================
# 0️⃣ Ensure Docker is available
# =========================================
if ! command -v docker &> /dev/null; then
    echo "Docker not found. Please install Docker first."
    exit 1
fi

# =========================================
# 0️⃣ Ensure Docker Compose is available
# =========================================
if ! docker compose version &> /dev/null; then
    echo "Docker Compose not found. Please install Docker Compose v2."
    exit 1
fi

# =========================================
# 1️⃣ Ensure active_env file exists
# =========================================
if [ ! -f "$ACTIVE_FILE" ]; then
    echo "active_env.txt not found. Initializing with fastapi_blue"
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

echo "Current LIVE: $ACTIVE"
echo "Deploying NEW version to: $NEW"

# =========================================
# 3️⃣ Ensure infra is running
# =========================================
echo "Ensuring redis and nginx are running..."
docker compose up -d redis nginx

# =========================================
# 4️⃣ Login to ECR (IMPORTANT)
# =========================================
echo "Logging into ECR..."

aws ecr get-login-password --region us-east-2 | \
docker login --username AWS --password-stdin 367418456369.dkr.ecr.us-east-2.amazonaws.com

# =========================================
# 5️⃣ Pull latest image
# =========================================
echo "Pulling latest image..."
docker compose pull $NEW

# =========================================
# 6️⃣ Start new container
# =========================================
echo "Starting $NEW container..."
docker compose up -d --force-recreate --no-deps $NEW

# =========================================
# 7️⃣ Wait for Docker health check
# =========================================
echo "Waiting for Docker health check..."

STATUS="starting"

for i in {1..20}; do
  STATUS=$(docker inspect --format='{{.State.Health.Status}}' $NEW 2>/dev/null || echo "starting")

  echo "Current status: $STATUS"

  if [ "$STATUS" = "healthy" ]; then
    echo "$NEW is healthy"
    break
  fi

  sleep 2
done

if [ "$STATUS" != "healthy" ]; then
  echo "Health check failed for $NEW"
  docker logs $NEW
  exit 1
fi

# =========================================
# 8️⃣ Ensure nginx is ready
# =========================================
echo "Ensuring nginx is ready..."

for i in {1..10}; do
  if docker exec nginx nginx -t >/dev/null 2>&1; then
    echo "nginx is ready"
    break
  fi
  echo "Waiting for nginx..."
  sleep 2
done

# =========================================
# 9️⃣ Switch traffic
# =========================================
echo "Switching traffic to $NEW..."

cat <<EOF > $UPSTREAM_FILE
upstream fastapi_app {
    server $NEW:8080;
}
EOF

docker exec nginx nginx -s reload || {
  echo "Nginx reload failed"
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
echo "Stopping old container: $OLD"
docker compose stop $OLD

echo "=============================="
echo "Deployment Successful 🚀"
echo "Now LIVE: $NEW"
echo "=============================="