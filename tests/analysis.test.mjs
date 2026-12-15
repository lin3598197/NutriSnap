import { test } from "node:test";
import assert from "node:assert/strict";
import worker from "../src/worker.js";
import { analyzePhoto } from "../public/nutrition.js";

const origin = "https://nutrisnap.example";
const png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=";
const meal = { name: "Sushi", kcal: 250, protein: 13, carbs: 35, fat: 6, fiber: 2, items: ["rice"], note: "Estimate" };
const request = (body, headers = {}) => new Request(origin + "/api/analyze", {
  method: "POST", headers: { "content-type": "application/json", ...headers }, body: JSON.stringify(body),
});

test("backend sends only the photo and handles a Workers AI completion", async (t) => {
  const env = { AI: { run: async (_, input) => {
    const parts = input.messages[0].content;
    assert.equal(parts.find(p => p.type === "image_url").image_url.url, "data:image/png;base64," + png);
    return { choices: [{ message: { content: JSON.stringify(meal) } }] };
  } } };
  t.mock.method(globalThis, "fetch", async (url, options) => {
    assert.equal(url, "/api/analyze");
    assert.deepEqual(JSON.parse(options.body), { image: png });
    assert.deepEqual(options.headers, { "content-type": "application/json" });
    return worker.fetch(new Request(origin + url, options), env);
  });
  assert.deepEqual(await analyzePhoto(png, { aiMode: "backend" }, "unused-key"), meal);
});

test("BYOK requires a key, targets only Anthropic and never falls back", async (t) => {
  const settings = { aiMode: "byok", model: "selected-model" };
  const mock = t.mock.method(globalThis, "fetch", async (url, options) => {
    assert.equal(url, "https://api.anthropic.com/v1/messages");
    assert.equal(options.headers["x-api-key"], "test-only");
    assert.equal(options.redirect, "error");
    assert.equal(JSON.parse(options.body).model, "selected-model");
    return Response.json({ content: [{ type: "text", text: JSON.stringify(meal) }] });
  });
  await assert.rejects(analyzePhoto("photo", settings, ""), /key/);
  assert.equal(mock.mock.callCount(), 0);
  assert.deepEqual(await analyzePhoto("photo", settings, "test-only"), meal);
  mock.mock.mockImplementation(async () => new Response(null, {status: 401}));
  await assert.rejects(analyzePhoto("photo", settings, "test-only"), /Anthropic/);
  assert.equal(mock.mock.callCount(), 2);
});

test("rejects invalid photos, cross-site calls and excess traffic before inference", async () => {
  let calls = 0;
  const env = { AI: { run: () => { calls++; } }, ANALYSIS_LIMIT: { limit: async () => ({ success: false }) } };
  for (const [req, status] of [
    [request(null), 400],
    [request({ image: "invalid" }), 400],
    [request({ image: "a".repeat(5_001_025) }), 413],
    [request({ image: png }, { origin: "https://other.example" }), 403],
    [request({ image: png }), 429],
  ]) assert.equal((await worker.fetch(req, env)).status, status);
  assert.equal(calls, 0);
});

test("non-food and malformed model output are never logged as meals", async () => {
  for (const [value, status] of [[{error: "Not food"}, 422], [{...meal, kcal: -1}, 502], ["invalid", 502]]) {
    const env = { AI: { run: async () => ({ response: value }) } };
    const result = await worker.fetch(request({ image: png }), env);
    assert.equal(result.status, status);
    assert.ok((await result.json()).error);
  }
});
