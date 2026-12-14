// Cloudflare Worker: serves the static app (./public) and proxies photo analysis
// to the Anthropic API so the API key stays on the server (secret ANTHROPIC_API_KEY).
const MODEL = "claude-sonnet-5-5";
const MAX_IMAGE_B64 = 5_000_000; // ~3.7 MB image

const PROMPT = `You are a nutritionist. Analyze this food photo and estimate the nutrition of ONE serving. Output JSON only, no other text:
{"name":"dish name (English)","items":["ingredient1","ingredient2"],"kcal":number,"protein":grams,"carbs":grams,"fat":grams,"fiber":grams,"note":"one-sentence nutrition comment (English)"}
If the photo is not food, return {"error":"Not food"}.`;

const json = (obj, status = 200) =>
  new Response(JSON.stringify(obj), { status, headers: { "content-type": "application/json" } });

async function analyze(request, env) {
  if (!env.ANTHROPIC_API_KEY) return json({ error: "Server is missing ANTHROPIC_API_KEY" }, 500);
  let body;
  try { body = await request.json(); } catch { return json({ error: "Invalid JSON" }, 400); }
  const image = typeof body.image === "string" ? body.image.replace(/^data:image\/\w+;base64,/, "") : "";
  if (!image) return json({ error: "Missing image" }, 400);
  if (image.length > MAX_IMAGE_B64) return json({ error: "Image too large" }, 413);

  const r = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "x-api-key": env.ANTHROPIC_API_KEY,
      "anthropic-version": "2023-06-01",
    },
    body: JSON.stringify({
      model: MODEL,
      max_tokens: 600,
      messages: [{ role: "user", content: [
        { type: "image", source: { type: "base64", media_type: "image/jpeg", data: image } },
        { type: "text", text: PROMPT },
      ] }],
    }),
  });
  if (!r.ok) return json({ error: `Upstream error ${r.status}` }, 502);
  const data = await r.json();
  const text = (data.content || []).map((b) => b.text || "").join("");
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
