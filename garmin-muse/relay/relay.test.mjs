import assert from "node:assert/strict";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { createRelay } from "./relay.mjs";

const watchToken = "w".repeat(32);
const museToken = "m".repeat(32);

async function start(t, dataFile) {
  const server = createRelay({ watchToken, museToken, publicUrl: "https://relay.test/", dataFile });
  await new Promise((r) => server.listen(0, r));
  t.after(() => server.close());
  return async (method, path, token, body) => {
    const res = await fetch(`http://127.0.0.1:${server.address().port}${path}`, {
      method,
      headers: token ? { authorization: `Bearer ${token}` } : {},
      body: body && JSON.stringify(body),
    });
    return { status: res.status, body: await res.json() };
  };
}

test("watch request is answered by Muse and survives a restart", async (t) => {
  const file = join(mkdtempSync(join(tmpdir(), "relay-")), "data.json");
  const call = await start(t, file);
  const { body: sent } = await call("POST", "/watch/requests", watchToken, { text: "오늘 일정" });
  assert.equal(sent.status, "pending");

  const { body: list } = await call("GET", "/v1/requests", museToken);
  assert.deepEqual(list.requests.map((r) => r.prompt), ["오늘 일정"]);

  const answer = `/v1/requests/${sent.id}/answer`;
  assert.equal((await call("POST", answer, museToken, { text: "3시 회의" })).status, 200);
  assert.equal((await call("POST", answer, museToken, { text: "again" })).status, 409);

  const restarted = await start(t, file);
  const { body: result } = await restarted("GET", `/watch/requests/${sent.id}`, watchToken);
  assert.deepEqual(result, { id: sent.id, status: "done", answer: "3시 회의" });
  assert.equal((await restarted("GET", "/v1/requests", museToken)).body.requests.length, 0);
});

test("Muse sets the watch face line", async (t) => {
  const call = await start(t);
  await call("PUT", "/v1/status", museToken, { text: "3시 회의" });
  assert.equal((await call("GET", "/watch/status", watchToken)).body.text, "3시 회의");
});

test("each token only opens its own side", async (t) => {
  const call = await start(t);
  assert.equal((await call("GET", "/v1/requests")).status, 401);
  assert.equal((await call("GET", "/v1/requests", watchToken)).status, 401);
  assert.equal((await call("GET", "/watch/status", museToken)).status, 401);
});

test("rejects bad input", async (t) => {
  const call = await start(t);
  assert.equal((await call("PUT", "/v1/status", museToken, { text: "가".repeat(61) })).status, 400);
  assert.equal((await call("POST", "/watch/requests", watchToken, { text: " " })).status, 400);
  assert.equal((await call("POST", "/watch/requests", watchToken, { text: "a".repeat(9000) })).status, 413);
  assert.equal((await call("GET", "/watch/requests/none", watchToken)).status, 404);
  assert.throws(() => createRelay({ watchToken: "short", museToken, publicUrl: "x" }));
});

test("OpenAPI document is public and lists the Muse operations", async (t) => {
  const call = await start(t);
  const { body } = await call("GET", "/openapi.json");
  assert.equal(body.servers[0].url, "https://relay.test");
  assert.equal(Object.keys(body.paths).length, 3);
});
