/**
 * DarkRoot Store - share-link page with a per-app preview.
 *
 * Why: Telegram / WhatsApp / Facebook read the Open Graph tags of the link's HTML and do NOT run JavaScript, so a
 * static page can only ever show one fixed title and picture. This function runs on Vercel for every
 * https://<site>/app.html?id=<appId>, looks the app up in Supabase and returns the same page with that app's
 * name, developer and icon in the tags (og:title / og:description / og:image). People opening the link in a browser get
 * the same page as before; the page also receives the app data, so it no longer depends on the old Firebase database.
 *
 * Settings (Vercel > Project > Settings > Environment Variables). Both are optional, the defaults are this project's PUBLIC values:
 *   SUPABASE_URL, SUPABASE_ANON_KEY  (the publishable key is the one inside the Android app, it is meant to be public)
 */
const SUPABASE_URL = process.env.SUPABASE_URL || "https://mjhuwxmpbxmqgtfkqvsc.supabase.co";
const SUPABASE_KEY = process.env.SUPABASE_ANON_KEY || "sb_publishable_1cVwbCsAjrY3cHStxiULpw_Z2d-sWqc";
const COLS = "id,name,developer,developer_name,category,rating,version,size,logo,description,screenshots,is_approved,is_suspended,is_on_hold";
const ID_RE = /^[A-Za-z0-9_.\-]{1,120}$/;

const esc = (s) => String(s == null ? "" : s).replace(/&/g, "&amp;").replace(/"/g, "&quot;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
const clip = (s, n) => { s = String(s || "").replace(/\s+/g, " ").trim(); return s.length > n ? s.slice(0, n - 1).trimEnd() + "…" : s; };
const https = (u) => (/^https:\/\//i.test(String(u || "")) ? String(u) : "");

async function getJson(url, headers, ms) {
  const ctl = new AbortController();
  const t = setTimeout(() => ctl.abort(), ms);
  try {
    const r = await fetch(url, { headers, signal: ctl.signal });
    return r.ok ? r : null;
  } catch (_) {
    return null;
  } finally {
    clearTimeout(t);
  }
}

/** The app as the page needs it, or null (unknown id, not approved, suspended, on hold, or Supabase unreachable). */
async function loadApp(id) {
  const url = `${SUPABASE_URL}/rest/v1/apps_public?id=eq.${encodeURIComponent(id)}&select=${COLS}&limit=1`;
  const r = await getJson(url, { apikey: SUPABASE_KEY, Accept: "application/json" }, 3500);
  if (!r) return null;
  let rows;
  try { rows = await r.json(); } catch (_) { return null; }
  const a = Array.isArray(rows) ? rows[0] : null;
  if (!a || !a.name || a.is_approved !== true || a.is_suspended === true || a.is_on_hold === true) return null;
  return {
    id: a.id, name: a.name, developer: a.developer_name || a.developer || "", category: a.category || "",
    rating: a.rating, version: a.version || "", size: a.size || "", logo: https(a.logo),
    description: a.description || "", screenshots: (Array.isArray(a.screenshots) ? a.screenshots : []).filter((x) => https(x)).slice(0, 6),
    isApproved: true, isSuspended: false,
  };
}

function setMeta(html, attr, key, value) {
  // replaces <meta property|name="key" content="..."> (the page ships a generic one for some keys) or adds it
  const re = new RegExp(`<meta\\s+${attr}="${key}"\\s+content="[^"]*">`, "i");
  const tag = `<meta ${attr}="${key}" content="${esc(value)}">`;
  return re.test(html) ? html.replace(re, () => tag) : html.replace("</head>", () => tag + "</head>");
}

function personalise(html, a, origin, id) {
  const rating = parseFloat(a.rating) > 0 ? `★ ${parseFloat(a.rating).toFixed(1)}` : "";
  const line = [a.developer ? `by ${a.developer}` : "", a.category, rating].filter(Boolean).join(" · ");
  const desc = clip([line, a.description].filter(Boolean).join(" — "), 200) || "Open this app in DarkRoot Store";
  const title = `${clip(a.name, 80)} on DarkRoot Store`;
  const image = a.logo || `${origin}/icon.png`;
  const pageUrl = `${origin}/app.html?id=${encodeURIComponent(id)}`;
  let h = html.replace(/<title>[^<]*<\/title>/i, () => `<title>${esc(title)}</title>`);
  h = setMeta(h, "property", "og:title", title);
  h = setMeta(h, "property", "og:description", desc);
  h = setMeta(h, "property", "og:image", image);
  h = setMeta(h, "property", "og:image:alt", `${a.name} icon`);
  h = setMeta(h, "property", "og:url", pageUrl);
  h = setMeta(h, "name", "twitter:title", title);
  h = setMeta(h, "name", "twitter:description", desc);
  h = setMeta(h, "name", "twitter:image", image);
  h = setMeta(h, "name", "description", desc);
  // hand the same data to the page (so it does not need the old Firebase database); "<" escaped so it can never close the tag
  const data = JSON.stringify(a).replace(/</g, "\\u003c").replace(new RegExp("[\\u2028\\u2029]", "g"), " ");
  return h.replace('<script src="site.js"></script>', () => `<script>window.__APP__=${data};</script><script src="site.js"></script>`);
}

module.exports = async function handler(req, res) {
  const id = String((req.query && req.query.id) || "").trim();
  const host = req.headers["x-forwarded-host"] || req.headers.host || "";
  const origin = `https://${host}`;
  const tplRes = await getJson(`${origin}/app-page.html`, {}, 4000);
  if (!tplRes) {
    // cannot read the page template: send the browser to the plain page, which still works
    res.statusCode = 302;
    res.setHeader("Location", `/app-page.html?id=${encodeURIComponent(id)}`);
    return res.end();
  }
  let html = await tplRes.text();
  let ttl = 120;
  if (ID_RE.test(id)) {
    const a = await loadApp(id);
    if (a) {
      html = personalise(html, a, origin, id);
      ttl = 600;
    }
  }
  res.statusCode = 200;
  res.setHeader("Content-Type", "text/html; charset=utf-8");
  // crawlers and people share one cached copy at Vercel's edge; a changed icon/name shows within ~10 minutes
  res.setHeader("Cache-Control", `public, max-age=0, s-maxage=${ttl}, stale-while-revalidate=86400`);
  if (req.method === "HEAD") return res.end();
  return res.end(html);
};
module.exports._test = { personalise, loadApp, setMeta, clip };
