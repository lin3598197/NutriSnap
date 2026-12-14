// Cloudflare Worker: serves the static app (./public) and runs photo analysis
// with Workers AI (Llama 3.2 Vision) via the AI binding. No API key needed.
const MODEL = "@cf/meta/llama-3.2-11b-vision-instruct";
const MAX_IMAGE_B64 = 5_000_000; // ~3.7 MB image

const PROMPT = `You are a nutritionist. Analyze this food photo and estimate the nutrition of ONE serving. Respond with ONLY a JSON object, no other text:
{"name":"dish name (English)","items":["ingredient1","ingredient2"],"kcal":number,"protein":grams,"carbs":grams,"fat":grams,"fiber":grams,"note":"one-sentence nutrition comment (English)"}
If the photo is not food, return {"error":"Not food"}.`;

const json = (obj, status = 200) =>
  new Response(JSON.stringify(obj), { status, headers: { "content-type": "application/json" } });

async function runModel(env, input) {
  try {
    return await env.AI.run(MODEL, input);
  } catch (e) {
    // First use of Llama 3.2 Vision requires accepting Meta's license once per account.
    if (/agree/i.test(String(e && e.message))) {
      await env.AI.run(MODEL, { prompt: "agree" });
      return await env.AI.run(MODEL, input);
    }
    throw e;
  }
}

async function analyze(request, env) {
  if (!env.AI) return json({ error: "Workers AI binding (AI) is not configured" }, 500);
  let body;
  try { body = await request.json(); } catch { return json({ error: "Invalid JSON" }, 400); }
  const b64 = typeof body.image === "string" ? body.image.replace(/^data:image\/\w+;base64,/, "") : "";
  if (!b64) return json({ error: "Missing image" }, 400);
  if (b64.length > MAX_IMAGE_B64) return json({ error: "Image too large" }, 413);

  let bytes;
  try { bytes = Uint8Array.from(atob(b64), (c) => c.charCodeAt(0)); } catch { return json({ error: "Invalid image" }, 400); }

  let result;
  try {
    result = await runModel(env, { prompt: PROMPT, image: Array.from(bytes), max_tokens: 600 });
  } catch (e) {
    return json({ error: "AI error: " + String((e && e.message) || e).slice(0, 200) }, 502);
  }
  const text = typeof result.response === "string" ? result.response : JSON.stringify(result.response || "");
  const m = text.match(/\{[\s\S]*\}/);
  if (!m) return json({ error: "Could not parse model response" }, 502);
  try { return json(JSON.parse(m[0])); } catch { return json({ error: "Could not parse model response" }, 502); }
}

export default {
  async fetch(request, env) {
    const { pathname } = new URL(request.url);
    if (pathname === "/api/analyze") {
      if (request.method !== "POST") return json({ error: "Method not allowed" }, 405);
      return analyze(request, env);
    }
    return env.ASSETS.fetch(request);
  },
};
