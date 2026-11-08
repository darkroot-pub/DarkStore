// Converts a login of the OLD Kotlin DarkStore (a Firebase refresh token) into a
// Firebase custom token so the Flutter app can sign that same user in silently.
//
// Deploy:  firebase deploy --only functions:migrateLegacySession
// Config:  set the Web API key once:  firebase functions:secrets:set WEB_API_KEY
//          (value = the api key from google-services.json, "current_key")
const { onRequest } = require("firebase-functions/v2/https");
const { onValueUpdated } = require("firebase-functions/v2/database");
const { defineSecret } = require("firebase-functions/params");
const admin = require("firebase-admin");

admin.initializeApp();
const WEB_API_KEY = defineSecret("WEB_API_KEY");

exports.migrateLegacySession = onRequest(
  { secrets: [WEB_API_KEY], region: "us-central1", cors: false, maxInstances: 20 },
  async (req, res) => {
    if (req.method !== "POST") return res.status(405).send("POST only");
    const refreshToken = String((req.body && req.body.refreshToken) || "");
    if (refreshToken.length < 20) return res.status(400).send("bad request");
    try {
      // 1. Exchange the refresh token with Google. Only a genuine, unrevoked
      //    refresh token of this project yields an ID token.
      const r = await fetch(
        `https://securetoken.googleapis.com/v1/token?key=${WEB_API_KEY.value()}`,
        {
          method: "POST",
          headers: { "Content-Type": "application/x-www-form-urlencoded" },
          body: `grant_type=refresh_token&refresh_token=${encodeURIComponent(refreshToken)}`,
        }
      );
      if (!r.ok) return res.status(401).send("invalid session");
      const { id_token } = await r.json();
      // 2. Verify it (and that the account was not revoked/disabled).
      const decoded = await admin.auth().verifyIdToken(id_token, true);
      const user = await admin.auth().getUser(decoded.uid);
      if (user.disabled) return res.status(403).send("disabled");
      // 3. Hand back a custom token for the very same uid (data stays linked).
      const customToken = await admin.auth().createCustomToken(decoded.uid);
      return res.json({ customToken });
    } catch (e) {
      console.warn("migrateLegacySession failed", e && e.code);
      return res.status(401).send("invalid session");
    }
  }
);

// ---------------------------------------------------------------------------
// APPROVE STEP: submissions/{id}  ->  apps/{appId}
//
// Runs when an admin sets a submission's `status` to Approved / Rejected.
//   * builds (new app) or updates (new version) the LIVE record with exactly the
//     live-app fields: apkUrl, category, changelog, description, developer,
//     expectedRelease, hasAds, isUpcoming, logo, name, packageName, size,
//     screenshots, submittedBy, version, versionCode, versionHistoryJson,
//     videoUrl (+ the store flags the app already needs)
//   * `developer` is ALWAYS users/{uid}/devName, found by the submittedBy
//     e-mail -> uid (never the name typed/copied at submit time)
//   * safe next to an existing admin tool: it waits DELAY_MS, and does nothing
//     if that tool already published the same package / version.
//   * releases the package lock on Approved and Rejected.
//
// Deploy:  firebase deploy --only functions:onSubmissionStatusChange
// Region must match the database region (asia-southeast1).
// ---------------------------------------------------------------------------
const DB_INSTANCE = "dark-store-6836d-default-rtdb";
const DELAY_MS = 20000; // set 0 when this function is the only approver

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const lockKey = (pkg) =>
  String(pkg || "").trim().toLowerCase().replace(/[^a-z0-9_-]/g, "_").slice(0, 150);
const str = (v) => (v === undefined || v === null ? "" : String(v));

// users/{uid}: found by e-mail; its devName is the name shown everywhere.
async function findOwner(email) {
  const db = admin.database();
  for (const e of new Set([email.trim(), email.trim().toLowerCase()])) {
    if (!e) continue;
    const snap = await db.ref("users").orderByChild("email").equalTo(e).limitToFirst(1).once("value");
    if (snap.exists()) {
      const uid = Object.keys(snap.val())[0];
      return { uid, user: snap.val()[uid] || {} };
    }
  }
  return null;
}

async function devNameFor(email, fallback) {
  const owner = await findOwner(email);
  if (!owner) return { name: str(fallback).trim() || email.split("@")[0], owner: null };
  const u = owner.user;
  let name = str(u.devName).trim();
  if (!name) {
    name = str(u.developerName).trim() || str(u.displayName).trim() || str(u.userName).trim() ||
      str(fallback).trim() || email.split("@")[0];
    // heal old records so devName is never empty again
    await admin.database().ref(`users/${owner.uid}`).update({ devName: name, developer: name });
  }
  return { name, owner };
}

async function findAppByPackage(pkg) {
  const snap = await admin.database().ref("apps").orderByChild("packageName").equalTo(pkg).once("value");
  if (!snap.exists()) return null;
  const id = Object.keys(snap.val())[0];
  return { id, app: snap.val()[id] };
}

function appendHistory(raw, entry) {
  let list = [];
  try {
    const d = JSON.parse(str(raw) || "[]");
    list = Array.isArray(d) ? d : Object.values(d || {});
  } catch (_) { list = []; }
  const dup = list.some((x) => x && str(x.versionCode || "") === str(entry.versionCode) &&
    str(x.version || x.versionName || "") === str(entry.version));
  if (!dup) list.push(entry);
  return JSON.stringify(list);
}

exports.onSubmissionStatusChange = onValueUpdated(
  { ref: "/submissions/{subId}", instance: DB_INSTANCE, region: "asia-southeast1" },
  async (event) => {
    const before = event.data.before.val() || {};
    const sub = event.data.after.val();
    if (!sub) return;
    const was = str(before.status).toLowerCase();
    const now = str(sub.status).toLowerCase();
    if (was === now) return; // only real status changes
    const db = admin.database();
    const pkg = str(sub.packageName).trim();
    const email = str(sub.submittedBy).trim();

    if (now === "rejected") {
      if (pkg) await db.ref(`submissionLocks/${lockKey(pkg)}`).remove();
      return;
    }
    if (now !== "approved" || !pkg || !email) return;

    if (DELAY_MS > 0) await sleep(DELAY_MS);

    const { name: devName } = await devNameFor(email, sub.developer);
    const ts = Date.now();
    const entry = {
      version: str(sub.version),
      versionCode: Number(sub.versionCode) || 0,
      changelog: str(sub.changelog),
      apkUrl: str(sub.apkUrl),
      date: ts,
    };
    const found = await findAppByPackage(pkg);

    if (found) {
      const cur = found.app;
      if (str(cur.submittedBy).toLowerCase() !== email.toLowerCase()) {
        console.warn("approve: package belongs to another developer", pkg);
        return;
      }
      const patch = { developer: devName };
      const sameRelease = str(cur.version) === str(sub.version) &&
        Number(cur.versionCode) === (Number(sub.versionCode) || 0) &&
        (str(sub.apkUrl) === "" || str(cur.apkUrl) === str(sub.apkUrl));
      if (!sameRelease) {
        Object.assign(patch, {
          name: str(sub.name) || cur.name,
          version: str(sub.version),
          versionCode: Number(sub.versionCode) || 0,
          apkUrl: str(sub.apkUrl) || str(cur.apkUrl),
          changelog: str(sub.changelog),
          description: str(sub.description) || str(cur.description),
          category: str(sub.category) || str(cur.category),
          logo: str(sub.logo) || str(cur.logo),
          screenshots: str(sub.screenshots) || str(cur.screenshots),
          videoUrl: str(sub.videoUrl),
          hasAds: sub.hasAds === true,
          isUpcoming: sub.isUpcoming === true,
          expectedRelease: str(sub.expectedRelease),
          size: str(sub.size) || str(cur.size),
          isRecent: true,
          versionHistoryJson: appendHistory(cur.versionHistoryJson, entry),
        });
      } else if (!str(cur.versionHistoryJson)) {
        patch.versionHistoryJson = appendHistory("", entry);
      }
      await db.ref(`apps/${found.id}`).update(patch);
    } else {
      const id = `app_${ts}_${Math.floor(Math.random() * 1000)}`;
      await db.ref(`apps/${id}`).set({
        id,
        apkUrl: str(sub.apkUrl),
        category: str(sub.category),
        changelog: str(sub.changelog),
        description: str(sub.description),
        developer: devName,
        expectedRelease: str(sub.expectedRelease),
        hasAds: sub.hasAds === true,
        isUpcoming: sub.isUpcoming === true,
        logo: str(sub.logo),
        name: str(sub.name),
        packageName: pkg,
        screenshots: str(sub.screenshots),
        submittedBy: email,
        version: str(sub.version),
        versionCode: Number(sub.versionCode) || 1,
        versionHistoryJson: appendHistory("", entry),
        videoUrl: str(sub.videoUrl),
        // store flags the app reads
        isApproved: true,
        isFeatured: false,
        isPopular: false,
        isPremium: false,
        isRecent: true,
        isSuspended: false,
        price: "",
        rating: "0",
        size: str(sub.size),
        reportsJson: "",
        suspensionReason: "",
      });
    }

    if (!str(sub.feedback).trim()) {
      await event.data.after.ref.update({
        feedback: "Approved! Your application matches all guidelines and has been published inside our catalog.",
      });
    }
    await db.ref(`submissionLocks/${lockKey(pkg)}`).remove();
  }
);

// ---------------------------------------------------------------------------
// SUPABASE: every new Firebase user gets the claim  role = "authenticated".
// Supabase only accepts a Firebase token that carries it. (Existing users get
// it once from the "Set Supabase role claim" GitHub workflow.)
// The claim is inside the token after the next token refresh.
//
// Deploy:  firebase deploy --only functions:addSupabaseRole
// ---------------------------------------------------------------------------
const functionsV1 = require("firebase-functions/v1");
exports.addSupabaseRole = functionsV1.auth.user().onCreate(async (user) => {
  await admin.auth().setCustomUserClaims(user.uid, {
    ...(user.customClaims || {}),
    role: "authenticated",
  });
});

// ---------------------------------------------------------------------------
// SELF-HEALING CLAIM (fixes "permission denied for table users / view apps_public").
//
// addSupabaseRole above runs a few seconds AFTER sign-up, so a brand-new user's
// first token has no `role` claim yet and Supabase treats every request as the
// anonymous role (permission denied). The app now calls this endpoint when its
// token lacks the claim: it verifies the caller's Firebase ID token, sets the
// claim right away, and the app then refreshes its token. It also repairs every
// EXISTING account on its next launch, so no one-time backfill is needed.
//
// Deploy:  firebase deploy --only functions:ensureSupabaseRole
// ---------------------------------------------------------------------------
exports.ensureSupabaseRole = onRequest(
  { region: "us-central1", cors: false, maxInstances: 50 },
  async (req, res) => {
    if (req.method !== "POST") return res.status(405).json({ ok: false });
    const m = /^Bearer (.+)$/.exec(req.get("Authorization") || "");
    if (!m) return res.status(401).json({ ok: false, error: "no token" });
    try {
      const decoded = await admin.auth().verifyIdToken(m[1], true);
      if (decoded.role === "authenticated") return res.json({ ok: true, changed: false });
      const user = await admin.auth().getUser(decoded.uid);
      if (user.disabled) return res.status(403).json({ ok: false, error: "disabled" });
      await admin.auth().setCustomUserClaims(decoded.uid, {
        ...(user.customClaims || {}),
        role: "authenticated",
      });
      return res.json({ ok: true, changed: true });
    } catch (e) {
      console.warn("ensureSupabaseRole failed", e && e.code);
      return res.status(401).json({ ok: false, error: "invalid token" });
    }
  }
);

// ---------------------------------------------------------------------------
// CHAT PUSH for the Supabase chat: called by a Supabase database trigger
// (supabase/05_push_webhook.sql) for every new 1:1 message.
// Sends a DATA-only FCM message (the app draws it, with the Reply button).
//
//   firebase functions:secrets:set CHAT_WEBHOOK_SECRET
//   firebase deploy --only functions:notifyChat
// ---------------------------------------------------------------------------
const CHAT_WEBHOOK_SECRET = defineSecret("CHAT_WEBHOOK_SECRET");

exports.notifyChat = onRequest({ secrets: [CHAT_WEBHOOK_SECRET] }, async (req, res) => {
  if (req.get("x-webhook-secret") !== CHAT_WEBHOOK_SECRET.value()) {
    res.status(401).send("unauthorized");
    return;
  }
  const rec = (req.body && req.body.record) || {};
  const chatId = String(rec.chat_id || "");
  const sender = String(rec.sender_id || "");
  const parts = chatId.split("__");
  const to = parts[0] === sender ? parts[1] : parts[0];
  if (!chatId || !sender || !to || to === sender) {
    res.status(200).send("skip");
    return;
  }
  const tokenSnap = await admin.database().ref(`users/${to}/fcmToken`).get();
  const token = tokenSnap.val();
  if (!token) {
    res.status(200).send("no token");
    return;
  }
  const senderName = String(req.body.sender_name || "New message");
  const body = String(rec.text || "") || (rec.image_url ? "📷 Photo" : "New message");
  try {
    await admin.messaging().send({
      token,
      android: { priority: "high" },
      data: {
        type: "chat",
        chatId,
        senderUid: sender,
        senderName,
        senderPhoto: String(req.body.sender_photo || ""),
        title: senderName,
        body,
        message: body,
      },
    });
    res.status(200).send("sent");
  } catch (e) {
    console.warn("notifyChat failed", e && e.code);
    res.status(200).send("failed");
  }
});
