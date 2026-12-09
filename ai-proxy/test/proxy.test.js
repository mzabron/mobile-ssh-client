import assert from "node:assert/strict";
import { afterEach, test } from "node:test";

import worker from "../src/index.js";

const env = { APP_TOKEN: "app-token", GEMINI_API_KEY: "gemini-key" };
const realFetch = globalThis.fetch;
let calls = [];

function mockUpstream(status = 200, body = { ok: true }) {
  calls = [];
  globalThis.fetch = async (url, init) => {
    calls.push({ url, init });
    return new Response(JSON.stringify(body), {
      status,
      headers: { "Content-Type": "application/json", "X-Secret": "x" },
    });
  };
}

function req(path, { method = "GET", token = "app-token", body } = {}) {
  const headers = token ? { Authorization: `Bearer ${token}` } : {};
  return new Request(`https://proxy.example${path}`, { method, headers, body });
}

afterEach(() => {
  globalThis.fetch = realFetch;
});

test("rejects requests without the app token", async () => {
  mockUpstream();
  const res = await worker.fetch(req("/models", { token: "" }), env);
  assert.equal(res.status, 401);
  assert.equal(calls.length, 0);
});

test("rejects a wrong app token", async () => {
  mockUpstream();
  const res = await worker.fetch(req("/models", { token: "app-tokem" }), env);
  assert.equal(res.status, 401);
  assert.equal(calls.length, 0);
});

test("forwards chat completions with the Gemini key", async () => {
  mockUpstream(200, { choices: [] });
  const body = JSON.stringify({ model: "gemini-flash-latest", messages: [] });
  const res = await worker.fetch(
    req("/chat/completions", { method: "POST", body }),
    env,
  );
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { choices: [] });
  assert.equal(
    calls[0].url,
    "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions",
  );
  assert.equal(calls[0].init.headers.Authorization, "Bearer gemini-key");
  assert.equal(new TextDecoder().decode(calls[0].init.body), body);
  assert.equal(res.headers.get("X-Secret"), null);
});

test("forwards the model list", async () => {
  mockUpstream(200, { data: [] });
  const res = await worker.fetch(req("/models/"), env);
  assert.equal(res.status, 200);
  assert.equal(
    calls[0].url,
    "https://generativelanguage.googleapis.com/v1beta/openai/models",
  );
});

test("passes upstream errors through", async () => {
  mockUpstream(429, { error: { message: "quota" } });
  const res = await worker.fetch(
    req("/chat/completions", { method: "POST", body: "{}" }),
    env,
  );
  assert.equal(res.status, 429);
});

test("blocks other paths and methods", async () => {
  mockUpstream();
  assert.equal((await worker.fetch(req("/files"), env)).status, 404);
  assert.equal((await worker.fetch(req("/chat/completions"), env)).status, 405);
  assert.equal(calls.length, 0);
});

test("rejects oversized bodies", async () => {
  mockUpstream();
  const body = "x".repeat(600 * 1024);
  const res = await worker.fetch(
    req("/chat/completions", { method: "POST", body }),
    env,
  );
  assert.equal(res.status, 413);
  assert.equal(calls.length, 0);
});

test("reports a missing Gemini key", async () => {
  mockUpstream();
  const res = await worker.fetch(req("/models"), { APP_TOKEN: "app-token" });
  assert.equal(res.status, 503);
});
