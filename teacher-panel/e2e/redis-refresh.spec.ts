import { expect, test } from "@playwright/test";
import { randomUUID } from "node:crypto";
import { setTimeout as delay } from "node:timers/promises";

import { coordinatedRefresh } from "../src/lib/server/redis-refresh";

test("Redis shares a single rotation result across callers", async () => {
  const url = process.env.TEST_REDIS_URL;
  test.skip(!url, "TEST_REDIS_URL is not configured");
  const identifier = randomUUID();
  const token = randomUUID();
  let calls = 0;
  const result = { access_token: randomUUID(), refresh_token: randomUUID(), expires_in: 60 };
  const rotate = async () => {
    calls += 1;
    await delay(200);
    return result;
  };
  const results = await Promise.all(Array.from({ length: 8 }, () => coordinatedRefresh(url!, identifier, token, rotate)));
  expect(calls).toBe(1);
  expect(results).toEqual(Array.from({ length: 8 }, () => result));
});
