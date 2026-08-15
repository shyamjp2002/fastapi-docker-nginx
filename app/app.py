from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from redis_utils import error_response, redis_client, redis_health

app = FastAPI()

origins = ["*"]

app.add_middleware(
    CORSMiddleware,
    allow_origins=origins,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.get("/api/test")
async def test():
    try:
        redis_client.set("message", "Hello World!")
        value = redis_client.get("message")
        return {"message": value}
    except Exception as exc:
        return error_response(exc)


@app.get("/api/health")
async def health():
    return redis_health()


@app.get("/api/redis/health")
async def redis_health_endpoint():
    return redis_health()
