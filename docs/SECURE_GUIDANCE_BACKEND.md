# Future secure guidance backend contract

This document is the Task 5 design for a future **assessment-backed** assistant.
That design is not deployed. The separate [education-only Groq callable](../backend/functions/README.md)
is implemented and does not load assessments or generate clinical advice.
The file paths and design details below describe the historical plan.

## Intended boundary

```text
Measurement collection → research-validated analytics → authoritative RiskAssessment
                                                           ↓
iOS HealthGuidanceService → authenticated backend → authorized structured context
                                                           ↓
                                      server-controlled prompts / provider request
                                                           ↓
                                          response validation → iOS Guidance UI
```

Exact planned locations: `WatchThePressure/HealthGuidance/HealthGuidanceService.swift`
implements HealthGuidanceProviding; `backend/functions/src/healthGuidance.ts` is the
future Firebase Cloud Functions endpoint. A future server risk implementation may
live at `backend/functions/src/riskEvaluation.ts`. These files do not exist yet.
No endpoint URL or Firebase Functions/provider SDK has been added to the client.

## Request authorization and context selection

Future callable functions require authenticated identity; HTTP endpoints verify
Firebase ID tokens, including applicable revocation policy. Derive UID from verified
identity, never a body field. App Check may add abuse protection but does not replace
user ownership. Set per-user quotas/rate limits, message/payload size limits, timeout,
conversation ownership and bounded context before provider calls. No client-selected
prompts, model names or arbitrary collection paths are accepted.

The client sends user text plus an assessment reference. Load only
`users/{verified uid}/riskAssessments/{assessmentId}` and any explicitly approved
supporting context from that same subtree. Admin SDK bypasses Firestore rules, so
backend authorization and validation are mandatory even for an owner-readable path.
Reject missing, unavailable, review-needed, expired, unapproved-model or untrusted
assessments. Research must set validity/freshness/model policy; do not invent it now.
A client-labeled physical device or serialized validated flag is not proof of trust.
Client/locally evaluated outputs require independent backend acceptance before use.

Backend chooses an allowlist of structured fields. Do not send full profiles, email,
UIDs, complete histories or raw waveforms by default. Future trend summaries require
approved calculation/provenance. Profile fields require relevant need and user
approval. A context contract change must include privacy review and retention rules.
User message text is itself sensitive; do not log it or silently retain provider
conversations. Provide consent/disclosure and define provider handling before launch.

## Provider credentials and controls

`GROQ_API_KEY` is a future Secret Manager secret name, not a client configuration
value. A future function explicitly binds the secret and uses a least-privilege
runtime service account with access only to required secrets/resources. Never put
secret values in Swift, Info.plist, app bundles, client environment files, repository
history, debug output or response payloads. Do not create a key for this task.
Key rotation and deployment/version policies belong to the server environment.

Backend owns prompt templates, system instructions, provider/model choice, allowed
context, rate limiting, retry/timeouts, output bounds, safety constraints and logging.
Treat user text/context as untrusted input; prompt instructions alone are insufficient.
Constrain output to explanation of the existing assessment and permitted general
preventative guidance. Do not allow provider tools to alter scores, measurements,
profiles or medication instructions. Reject/refuse unusable outputs and return a
safe unavailable state; do not synthesize a clinical result on failure. Cross-check
references/claims against authoritative context and apply a tested response policy
before any text reaches the user. These are implementation requirements, not
implemented or clinically validated safeguards.

Future guidance may explain assessments and approved trends, discuss general risk
factors/lifestyle concepts, clarify clinician-provided recommendations and suggest
questions/professional follow-up. It must never diagnose from raw signals, originate
or override risk scores, invent measurements, prescribe/change medication, claim to
be a doctor, act as an emergency decision engine, or exceed the underlying system's
certainty. The analytics layer owns the assessment; the LLM explains it.

Logs should contain bounded operational codes, durations and request identifiers;
avoid tokens, secret values, physiological values, names, user messages, model prompts
and provider responses. Define access/retention and redact upstream errors. Do not
return raw SDK/provider error bodies to the iOS client.

## Official implementation references

- [Firebase ID-token verification](https://firebase.google.com/docs/auth/admin/verify-id-tokens)
- [Firestore rule conditions and server-client bypass](https://firebase.google.com/docs/firestore/security/rules-conditions)
- [Firebase Functions Secret Manager configuration](https://firebase.google.com/docs/functions/config-env)
- [App Check enforcement for Cloud Functions](https://firebase.google.com/docs/app-check/cloud-functions)

These references support platform authentication/secret handling. The context and
response policies above are project design requirements, not claims of clinical
validation or guarantees that an LLM is safe.
