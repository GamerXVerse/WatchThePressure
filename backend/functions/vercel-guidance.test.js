import test from "node:test";
import assert from "node:assert/strict";
import {makeHandler} from "./api/guidance.js";

const post = (data, auth = true) => new Request("https://example.test/api/guidance", {
  method: "POST",
  headers: {"Content-Type": "application/json", ...(auth ? {Authorization: "Bearer test-token"} : {})},
  body: JSON.stringify(data),
});
const verify = async () => ({uid: "test-account"});
const unexpected = () => assert.fail("provider must not be called");

test("Vercel route requires a valid Firebase identity", async () => {
  const handler = makeHandler({verify: async () => { throw Error(); }, ready: () => true, answer: unexpected});
  assert.equal((await handler(post({question: "DASH?"}, false))).status, 401);
  assert.equal((await handler(post({question: "DASH?"}))).status, 401);
});
test("Vercel route fails closed before going live and rejects oversized or extra data", async () => {
  const handler = makeHandler({verify, ready: () => false, answer: unexpected});
  assert.equal((await handler(post({question: "What is DASH?"}))).status, 503);
  assert.equal((await handler(post({question: "What is DASH?", profile: {}}))).status, 400);
  assert.equal((await handler(post({question: "x".repeat(20000)}))).status, 400);
});
test("Vercel route forwards the question only and marks the response private", async () => {
  const handler = makeHandler({verify, ready: () => true, answer: async question => {
    assert.equal(question, "What is DASH?");
    return {text: "Educational answer", source: "https://www.heart.org/"};
  }});
  const response = await handler(post({question: " What is DASH? "}));
  assert.equal(response.status, 200);
  assert.equal(response.headers.get("Cache-Control"), "no-store");
  assert.equal((await response.json()).text, "Educational answer");
});

test("Firebase verifier rejects a valid signature issued to another project", async () => {
  const {createLocalJWKSet, exportJWK, generateKeyPair, SignJWT} = await import("jose");
  const {verifyFirebaseToken} = await import("./firebase-token.js");
  const {publicKey, privateKey} = await generateKeyPair("RS256", {extractable: true});
  const keys = createLocalJWKSet({keys: [{...await exportJWK(publicKey), kid: "local-key"}]});
  const now = Math.floor(Date.now() / 1000);
  const sign = (audience, expiry = now + 60) => new SignJWT({auth_time: now})
    .setProtectedHeader({alg: "RS256", kid: "local-key"})
    .setIssuer("https://securetoken.google.com/watchthepressure-149ae")
    .setAudience(audience).setSubject("test-account").setIssuedAt(now).setExpirationTime(expiry)
    .sign(privateKey);
  assert.equal((await verifyFirebaseToken(await sign("watchthepressure-149ae"), keys)).uid, "test-account");
  await assert.rejects(verifyFirebaseToken(await sign("wrong-project"), keys));
  await assert.rejects(verifyFirebaseToken(await sign("watchthepressure-149ae", now - 1), keys));
});
