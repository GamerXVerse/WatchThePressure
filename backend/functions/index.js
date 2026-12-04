import {initializeApp} from "firebase-admin/app";
import {getFirestore} from "firebase-admin/firestore";
import {defineSecret, defineString} from "firebase-functions/params";
import {HttpsError, onCall} from "firebase-functions/v2/https";
import {educate, questionFrom} from "./education.js";

initializeApp();
const key = defineSecret("GROQ_API_KEY");
const model = defineString("GUIDANCE_GROQ_MODEL", {default: "openai/gpt-oss-20b"});

export const bloodPressureEducation = onCall({
  region: "us-central1", secrets: [key], timeoutSeconds: 15, maxInstances: 4,
}, async request => {
  if (!request.auth) throw new HttpsError("unauthenticated", "Sign in to use Guidance.");
  const question = questionFrom(request.data);
  if (!question) throw new HttpsError("invalid-argument", "Enter a general question up to 300 characters.");
  const db = getFirestore();
  const day = new Date().toISOString().slice(0, 10);
  const global = db.collection("guidanceQuotas").doc("global");
  const user = global.collection("accounts").doc(request.auth.uid);
  await db.runTransaction(async transaction => {
    const [globalDoc, userDoc] = await transaction.getAll(global, user);
    const used = doc => doc.get("day") === day ? doc.get("count") : 0;
    if (used(globalDoc) >= 200 || used(userDoc) >= 20) {
      throw new HttpsError("resource-exhausted", "Guidance has reached its daily limit.");
    }
    transaction.set(global, {day, count: used(globalDoc) + 1});
    transaction.set(user, {day, count: used(userDoc) + 1});
  });
  try {
    return await educate(question, {key: key.value(), model: model.value()});
  } catch {
    throw new HttpsError("unavailable", "Guidance is unavailable right now.");
  }
});
