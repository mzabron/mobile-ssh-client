const UPSTREAM = "https://generativelanguage.googleapis.com/v1beta/openai/";

const ROUTES = {
  "/chat/completions": "POST",
  "/models": "GET",
};

const MAX_BODY_BYTES = 512 * 1024;

function json(status, message) {
  return new Response(JSON.stringify({ error: { message } }), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

function sameToken(given, expected) {
  if (!expected || given.length !== expected.length) return false;
  let diff = 0;
  for (let i = 0; i < given.length; i++) {
    diff |= given.charCodeAt(i) ^ expected.charCodeAt(i);
  }
  return diff === 0;
}

export default {
  async fetch(request, env) {
    const path = new URL(request.url).pathname.replace(/\/+$/, "");
    const method = ROUTES[path];
    if (!method) return json(404, "Not found");
    if (request.method !== method) return json(405, "Method not allowed");

    const auth = request.headers.get("Authorization") ?? "";
    const token = auth.startsWith("Bearer ") ? auth.slice(7) : "";
    if (!sameToken(token, env.APP_TOKEN)) return json(401, "Invalid app token");

    if (!env.GEMINI_API_KEY) return json(503, "The AI proxy is not configured");

    const init = {
      method,
      headers: {
        Authorization: `Bearer ${env.GEMINI_API_KEY}`,
        "Content-Type": "application/json",
      },
    };
    if (method === "POST") {
      const body = await request.arrayBuffer();
      if (body.byteLength > MAX_BODY_BYTES) {
        return json(413, "The request is too large");
      }
      init.body = body;
    }

    const upstream = await fetch(UPSTREAM + path.slice(1), init);
    return new Response(upstream.body, {
      status: upstream.status,
      headers: {
        "Content-Type":
          upstream.headers.get("Content-Type") ?? "application/json",
      },
    });
  },
};
