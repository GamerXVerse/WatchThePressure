import {verifyFirebaseToken} from "../firebase-token.js";
import {educate, questionFrom} from "../education.js";

const maxBodyBytes = 2048;

function reply(status, data, headers = {}) {
  return Response.json(data, {status, headers: {"Cache-Control": "no-store", ...headers}});
}

async function readQuestion(request) {
  const reader = request.body?.getReader();
  if (!reader) return null;
  let total = 0;
  let json = "";
  const decoder = new TextDecoder("utf-8", {fatal: true});
  try {
    for (;;) {
      const {done, value} = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > maxBodyBytes) {
        await reader.cancel();
        return null;
      }
      json += decoder.decode(value, {stream: true});
    }
    return questionFrom(JSON.parse(json + decoder.decode()));
  } catch {
    return null;
  } finally {
    reader.releaseLock();
  }
}

export function makeHandler({
  verify = verifyFirebaseToken,
  answer = question => educate(question, {
    key: process.env.GROQ_API_KEY,
    model: process.env.GUIDANCE_GROQ_MODEL || "openai/gpt-oss-20b",
  }),
  ready = () => process.env.GUIDANCE_FIREWALL_READY === "1",
} = {}) {
  return async request => {
    if (request.method !== "POST") return reply(405, {error: "Method not allowed."}, {Allow: "POST"});
    const token = request.headers.get("authorization")?.match(/^Bearer ([A-Za-z0-9_.-]{1,8192})$/i)?.[1];
    if (!token) return reply(401, {error: "Sign in to use Guidance."});
    try {
      const user = await verify(token);
      if (!user.uid || user.firebase?.sign_in_provider === "anonymous") {
        return reply(401, {error: "Sign in to use Guidance."});
      }
    } catch {
      return reply(401, {error: "Sign in to use Guidance."});
    }
    if (!request.headers.get("content-type")?.toLowerCase().match(/^application\/json(?:\s*;|$)/)) {
      return reply(415, {error: "JSON required."});
    }
    const question = await readQuestion(request);
    if (!question) return reply(400, {error: "Enter a general question up to 300 characters."});
    // Enable only after the project's Vercel IP rate-limit rule has been published.
    if (!ready()) return reply(503, {error: "Guidance is unavailable right now."});
    try {
      return reply(200, await answer(question));
    } catch {
      return reply(503, {error: "Guidance is unavailable right now."});
    }
  };
}

export default {fetch: makeHandler()};
