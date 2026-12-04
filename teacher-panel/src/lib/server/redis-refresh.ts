import { createCipheriv, createDecipheriv, createHash, randomBytes, randomUUID } from "node:crypto";
import { setTimeout as delay } from "node:timers/promises";
import { createClient } from "redis";

import type { RefreshResult } from "./session";

const WAIT_MS = 12_000;
const LEASE_MS = 25_000;
const SHARE_MS = 60_000;

type Client = ReturnType<typeof newClient>;
const shared = globalThis as typeof globalThis & { onlineDarsRefreshRedis?: Promise<Client> };

// https://redis.io/docs/latest/develop/clients/nodejs/produsage/
function newClient(url: string) {
  return createClient({
    url,
    disableOfflineQueue: true,
    socket: { connectTimeout: 1500, reconnectStrategy: (tries) => tries < 1 ? 100 : false },
  });
}

function connection(url: string): Promise<Client> {
  if (shared.onlineDarsRefreshRedis) return shared.onlineDarsRefreshRedis;
  const client = newClient(url);
  client.on("error", () => {
    if (!client.isOpen) delete shared.onlineDarsRefreshRedis;
  });
  const ready = client.connect().then(() => client);
  shared.onlineDarsRefreshRedis = ready;
  ready.catch(() => {
    if (shared.onlineDarsRefreshRedis === ready) delete shared.onlineDarsRefreshRedis;
  });
  return ready;
}

function encode(result: RefreshResult | "unavailable", key: Buffer): string {
  const nonce = randomBytes(12);
  const cipher = createCipheriv("aes-256-gcm", key, nonce);
  const payload = Buffer.concat([cipher.update(JSON.stringify(result)), cipher.final()]);
  return Buffer.concat([nonce, cipher.getAuthTag(), payload]).toString("base64url");
}

function decode(value: string, key: Buffer): RefreshResult {
  const data = Buffer.from(value, "base64url");
  const cipher = createDecipheriv("aes-256-gcm", key, data.subarray(0, 12));
  cipher.setAuthTag(data.subarray(12, 28));
  const result: RefreshResult | "unavailable" = JSON.parse(
    Buffer.concat([cipher.update(data.subarray(28)), cipher.final()]).toString("utf8"),
  );
  if (result === "unavailable") throw new Error("Refresh status unavailable");
  return result;
}

// Commit the shared result and release the lock only for the current lock owner.
// https://redis.io/docs/latest/develop/use-cases/cache-aside/php/
const COMPLETE = `
if redis.call("GET", KEYS[1]) ~= ARGV[1] then return 0 end
redis.call("SET", KEYS[2], ARGV[2], "PX", ARGV[3])
redis.call("DEL", KEYS[1])
return 1
`;

export async function coordinatedRefresh(
  url: string, identifier: string, previousToken: string, rotate: () => Promise<RefreshResult>,
): Promise<RefreshResult> {
  const client = await connection(url);
  const lock = "online-dars:refresh:lock:" + identifier;
  const resultKey = "online-dars:refresh:result:" + identifier;
  const owner = randomUUID();
  // Redis only sees encrypted bearer credentials. The secret is derived from the caller's old token.
  const key = createHash("sha256").update("online-dars:refresh:v1:").update(previousToken).digest();
  const until = Date.now() + WAIT_MS;
  const options = client.withCommandOptions({ abortSignal: AbortSignal.timeout(LEASE_MS - 1_000) });

  while (Date.now() < until) {
    const existing = await options.get(resultKey);
    if (existing) return decode(existing, key);
    // https://redis.io/docs/latest/manual/patterns/distributed-locks/
    if (await options.set(lock, owner, { NX: true, PX: LEASE_MS })) {
      let result: RefreshResult | "unavailable" = "unavailable";
      try {
        const cached = await options.get(resultKey);
        result = cached ? decode(cached, key) : await rotate();
      } finally {
        const committed = await options.eval(COMPLETE, {
          keys: [lock, resultKey],
          arguments: [owner, encode(result, key), String(result === "unavailable" ? LEASE_MS : SHARE_MS)],
        });
        if (!committed) throw new Error("Refresh lease expired");
      }
      return result;
    }
    await delay(90);
  }
  throw new Error("Refresh coordination timed out");
}
