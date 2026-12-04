# Guidance callable setup

The iOS app calls `bloodPressureEducation` on the same Firebase project it signs
into. The function requires Firebase Auth, bounds requests, and caps usage per
account and across the project through private Firestore counters.
The user consents before a question is sent; the app supplies only the question,
never profile fields, actual readings, history, or forecasts. The endpoint sends
general questions to Groq for topic selection and returns only predefined
American Heart Association educational summaries. It does not display generated
medical advice. It does not store the conversation in Firestore or application
logs. Groq still processes submitted text; users should omit private information.

For a Firebase project with Cloud Functions and Firestore set up, use the
[Firebase CLI secret configuration](https://firebase.google.com/docs/functions/config-env)
from the repository root:

```sh
npm --prefix backend/functions ci
npm --prefix backend/functions test
firebase functions:secrets:set GROQ_API_KEY --project YOUR_FIREBASE_PROJECT_ID
firebase deploy --only functions:guidance --project YOUR_FIREBASE_PROJECT_ID
```

The secret command prompts for the key securely. Do not share it in chat or add
it to the iOS bundle or repo. Set `GUIDANCE_GROQ_MODEL` in the function environment
if the project uses a different supported text model. Default region is
`us-central1`. The app shows an unavailable message until the endpoint is live.
Before a public rollout, review provider data handling and test authenticated
end-to-end behavior with a non-personal question. Production was not deployed by
this implementation.

Run Node tests with `npm --prefix backend/functions test`. They use a mock Groq
transport to verify the routing/allowlist and do not send requests or use secrets.

## Vercel Hobby deployment

The iOS target is configured to send general questions to
`https://watchthepressure-guidance.vercel.app/api/guidance`. Firebase continues
to handle authentication and account data. The public endpoint URL can be
overridden using the `WTP_GUIDANCE_ENDPOINT` Xcode build setting. The app uses
Firebase Functions only if the Vercel endpoint isn't configured.

The Vercel endpoint verifies RS256 Firebase ID tokens for
`watchthepressure-149ae` using Google's public signing keys. It does not use a
service-account key, read Firestore, or transfer readings. A Vercel Firewall rule
limits requests to the Guidance path by IP; this is separate from the per-account
quotas used by the Firebase callable. For the Hobby demo, configure **10 requests
per IP per 600 seconds** on path **Equals /api/guidance**. Add production config
`GUIDANCE_FIREWALL_READY=1` only after that rule is published. Store the Groq key
in Vercel's **Production → Secret** environment, under `GROQ_API_KEY`, then redeploy.

Deployment scope: the `watchthepressure-guidance` project in the personal Hobby
workspace. Deploy the `backend/functions` directory only. Its `.vercelignore`
excludes local credentials and the legacy Firebase entry point. Keep the
production hostname stable to avoid rebuilding the app for a backend redeploy.
