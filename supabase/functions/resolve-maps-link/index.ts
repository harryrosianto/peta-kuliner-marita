// Supabase Edge Function: resolve-maps-link
// Turns a Google Maps share link (https://maps.app.goo.gl/… or https://goo.gl/maps/…) into coordinates.
// A browser cannot follow these redirects itself, so the site asks this function to do it.
//
// Safety:
// - only signed-in users of this project may call it (their access token is checked);
// - it only ever requests Google hosts from a fixed list, at most 6 hops, 8 s per request;
// - it returns coordinates and the final Google URL, nothing else.
//
// Deploy: Supabase dashboard → Edge Functions → Deploy a new function → Via Editor,
// name it "resolve-maps-link", paste this file, deploy. The function checks the user's
// token itself, so "Verify JWT" can be switched off for it.

const ALLOWED_ORIGINS = [
  "https://harryrosianto.github.io",
  "http://localhost:8766",
  "http://127.0.0.1:8766",
];
const START_HOSTS = new Set(["maps.app.goo.gl", "goo.gl"]);
const FOLLOW_HOSTS = new Set([
  "maps.app.goo.gl", "goo.gl", "www.google.com", "google.com", "maps.google.com",
  "www.google.co.id", "google.co.id", "consent.google.com",
]);

function corsHeaders(origin: string): Record<string, string> {
  return {
    "Access-Control-Allow-Origin": ALLOWED_ORIGINS.includes(origin) ? origin : ALLOWED_ORIGINS[0],
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
}

function coordsFrom(text: string): { lat: number; lng: number } | null {
  const patterns = [
    /!3d(-?\d+\.\d+)!4d(-?\d+\.\d+)/,                                // place pin
    /@(-?\d+\.\d+),(-?\d+\.\d+)/,                                    // map view
    /[?&](?:q|query|ll|center|destination)=(-?\d+\.\d+)(?:,|%2C)\s*(-?\d+\.\d+)/i,
    /(?:center|markers)=(-?\d+\.\d+)%2C(-?\d+\.\d+)/i,                 // static-map preview in the page
  ];
  for (const re of patterns) {
    const m = text.match(re);
    if (m) {
      const lat = Number(m[1]), lng = Number(m[2]);
      if (Math.abs(lat) <= 90 && Math.abs(lng) <= 180) return { lat, lng };
    }
  }
  return null;
}

function safeDecode(s: string): string {
  try { return decodeURIComponent(s); } catch { return s; }
}

Deno.serve(async (req) => {
  const headers = corsHeaders(req.headers.get("origin") ?? "");
  const json = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), { status, headers: { ...headers, "Content-Type": "application/json" } });

  if (req.method === "OPTIONS") return new Response("ok", { headers });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  // signed-in users of this project only: ask Supabase Auth who the access token belongs to.
  // The site's public (publishable/anon) key arrives in the "apikey" header with every call.
  const token = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  const apikey = req.headers.get("apikey") ?? Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  if (!token || !apikey) return json({ error: "login_required" }, 401);
  try {
    const who = await fetch(`${Deno.env.get("SUPABASE_URL")}/auth/v1/user`, {
      headers: { Authorization: `Bearer ${token}`, apikey },
      signal: AbortSignal.timeout(5000),
    });
    if (!who.ok) return json({ error: "login_required" }, 401);
    const user = await who.json();
    if (!user?.id) return json({ error: "login_required" }, 401);
  } catch {
    return json({ error: "auth_unavailable" }, 503);
  }

  let input: URL;
  try {
    const body = await req.json();
    input = new URL(String(body?.url ?? "").trim());
  } catch {
    return json({ error: "bad_url" }, 400);
  }
  const isShort = input.protocol === "https:" && START_HOSTS.has(input.hostname) &&
    (input.hostname !== "goo.gl" || input.pathname.startsWith("/maps"));
  if (!isShort) return json({ error: "not_a_google_maps_short_link" }, 400);

  let current = input.toString();
  for (let hop = 0; hop < 6; hop++) {
    const found = coordsFrom(safeDecode(current));
    if (found) return json({ ...found, url: current });

    const u = new URL(current);
    if (u.protocol !== "https:" || !FOLLOW_HOSTS.has(u.hostname)) return json({ error: "unexpected_host" }, 422);
    if (u.hostname === "consent.google.com") {          // cookie-consent hop: the real address is in "continue"
      const next = u.searchParams.get("continue");
      if (!next) break;
      current = next;
      continue;
    }

    let res: Response;
    try {
      res = await fetch(current, {
        redirect: "manual",
        headers: { "User-Agent": "Mozilla/5.0 (compatible; peta-kuliner-link-resolver/1.0)", "Accept-Language": "id,en;q=0.8" },
        signal: AbortSignal.timeout(8000),
      });
    } catch {
      return json({ error: "fetch_failed" }, 502);
    }
    const location = res.headers.get("location");
    if (res.status >= 300 && res.status < 400 && location) {
      await res.body?.cancel();
      current = new URL(location, current).toString();
      continue;
    }
    // last stop: the place page itself carries the position in its preview image and links
    const html = (await res.text()).slice(0, 500_000);
    const inPage = coordsFrom(html);
    if (inPage) return json({ ...inPage, url: current, from: "page" });
    break;
  }
  return json({ error: "no_coordinates" }, 422);
});
