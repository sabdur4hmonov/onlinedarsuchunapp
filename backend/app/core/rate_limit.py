import asyncio
import time
from collections import defaultdict, deque
from hashlib import sha256
from uuid import uuid4

from redis.exceptions import RedisError

from app.core.config import get_settings
from app.core.errors import api_error
from app.core.redis_client import redis_client

# Redis TIME supplies the shared clock and EVAL applies all updates atomically.
# https://redis.io/docs/latest/develop/use-cases/rate-limiter/
_SLIDING_WINDOW = """
local clock = redis.call('TIME')
local now = tonumber(clock[1]) * 1000 + math.floor(tonumber(clock[2]) / 1000)
local window = tonumber(ARGV[1])
local maximum = tonumber(ARGV[2])
local allowed = 1
for _, key in ipairs(KEYS) do
    redis.call('ZREMRANGEBYSCORE', key, '-inf', now - window)
    if redis.call('ZCARD', key) >= maximum then
        allowed = 0
    else
        redis.call('ZADD', key, now, ARGV[3])
        redis.call('PEXPIRE', key, window)
    end
end
return allowed
"""


class SlidingWindowRateLimiter:
    """Limit requests using Redis or the local sliding window."""

    def __init__(self, max_attempts: int, window_seconds: int, *, namespace: str = "default") -> None:
        self.namespace = namespace
        self.max_attempts = max_attempts
        self.window_seconds = window_seconds
        self._hits: dict[str, deque[float]] = defaultdict(deque)
        self._lock = asyncio.Lock()

    async def hit(self, *keys: str) -> bool:
        """Registers one attempt for every key. Returns False if any key is over the limit."""
        url = get_settings().redis_url
        if url and keys:
            redis_keys = [f"online-dars:rate:{self.namespace}:{sha256(key.encode()).hexdigest()}"
                          for key in dict.fromkeys(keys)]
            try:
                return bool(await redis_client(url).eval(
                    _SLIDING_WINDOW, len(redis_keys), *redis_keys,
                    self.window_seconds * 1000, self.max_attempts, uuid4().hex,
                ))
            except (RedisError, ValueError):
                raise api_error(503, "rate_limit_unavailable", "Xizmat vaqtincha band. Qayta urinib ko'ring") from None
        now = time.monotonic()
        async with self._lock:
            allowed = True
            for key in keys:
                hits = self._hits[key]
                while hits and now - hits[0] > self.window_seconds:
                    hits.popleft()
                if len(hits) >= self.max_attempts:
                    allowed = False
                else:
                    hits.append(now)
            return allowed

    def reset(self) -> None:
        self._hits.clear()
