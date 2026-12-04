import {createRemoteJWKSet, jwtVerify} from "jose";

const projectId = "watchthepressure-149ae";
const issuer = `https://securetoken.google.com/${projectId}`;
const keys = createRemoteJWKSet(new URL(
  "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com"
), {timeoutDuration: 3000});

export async function verifyFirebaseToken(token, keySet = keys) {
  const {payload, protectedHeader} = await jwtVerify(token, keySet, {
    issuer,
    audience: projectId,
    algorithms: ["RS256"],
    requiredClaims: ["exp", "iat", "auth_time", "sub", "aud", "iss"],
  });
  const now = Math.floor(Date.now() / 1000);
  if (typeof protectedHeader.kid !== "string" || !protectedHeader.kid ||
      payload.aud !== projectId || typeof payload.sub !== "string" ||
      !payload.sub || payload.sub.length > 128 ||
      !Number.isFinite(payload.iat) || payload.iat > now ||
      !Number.isFinite(payload.auth_time) || payload.auth_time > now) {
    throw new Error("Invalid Firebase token claims");
  }
  return {uid: payload.sub, firebase: payload.firebase};
}
