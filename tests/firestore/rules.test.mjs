import { readFileSync } from 'node:fs';
import { test, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { doc, collection, setDoc, getDoc, getDocs, updateDoc, deleteDoc, serverTimestamp, Timestamp } from 'firebase/firestore';
import { initializeApp, deleteApp } from 'firebase/app';
import { getAuth, connectAuthEmulator, createUserWithEmailAndPassword, signOut, signInWithEmailAndPassword } from 'firebase/auth';
import { getFirestore, connectFirestoreEmulator, runTransaction } from 'firebase/firestore';

let env;
const profile = uid => ({ uid, firstName: 'Alex', age: 30, sex: 'preferNotToSay',
  height: 170.5, weight: 70.5, heightUnit: 'cm', weightUnit: 'kg', schemaVersion: 1,
  createdAt: serverTimestamp(), updatedAt: serverTimestamp() });
const device = id => ({ deviceId: id, status: 'registered', source: 'simulated',
  firmwareVersion: null, lastSeen: null, schemaVersion: 1,
  createdAt: serverTimestamp(), updatedAt: serverTimestamp() });
const dbFor = uid => env.authenticatedContext(uid).firestore();
const userDoc = (db, uid) => doc(db, 'users', uid);

before(async () => {
  env = await initializeTestEnvironment({ projectId: 'demo-watchthepressure',
    firestore: { host: '127.0.0.1', port: 8185,
      rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8') } });
});
beforeEach(async () => env.clearFirestore());
after(async () => env?.cleanup());

async function seedOwner(uid = 'alice') {
  const db = dbFor(uid);
  await assertSucceeds(setDoc(userDoc(db, uid), profile(uid)));
  return db;
}

test('owner can create/read/update a profile; server timestamps persist', async () => {
  const db = await seedOwner();
  const first = await assertSucceeds(getDoc(userDoc(db, 'alice')));
  assert.ok(first.data().createdAt instanceof Timestamp);
  await assertSucceeds(updateDoc(userDoc(db, 'alice'), { firstName: 'Taylor', updatedAt: serverTimestamp() }));
  const updated = await getDoc(userDoc(db, 'alice'));
  assert.equal(updated.data().firstName, 'Taylor');
  assert.ok(updated.data().createdAt.isEqual(first.data().createdAt));
});

test('other user and unauthenticated client cannot read/write profiles or devices', async () => {
  const db = await seedOwner();
  await setDoc(doc(db, 'users/alice/devices/device-a'), device('device-a'));
  for (const blocked of [dbFor('bob'), env.unauthenticatedContext().firestore()]) {
    await assertFails(getDoc(userDoc(blocked, 'alice')));
    await assertFails(setDoc(userDoc(blocked, 'alice'), profile('alice')));
    await assertFails(updateDoc(userDoc(blocked, 'alice'), { weight: 80, updatedAt: serverTimestamp() }));
    await assertFails(deleteDoc(userDoc(blocked, 'alice')));
    await assertFails(getDoc(doc(blocked, 'users/alice/devices/device-a')));
    await assertFails(getDocs(collection(blocked, 'users/alice/devices')));
    await assertFails(setDoc(doc(blocked, 'users/alice/devices/device-b'), device('device-b')));
    await assertFails(deleteDoc(doc(blocked, 'users/alice/devices/device-a')));
  }
});

test('top-level users listing and arbitrary nested data are denied', async () => {
  const db = await seedOwner();
  await assertFails(getDocs(collection(db, 'users')));
  await assertFails(setDoc(doc(db, 'users/alice/arbitrary/secret'), { value: true }));
  await assertFails(setDoc(doc(db, 'public/secret'), { value: true }));
});

test('UID spoofing, invalid profile types/ranges and extra secret fields are denied', async () => {
  const db = dbFor('alice');
  for (const changes of [{ uid: 'bob' }, { age: 30.5 }, { age: 0 }, { age: 131 },
    { height: '170' }, { height: 301 }, { weight: -1 }, { weight: 701 },
    { sex: 'unrecognized' }, { firstName: '' }, { firstName: '  ' },
    { firstName: 'a'.repeat(81) }, { firstName: 'Alex\nName' }, { firstName: 'Alex\n\nName' },
    { heightUnit: 'inches' }, { password: 'forbidden' },
    { createdAt: Timestamp.fromMillis(1000) }, { updatedAt: Timestamp.fromMillis(1000) }]) {
    await assertFails(setDoc(userDoc(db, 'alice'), { ...profile('alice'), ...changes }));
  }
});

test('identity, creation timestamp and profile deletion are protected', async () => {
  const db = await seedOwner();
  await assertFails(updateDoc(userDoc(db, 'alice'), { uid: 'bob', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(userDoc(db, 'alice'), { createdAt: serverTimestamp(), updatedAt: serverTimestamp() }));
  await assertFails(deleteDoc(userDoc(db, 'alice')));
});

test('owner can store/list/update/delete device records with immutable source', async () => {
  const db = await seedOwner();
  const ref = doc(db, 'users/alice/devices/device-a');
  await assertSucceeds(setDoc(ref, device('device-a')));
  await assertSucceeds(getDocs(collection(db, 'users/alice/devices')));
  await assertSucceeds(updateDoc(ref, { status: 'inactive', firmwareVersion: 'development-example', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(ref, { source: 'physical', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(ref, { deviceId: 'different', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(ref, { status: 'connected', updatedAt: serverTimestamp() }));
  await assertSucceeds(deleteDoc(ref));
});

test('device records require a profile and valid schema', async () => {
  const db = dbFor('alice');
  await assertFails(setDoc(doc(db, 'users/alice/devices/device-a'), device('device-a')));
  await seedOwner();
  for (const changes of [{ firmwareVersion: 12 }, { firmwareVersion: '' }, { firmwareVersion: 'a'.repeat(101) },
    { lastSeen: 'yesterday' }, { deviceId: 'wrong' }, { source: 'invented' }, { secret: true }]) {
    await assertFails(setDoc(doc(db, 'users/alice/devices/device-a'), { ...device('device-a'), ...changes }));
  }
});

test('measurement/assessment reads are owner-only; updates and assessment generation are denied', async () => {
  await env.withSecurityRulesDisabled(async context => {
    for (const path of ['measurements/m1', 'riskAssessments/r1']) {
      await setDoc(doc(context.firestore(), `users/alice/${path}`), { fixture: true });
    }
  });
  for (const path of ['measurements/m1', 'riskAssessments/r1']) {
    await assertSucceeds(getDoc(doc(dbFor('alice'), `users/alice/${path}`)));
    await assertFails(getDoc(doc(dbFor('bob'), `users/alice/${path}`)));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), `users/alice/${path}`)));
    await assertFails(setDoc(doc(dbFor('alice'), `users/alice/${path}`), { fixture: true }));
    await assertFails(deleteDoc(doc(dbFor('alice'), `users/alice/${path}`)));
  }
});

test('emulated email account → UID → profile → fresh login → existing profile', async () => {
  // This demo-project configuration is test-only and never bundled into the iOS app.
  const options = { projectId: 'demo-watchthepressure', apiKey: 'emulator-only', appId: 'emulator-only' };
  const app = initializeApp(options, 'account-lifecycle');
  const auth = getAuth(app);
  connectAuthEmulator(auth, 'http://127.0.0.1:9195', { disableWarnings: true });
  const db = getFirestore(app);
  connectFirestoreEmulator(db, '127.0.0.1', 8185);
  const email = `test-${Date.now()}@example.test`;
  const password = 'Emulator-test-password-42';
  const { user } = await createUserWithEmailAndPassword(auth, email, password);
  const uid = user.uid;
  assert.ok(uid && uid !== email);
  assert.equal((await getDoc(userDoc(db, uid))).exists(), false);
  await runTransaction(db, async tx => {
    const ref = userDoc(db, uid);
    if (!(await tx.get(ref)).exists()) tx.set(ref, profile(uid));
  });
  await signOut(auth);
  await deleteApp(app);
  const restarted = initializeApp(options, 'account-restarted');
  const restoredAuth = getAuth(restarted);
  connectAuthEmulator(restoredAuth, 'http://127.0.0.1:9195', { disableWarnings: true });
  const restartedDB = getFirestore(restarted);
  connectFirestoreEmulator(restartedDB, '127.0.0.1', 8185);
  const signedIn = await signInWithEmailAndPassword(restoredAuth, email, password);
  assert.equal(signedIn.user.uid, uid);
  const saved = await getDoc(userDoc(restartedDB, uid));
  assert.equal(saved.exists(), true);
  assert.equal(saved.data().firstName, 'Alex');
  await signOut(restoredAuth);
  await deleteApp(restarted);
});

const measurement = (id, overrides = {}) => ({ measurementId: id, deviceId: 'device-a',
  timestamp: Timestamp.fromMillis(1000), source: 'simulated', signalQuality: null,
  metrics: { arbitraryResearchMetric: { value: 2.5, unit: 'example-unit' } },
  metricKeys: ['arbitraryResearchMetric'], schemaVersion: 1, createdAt: serverTimestamp(), ...overrides });
async function seedMeasurementOwner() {
  const db = await seedOwner();
  await setDoc(doc(db, 'users/alice/devices/device-a'), device('device-a'));
  return db;
}

test('valid extensible measurements can be created/read and remain immutable', async () => {
  const db = await seedMeasurementOwner();
  const ref = doc(db, 'users/alice/measurements/example');
  await assertSucceeds(setDoc(ref, measurement('example')));
  const saved = await assertSucceeds(getDoc(ref));
  assert.ok(saved.data().createdAt instanceof Timestamp);
  await assertSucceeds(getDocs(collection(db, 'users/alice/measurements')));
  await assertFails(updateDoc(ref, { signalQuality: 'poor' }));
  await assertFails(deleteDoc(ref));
});

test('measurement create/read/list access cannot cross users or bypass authentication', async () => {
  const db = await seedMeasurementOwner();
  await setDoc(doc(db, 'users/alice/measurements/example'), measurement('example'));
  for (const blocked of [dbFor('bob'), env.unauthenticatedContext().firestore()]) {
    await assertFails(getDoc(doc(blocked, 'users/alice/measurements/example')));
    await assertFails(getDocs(collection(blocked, 'users/alice/measurements')));
    await assertFails(setDoc(doc(blocked, 'users/alice/measurements/new'), measurement('new')));
  }
});

test('invalid nested metrics, metadata and fabricated risk fields are rejected', async () => {
  const db = await seedMeasurementOwner();
  const ref = doc(db, 'users/alice/measurements/example');
  for (const overrides of [
    { measurementId: 'wrong' }, { deviceId: 'missing' }, { deviceId: 'other/path' },
    { timestamp: 'yesterday' }, { createdAt: Timestamp.fromMillis(1000) },
    { source: 'device' }, { signalQuality: 'invented' }, { riskScore: 42 },
    { schemaVersion: 2 }, { metrics: {} }, { metricKeys: [] }, { metricKeys: ['different'] },
    { metrics: { arbitraryResearchMetric: { value: NaN, unit: 'unit' } } },
    { metrics: { arbitraryResearchMetric: { value: Infinity, unit: 'unit' } } },
    { metrics: { arbitraryResearchMetric: { value: -Infinity, unit: 'unit' } } },
    { metrics: { arbitraryResearchMetric: { value: 'not numeric', unit: 'unit' } } },
    { metrics: { arbitraryResearchMetric: { value: 2, unit: '' } } },
    { metrics: { arbitraryResearchMetric: { value: 2, unit: ' ' } } },
    { metrics: { arbitraryResearchMetric: { value: 2, unit: 'x'.repeat(33) } } },
    { metrics: { arbitraryResearchMetric: { value: 2, unit: 'unit', risk: 3 } } },
    { metrics: { arbitraryResearchMetric: 2 } }
  ]) await assertFails(setDoc(ref, measurement('example', overrides)));
});

test('all 8 generic metric slots are validated including the final entry', async () => {
  const db = await seedMeasurementOwner();
  const metrics = Object.fromEntries(Array.from({ length: 8 }, (_, i) => [`metric_${i}`, { value: i, unit: 'unit' }]));
  const full = measurement('full', { metrics, metricKeys: Object.keys(metrics).sort() });
  await assertSucceeds(setDoc(doc(db, 'users/alice/measurements/full'), full));
  const bad = { ...metrics, metric_7: { value: NaN, unit: 'unit' } }; // final sorted key
  await assertFails(setDoc(doc(db, 'users/alice/measurements/bad'), measurement('bad', { metrics: bad, metricKeys: Object.keys(bad).sort() })));
  metrics.extra = { value: 1, unit: 'unit' };
  await assertFails(setDoc(doc(db, 'users/alice/measurements/too-many'), measurement('too-many', { metrics, metricKeys: Object.keys(metrics).sort() })));
});


test('a client-created physical device cannot authorize fabricated hardware measurements', async () => {
  const db = await seedOwner();
  await assertSucceeds(setDoc(doc(db, 'users/alice/devices/physical-record'),
    { ...device('physical-record'), source: 'physical' }));
  for (const source of ['device', 'simulated']) {
    await assertFails(setDoc(doc(db, 'users/alice/measurements/spoofed'),
      measurement('spoofed', { deviceId: 'physical-record', source })));
  }
});

test('clients cannot forge validated assessments, update them, or list another user assessments', async () => {
  const alice = await seedOwner();
  const ref = doc(alice, 'users/alice/riskAssessments/assessment');
  const fixture = { assessmentId: 'assessment', measurementIds: ['example'], validity: 'validated',
    modelVersion: 'test-fixture', riskScore: { value: 2, scaleIdentifier: 'test-only' }, createdAt: serverTimestamp() };
  await assertFails(setDoc(ref, fixture));
  await env.withSecurityRulesDisabled(async context => {
    await setDoc(doc(context.firestore(), 'users/alice/riskAssessments/assessment'), fixture);
  });
  await assertSucceeds(getDocs(collection(alice, 'users/alice/riskAssessments')));
  await assertFails(updateDoc(ref, { validity: 'validated' }));
  for (const blocked of [dbFor('bob'), env.unauthenticatedContext().firestore()]) {
    await assertFails(getDocs(collection(blocked, 'users/alice/riskAssessments')));
    await assertFails(setDoc(doc(blocked, 'users/alice/riskAssessments/another'), fixture));
  }
});
