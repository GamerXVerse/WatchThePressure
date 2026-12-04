import test from "node:test";
import assert from "node:assert/strict";
import {answerFor, educate, questionFrom} from "./education.js";

test("rejects empty, oversized, and arbitrary context", () => {
  for (const data of [null, {}, {question: "  "}, {question: "a".repeat(301)}, {question:"Food?", profile:{}}]) {
    assert.equal(questionFrom(data), null);
  }
  assert.equal(questionFrom({question:" Food? "}), "Food?");
});

test("local escalation and personal readings do not reach Groq", async () => {
  const options = {fetcher: () => assert.fail("No provider call expected")};
  assert.deepEqual(await educate("I have chest pain", options), answerFor("urgent"));
  assert.deepEqual(await educate("What about 130/90?", options), answerFor("clinician"));
});

test("provider can only select approved copy; generated advice is discarded", async () => {
  for (const [reply, expected] of [["food", "food"], ["invented treatment", "clinician"], ["__proto__", "clinician"]]) {
    const fetcher = async (url, request) => {
      assert.equal(url, "https://api.groq.com/openai/v1/chat/completions");
      assert.equal(request.headers.Authorization, "Bearer fake-test-key");
      return {ok: true, json: async () => ({choices: [{message: {content: reply}}]})};
    };
    assert.deepEqual(await educate("What foods are useful?", {key: "fake-test-key", model: "test", fetcher}), answerFor(expected));
  }
});

test("GPT-OSS output is constrained to an educational topic", async () => {
  const fetcher = async (_url, request) => {
    const body = JSON.parse(request.body);
    assert.equal(body.response_format.json_schema.strict, true);
    assert.ok(body.response_format.json_schema.schema.properties.topic.enum.includes("food"));
    return {ok: true, json: async () => ({choices: [{message: {content: '{"topic":"food"}'}}]})};
  };
  assert.deepEqual(await educate("What is DASH?", {key:"fake-test-key", model:"openai/gpt-oss-20b", fetcher}),
    answerFor("food"));
});
