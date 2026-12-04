from functools import lru_cache

from redis.asyncio import Redis


@lru_cache(maxsize=1)
def redis_client(url: str) -> Redis:
    # https://redis.io/docs/latest/develop/clients/redis-py/async/
    return Redis.from_url(url, socket_connect_timeout=2, socket_timeout=2)
