import { createServer } from "node:http";
import { createHash, randomUUID, timingSafeEqual } from "node:crypto";
import { existsSync, readFileSync, renameSync, writeFileSync } from "node:fs";

// 시계의 메모리와 화면이 작으므로 길이를 서버에서 제한한다.
const LIMITS = { prompt: 500, answer: 200, status: 60 };
const MAX_BODY = 8 * 1024;
const MAX_REQUESTS = 50;

class HttpError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

const sha = (s) => createHash("sha256").update(s).digest();

function authorize(req, token) {
  const given = (req.headers.authorization ?? "").replace(/^Bearer /, "");
  if (!timingSafeEqual(sha(given), sha(token))) throw new HttpError(401, "unauthorized");
}

async function readText(req, limit) {
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > MAX_BODY) throw new HttpError(413, "body too large");
    chunks.push(chunk);
  }
  let text;
  try {
    text = JSON.parse(Buffer.concat(chunks).toString("utf8"))?.text;
  } catch {
    throw new HttpError(400, "invalid JSON");
  }
  if (typeof text !== "string" || !text.trim()) throw new HttpError(400, "text is required");
  text = text.trim();
  if ([...text].length > limit) throw new HttpError(400, `text must be at most ${limit} characters`);
  return text;
}

function openStore(file) {
  const data = file && existsSync(file)
    ? JSON.parse(readFileSync(file, "utf8"))
    : { requests: [], status: { text: "", updatedAt: null } };
  return {
    data,
    save() {
      if (!file) return;
      writeFileSync(`${file}.tmp`, JSON.stringify(data), { mode: 0o600 });
      renameSync(`${file}.tmp`, file);
    },
  };
}

function openapi(publicUrl) {
  const body = (max) => ({
    required: true,
    content: {
      "application/json": {
        schema: {
          type: "object",
          required: ["text"],
          properties: { text: { type: "string", minLength: 1, maxLength: max } },
        },
      },
    },
  });
  const ok = { 200: { description: "OK" } };
  return {
    openapi: "3.1.0",
    info: { title: "Garmin Watch Relay", version: "0.1.0" },
    servers: [{ url: publicUrl }],
    security: [{ token: [] }],
    components: { securitySchemes: { token: { type: "http", scheme: "bearer" } } },
    paths: {
      "/v1/requests": {
        get: {
          operationId: "listPendingRequests",
          summary: "List unanswered requests the owner sent from their watch. Read-only.",
          responses: ok,
        },
      },
      "/v1/requests/{id}/answer": {
        post: {
          operationId: "answerRequest",
          summary: `Send the answer to the watch. Plain text, at most ${LIMITS.answer} characters. Each request can be answered once.`,
          parameters: [{ name: "id", in: "path", required: true, schema: { type: "string" } }],
          requestBody: body(LIMITS.answer),
          responses: { ...ok, 409: { description: "Already answered" } },
        },
      },
      "/v1/status": {
        put: {
          operationId: "setWatchFaceStatus",
          summary: `Replace the single line shown on the watch face. Plain text, at most ${LIMITS.status} characters.`,
          requestBody: body(LIMITS.status),
          responses: ok,
        },
      },
    },
  };
}

const llmsTxt = (publicUrl) => `# Garmin Watch Relay

Connects the owner's Garmin watch to their agent. API description: ${publicUrl}/openapi.json
Authenticate with "Authorization: Bearer <token>".

1. GET /v1/requests returns pending requests, oldest first.
2. Handle each one, then POST /v1/requests/{id}/answer with {"text": "..."}.
   At most ${LIMITS.answer} characters, plain text, no Markdown. Answer in the language of the request.
3. PUT /v1/status with {"text": "..."} changes the one line on the watch face (at most ${LIMITS.status} characters).

The watch cannot show a confirmation. If a request would spend money, send a message
or delete something, confirm with the owner in chat first and answer "Check the Muse app".
`;

export function createRelay({ watchToken, museToken, publicUrl, dataFile }) {
  if (!watchToken || !museToken || watchToken.length < 32 || museToken.length < 32) {
    throw new Error("WATCH_TOKEN and MUSE_TOKEN must each be at least 32 characters");
  }
  if (watchToken === museToken) throw new Error("WATCH_TOKEN and MUSE_TOKEN must differ");
  if (!publicUrl) throw new Error("PUBLIC_URL is required");
  publicUrl = publicUrl.replace(/\/+$/, "");

  const store = openStore(dataFile);
  const { data } = store;
  const find = (id) => {
    const found = data.requests.find((r) => r.id === id);
    if (!found) throw new HttpError(404, "not found");
    return found;
  };
  const forWatch = ({ id, status, answer }) => ({ id, status, answer });

  async function handle(req) {
    const { pathname } = new URL(req.url, "http://relay");
    const route = `${req.method} ${pathname}`;

    if (route === "GET /health") return { ok: true };
    if (route === "GET /openapi.json") return openapi(publicUrl);
    if (route === "GET /llms.txt" || route === "GET /") return llmsTxt(publicUrl);

    if (pathname.startsWith("/watch/")) {
      authorize(req, watchToken);
      if (route === "GET /watch/status") return data.status;
      if (route === "POST /watch/requests") {
        const prompt = await readText(req, LIMITS.prompt);
        const item = {
          id: randomUUID(), prompt, status: "pending", answer: "", createdAt: new Date().toISOString(),
        };
        data.requests.push(item);
        data.requests.splice(0, data.requests.length - MAX_REQUESTS);
        store.save();
        return forWatch(item);
      }
      const match = pathname.match(/^\/watch\/requests\/([\w-]+)$/);
      if (match && req.method === "GET") return forWatch(find(match[1]));
    }

    if (pathname.startsWith("/v1/")) {
      authorize(req, museToken);
      if (route === "GET /v1/requests") {
        return {
          requests: data.requests
            .filter((r) => r.status === "pending")
            .map(({ id, prompt, createdAt }) => ({ id, prompt, createdAt })),
        };
      }
      if (route === "PUT /v1/status") {
        const text = await readText(req, LIMITS.status);
        data.status = { text, updatedAt: new Date().toISOString() };
        store.save();
        return data.status;
      }
      const match = pathname.match(/^\/v1\/requests\/([\w-]+)\/answer$/);
      if (match && req.method === "POST") {
        const answer = await readText(req, LIMITS.answer);
        const item = find(match[1]);
        if (item.status !== "pending") throw new HttpError(409, "already answered");
        Object.assign(item, { answer, status: "done" });
        store.save();
        return forWatch(item);
      }
    }
    throw new HttpError(404, "not found");
  }

  return createServer(async (req, res) => {
    let status = 200;
    let body;
    try {
      body = await handle(req);
    } catch (err) {
      status = err instanceof HttpError ? err.status : 500;
      if (status === 500) console.error(err);
      body = { error: status === 500 ? "internal error" : err.message };
    }
    const text = typeof body === "string";
    res.writeHead(status, {
      "content-type": text ? "text/plain; charset=utf-8" : "application/json; charset=utf-8",
      "cache-control": "no-store",
    });
    res.end(text ? body : JSON.stringify(body));
  });
}
