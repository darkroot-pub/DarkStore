// Offline test of api/app.js (no network): node test_app.js
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const TEMPLATE = fs.readFileSync(path.join(__dirname, "app-page.html"), "utf8");
const FORGE = {
  id: "app_1795955100411_606", name: "ForgeAPK —  Web & Cloud Builder", developer: "Code Garage", developer_name: "Code Garage",
  category: "Tools", rating: "5.00", version: "1.1", size: "13.2 MB", logo: "https://i.ibb.co/7J5XdXwv/scaled-152576-png.jpg",
  description: "ForgeAPK is a fast, modern mobile studio with two dedicated modes — Web App Studio for on-device HTML/CSS/JS, PWA, React, and Website-to-App packaging, and Native.",
  screenshots: ["https://i.ibb.co/a.jpg", "http://insecure/b.jpg", "https://i.ibb.co/c.jpg"], is_approved: true, is_suspended: false, is_on_hold: false,
};
let rows = {}, templateOk = true, dbOk = true, calls = [];
global.fetch = async (url, opts) => {
  calls.push(String(url));
  if (String(url).endsWith("/app-page.html")) return templateOk ? { ok: true, text: async () => TEMPLATE } : { ok: false };
  if (String(url).includes("/rest/v1/apps_public")) {
    assert.ok(opts.headers.apikey.startsWith("sb_publishable_"), "uses the public key only");
    if (!dbOk) throw new Error("db down");
    const id = decodeURIComponent(/id=eq\.([^&]*)/.exec(url)[1]);
    return { ok: true, json: async () => (rows[id] ? [rows[id]] : []) };
  }
  throw new Error("unexpected fetch " + url);
};
const handler = require("./api/app.js");

async function call(id, method = "GET") {
  const res = { headers: {}, statusCode: 0, body: "", setHeader(k, v) { this.headers[k] = v; }, end(b) { this.body = b || ""; return this; } };
  await handler({ query: id === undefined ? {} : { id }, headers: { host: "darkrootstore.vercel.app" }, method }, res);
  return res;
}
const meta = (h, k) => { const m = new RegExp(`<meta (?:property|name)="${k}" content="([^"]*)">`).exec(h); return m && m[1]; };
const pageScripts = (h) => [...h.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => m[1]);

(async () => {
  // 1) a real app: its name, developer and ICON are in the tags
  rows = { [FORGE.id]: FORGE };
  let r = await call(FORGE.id);
  assert.strictEqual(r.statusCode, 200);
  assert.strictEqual(meta(r.body, "og:image"), FORGE.logo);
  assert.strictEqual(meta(r.body, "twitter:image"), FORGE.logo);
  assert.ok(meta(r.body, "og:title").startsWith("ForgeAPK"), meta(r.body, "og:title"));
  assert.ok(meta(r.body, "og:title").endsWith("on DarkRoot Store"));
  assert.ok(/by Code Garage · Tools · ★ 5\.0 — ForgeAPK is a fast/.test(meta(r.body, "og:description")), meta(r.body, "og:description"));
  assert.ok(meta(r.body, "og:description").length <= 200);
  assert.strictEqual(meta(r.body, "og:url"), "https://darkrootstore.vercel.app/app.html?id=" + FORGE.id);
  assert.ok(/<title>ForgeAPK[^<]* on DarkRoot Store<\/title>/.test(r.body));
  assert.strictEqual((r.body.match(/property="og:image"/g) || []).length, 1, "no duplicate og:image");
  assert.ok(/s-maxage=600/.test(r.headers["Cache-Control"]));
  const sc = pageScripts(r.body);
  const pre = sc.find((s) => s.startsWith("window.__APP__="));
  const ctx = { window: {} }; vm.runInNewContext(pre, ctx);
  assert.strictEqual(ctx.window.__APP__.name, FORGE.name);
  assert.strictEqual(JSON.stringify(ctx.window.__APP__.screenshots), JSON.stringify(["https://i.ibb.co/a.jpg", "https://i.ibb.co/c.jpg"]), "http screenshots dropped");
  assert.ok(!("apk_url" in ctx.window.__APP__), "no APK link is exposed");
  sc.forEach((s) => new vm.Script(s)); // every inline script still parses
  assert.ok(r.body.includes("window.__APP__ ? Promise.resolve(window.__APP__)"));
  console.log("1 real app ok");

  // 2) hostile text can not break out of a tag or script
  rows = { x: { ...FORGE, id: "x", name: 'Evil "><script>alert(1)</script>', developer_name: "</script><b>", description: "a b </script> <img onerror=1>", logo: "javascript:alert(1)" } };
  r = await call("x");
  assert.ok(!/<script>alert/.test(r.body) && !/<b>/.test(r.body) && !/"><script/.test(r.body));
  assert.strictEqual(meta(r.body, "og:image"), "https://darkrootstore.vercel.app/icon.png", "bad logo -> store icon");
  pageScripts(r.body).forEach((s) => new vm.Script(s));
  console.log("2 hostile input ok");

  // 3) not shown: suspended / on hold / not approved / unknown / bad id -> the generic card, never the app's details
  for (const bad of [{ is_suspended: true }, { is_on_hold: true }, { is_approved: false }]) {
    rows = { y: { ...FORGE, id: "y", ...bad } };
    r = await call("y");
    assert.strictEqual(meta(r.body, "og:title"), "Open this app in DarkRoot Store");
    assert.ok(!r.body.includes("window.__APP__=") && /s-maxage=120/.test(r.headers["Cache-Control"]));
  }
  r = await call("nope"); assert.strictEqual(meta(r.body, "og:title"), "Open this app in DarkRoot Store");
  const before = calls.length;
  r = await call("bad id with spaces!"); assert.strictEqual(meta(r.body, "og:title"), "Open this app in DarkRoot Store");
  r = await call(undefined); assert.strictEqual(r.statusCode, 200);
  assert.ok(!calls.slice(before).some((u) => u.includes("apps_public")), "invalid ids never reach the database");
  console.log("3 hidden apps / bad ids ok");

  // 4) database down -> the normal page still opens; template down -> redirect to the plain page
  rows = { [FORGE.id]: FORGE }; dbOk = false;
  r = await call(FORGE.id); assert.strictEqual(r.statusCode, 200); assert.strictEqual(meta(r.body, "og:title"), "Open this app in DarkRoot Store");
  dbOk = true; templateOk = false;
  r = await call(FORGE.id); assert.strictEqual(r.statusCode, 302); assert.strictEqual(r.headers.Location, "/app-page.html?id=" + FORGE.id);
  templateOk = true;
  console.log("4 failures ok");

  // 5) HEAD (some crawlers) gets headers and no body
  r = await call(FORGE.id, "HEAD"); assert.strictEqual(r.body, ""); assert.strictEqual(r.statusCode, 200);
  console.log("5 HEAD ok");

  // 6) static checks on the shipped files
  const vj = JSON.parse(fs.readFileSync(path.join(__dirname, "vercel.json"), "utf8"));
  assert.deepStrictEqual(vj.rewrites, [{ source: "/app.html", destination: "/api/app" }]);
  assert.ok(!fs.existsSync(path.join(__dirname, "app.html")), "a static app.html would beat the rewrite");
  for (const f of ["index.html", "invite.html"]) {
    const t = fs.readFileSync(path.join(__dirname, f), "utf8");
    assert.ok(!/app-page\.html/.test(t));
  }
  console.log("6 files ok");
  console.log("ALL WEBSITE TESTS PASSED");
})().catch((e) => { console.error(e); process.exit(1); });
