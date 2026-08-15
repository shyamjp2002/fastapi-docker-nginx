import redis

REDIS_HOST = "redis"
REDIS_PORT = 6379
REDIS_TIMEOUT_SECONDS = 5

redis_client = redis.Redis(
    host=REDIS_HOST,
    port=REDIS_PORT,
    decode_responses=True,
    socket_connect_timeout=REDIS_TIMEOUT_SECONDS,
    socket_timeout=REDIS_TIMEOUT_SECONDS,
)


def error_response(exc: Exception) -> dict:
    return {"error": str(exc)}


def redis_health() -> dict:
    try:
        redis_client.ping()
        return {"status": "ok"}
    except Exception as exc:
        return {"status": "error", **error_response(exc)}
