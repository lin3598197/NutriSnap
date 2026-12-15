import { parseNutrition, photoPrompt } from "../public/nutrition.js";

const MODEL = "@cf/google/gemma-4-26b-a4b-it";
const MAX_IMAGE_B64 = 5_000_000;
const MAX_BODY = MAX_IMAGE_B64 + 1024;

function error(message, status, headers) {
  return Response.json({ error: message }, {
    status, headers: { "Cache-Control": "no-store", ...headers },
  });
}

async function readPhoto(request) {
  if (!request.body) return error("Missing image", 400);
  if (!/^application\/json(?:;|$)/i.test(request.headers.get("content-type") || "")) {
    return error("Expected JSON", 415);
  }
  if (Number(request.headers.get("content-length")) > MAX_BODY) {
    return error("Image too large", 413);
  }
  // Keep the same limit for clients that stream without Content-Length.
  const chunks = [];
  let total = 0;
  for await (const chunk of request.body) {
    total += chunk.byteLength;
    if (total > MAX_BODY) return error("Image too large", 413);
    chunks.push(chunk);
  }
  const body = await new Response(new Blob(chunks)).json();
  if (typeof body?.image !== "string" || !body.image) return error("Missing image", 400);
  const data = body.image.replace(/^data:image\/(jpeg|png|webp);base64,/i, "");
  if (data.length > MAX_IMAGE_B64) return error("Image too large", 413);
  if (data.length < 16 || data.length % 4 || /[^A-Za-z0-9+/=]/.test(data) || data.slice(0, -2).includes("=")) {
    return error("Invalid image", 400);
  }
  const head = atob(data.slice(0, 16));
  let mime;
  if (head.startsWith("\xff\xd8\xff")) mime = "image/jpeg";
  if (head.startsWith("\x89PNG\r\n\x1a\n")) mime = "image/png";
  if (head.startsWith("RIFF") && head.slice(8, 12) === "WEBP") mime = "image/webp";
  if (!mime) return error("Choose a JPEG, PNG or WebP image.", 400);
  return "data:" + mime + ";base64," + data;
}

async function analyze(request, env) {
  if (!env.AI) return error("Photo analysis is unavailable.", 503);
  let image;
  try {
    image = await readPhoto(request);
  } catch {
    return error("Invalid request", 400);
  }
  if (image instanceof Response) return image;

  const key = request.headers.get("CF-Connecting-IP") || "local";
  if (env.ANALYSIS_LIMIT && !(await env.ANALYSIS_LIMIT.limit({ key })).success) {
    return error("Too many photos. Try again in a minute.", 429, { "Retry-After": "60" });
  }
  let result;
  try {
    result = await env.AI.run(MODEL, {
      messages: [{
        role: "user",
        content: [
          { type: "text", text: photoPrompt },
          { type: "image_url", image_url: { url: image } },
        ],
      }],
      chat_template_kwargs: { enable_thinking: false },
      response_format: { type: "json_object" },
      max_tokens: 600,
      temperature: 0.1,
    });
  } catch {
    return error("Photo analysis is temporarily unavailable. Please try again.", 502);
  }
  try {
    const meal = parseNutrition(result?.choices?.[0]?.message?.content ?? result?.response);
    if (meal.error) return error("No food detected. Try a clearer photo.", 422);
    return Response.json(meal, { headers: { "Cache-Control": "no-store" } });
  } catch {
    return error("Could not read the nutrition estimate. Please try again.", 502);
  }
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/api/analyze") {
      const origin = request.headers.get("Origin");
      if (origin && origin !== url.origin) return error("Origin not allowed", 403);
      if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: { Allow: "POST, OPTIONS" } });
      if (request.method !== "POST") return error("Method not allowed", 405, { Allow: "POST, OPTIONS" });
      return analyze(request, env);
    }
    if (url.pathname.startsWith("/api/") || !env.ASSETS) return error("Not found", 404);
    return env.ASSETS.fetch(request);
  },
};
