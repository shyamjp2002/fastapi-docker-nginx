# fastapi-docker-nginx

This repository shows a production-style FastAPI setup using Docker, Nginx, and Redis, with a simple blue-green deployment flow.

At a high level:
- FastAPI serves API endpoints
- Redis is used by the app for read/write checks
- Nginx receives incoming HTTP traffic and forwards it to the active FastAPI container
- Two app containers (`fastapi_blue` and `fastapi_green`) allow switching traffic with minimal downtime

## Tech Stack

- FastAPI
- Uvicorn
- Redis
- Nginx
- Docker + Docker Compose

## How It Works

1. A request hits Nginx on port `80`.
2. Nginx proxies the request to the upstream target defined in `nginx/upstream.conf`.
3. The upstream points to either `fastapi_blue:8080` or `fastapi_green:8080`.
4. FastAPI handles the request and may interact with Redis.
5. The response is returned through Nginx to the client.

This setup lets you deploy a new version to the inactive color (blue/green), verify health, then switch traffic safely.

## Project Structure

```text
.
├── app/
│   ├── app.py
│   ├── main.py
│   └── requirements.txt
├── nginx/
│   ├── nginx.conf
│   └── upstream.conf
├── scripts/
│   └── deploy.sh
├── Dockerfile
├── docker-compose.yml
└── .env
```

## Environment Variables

Create or update `.env` in the project root.  
`docker-compose.yml` reads this value to decide which image both app containers run.

```env
FASTAPI_IMAGE=<your-docker-image>
```

## Run with Docker Compose

From the project root, start all services:

```bash
docker compose up -d
```

What starts:
- `nginx` on port `80`
- `redis` for app data operations
- `fastapi_blue` (app container)
- `fastapi_green` (app container)

Verify containers:

```bash
docker compose ps
```

Try the app:
- App/API via Nginx: `http://localhost`
- Health check: `http://localhost/api/health`
- Test endpoint: `http://localhost/api/test`

See logs if needed:

```bash
docker compose logs -f nginx fastapi_blue fastapi_green redis
```

Stop everything and remove containers:

```bash
docker compose down
```

## API Endpoints

- `GET /api/health`  
  Returns app health and verifies Redis connection (`ping`).

- `GET /api/redis/health`  
  Dedicated Redis health endpoint.

- `GET /api/test`  
  Writes `Hello World!` into Redis and reads it back to confirm read/write behavior.

## Local Development (Without Docker)

1. Create a virtual environment and install dependencies:

```bash
cd app
python -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

2. Run the app:

```bash
uvicorn app:app --host 0.0.0.0 --port 8000 --reload
```

3. Open API docs:

- Swagger UI: `http://localhost:8000/docs`
- ReDoc: `http://localhost:8000/redoc`

Important note: in local mode, the Redis host in `app/app.py` is `redis` (Docker service name).  
If you run Redis directly on your machine, change it to `localhost` or your Redis host.

## Tests

Install the dev dependencies and run the suite from the project root:

```bash
pip install -r app/requirements-dev.txt
pytest
```

`pytest.ini` enables coverage reporting for `app/`. Redis is faked (`fakeredis`), so no
running Redis or Docker is required.

## Blue-Green Deployment Script

The deployment script (`scripts/deploy.sh`) performs a safe rollout:
- Detects the active environment (`fastapi_blue` or `fastapi_green`) from `active_env.txt`
- Chooses the inactive environment as the next deployment target
- Pulls the latest image for that target
- Recreates the target container and waits for Docker health check
- Updates `nginx/upstream.conf` to route traffic to the new target
- Reloads Nginx
- Updates `active_env.txt`
- Stops the old container

Run:

```bash
chmod +x scripts/deploy.sh
./scripts/deploy.sh
```

### Prerequisites for `deploy.sh`

- Docker and Docker Compose v2 installed
- AWS CLI configured
- ECR login permissions for the configured registry/region
- `FASTAPI_IMAGE` set in `.env`

If your AWS region or ECR registry differs, update the login line inside `scripts/deploy.sh`.

## Quick Troubleshooting

- `docker compose up` fails with missing image  
  Ensure `FASTAPI_IMAGE` in `.env` points to a valid, pullable image.

- Health check keeps failing  
  Check app logs with `docker compose logs -f fastapi_blue fastapi_green`.

- Nginx does not route requests  
  Validate config with `docker exec nginx nginx -t` and inspect `nginx/upstream.conf`.

- Redis connection errors  
  Confirm Redis is healthy: `docker compose ps` and `docker compose logs -f redis`.

## Notes

- Docker health check in the `Dockerfile` calls `http://localhost:8080/api/health`.
- Nginx upstream target is controlled by `nginx/upstream.conf`.
