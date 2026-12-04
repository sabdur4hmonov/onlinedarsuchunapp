import { cpSync, existsSync } from "node:fs";
import { fileURLToPath } from "node:url";

// https://nextjs.org/docs/app/api-reference/config/next-config-js/output
const root = new URL("../", import.meta.url);
for (const [source, destination] of [
  ["public", ".next/standalone/public"],
  [".next/static", ".next/standalone/.next/static"],
]) {
  const target = fileURLToPath(new URL(source, root));
  if (existsSync(target)) cpSync(target, fileURLToPath(new URL(destination, root)), { recursive: true });
}
process.env.HOSTNAME = "0.0.0.0";
process.env.PORT = "3100";
await import("../.next/standalone/server.js");
