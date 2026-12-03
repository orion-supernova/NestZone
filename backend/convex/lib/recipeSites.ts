// The recipe browser's sites (convex/recipeSites.ts): which sites the app
// suggests per language, which domains are never allowed, and how a URL
// becomes the domain a site is stored and allowed under.
//
// The in-app browser only navigates within `allowedDomains` (and their
// subdomains), so the app is a recipe browser and not unrestricted web
// access. A site a house adds is verified server-side to carry recipes
// (recipeSitesNode.ts); the blocklist below refuses some domains outright.
//
// Both lists are server constants on purpose: changing them is a backend
// deploy, never an app release. To block a domain without a deploy:
//   npx convex env set RECIPE_SITES_BLOCK "example.com,another.org"
// (comma list, merged with BLOCKED_DOMAINS; a blocked domain also blocks its
// subdomains, and is dropped from `allowedDomains` even if a house added it
// earlier).

export type SuggestedSite = { domain: string; name: string; url: string };

/** Suggested sites by language (the app's language code). Unknown languages fall back to `en`. */
export const SUGGESTED_SITES: Record<string, SuggestedSite[]> = {
  tr: [
    { domain: "nefisyemektarifleri.com", name: "Nefis Yemek Tarifleri", url: "https://www.nefisyemektarifleri.com/" },
    { domain: "yemek.com", name: "Yemek.com", url: "https://yemek.com/tarif/" },
    { domain: "refikaninmutfagi.com", name: "Refika'nın Mutfağı", url: "https://www.refikaninmutfagi.com/" },
  ],
  en: [
    { domain: "bbcgoodfood.com", name: "BBC Good Food", url: "https://www.bbcgoodfood.com/recipes" },
    { domain: "seriouseats.com", name: "Serious Eats", url: "https://www.seriouseats.com/" },
    { domain: "bonappetit.com", name: "Bon Appétit", url: "https://www.bonappetit.com/recipes" },
  ],
  sv: [
    { domain: "ica.se", name: "ICA", url: "https://www.ica.se/recept/" },
    { domain: "arla.se", name: "Arla", url: "https://www.arla.se/recept/" },
    { domain: "koket.se", name: "Köket", url: "https://www.koket.se/recept" },
  ],
};

/**
 * Domains never allowed as a recipe site, *with all their subdomains*:
 * search engines, social networks and video sites (each a door to the whole
 * web), and every proxy, cache, CDN, translation or archive host that serves
 * other sites' pages under its own name (`*.translate.goog`,
 * `*.cdn.ampproject.org`, `webcache.googleusercontent.com`, a bucket on
 * `s3.amazonaws.com`): allowing one of those would allow the web through it.
 * Extend here, or without a deploy with `RECIPE_SITES_BLOCK` (also
 * domain-and-subdomains).
 */
export const BLOCKED_DOMAINS: readonly string[] = [
  // Search, social, video.
  "google.com", "bing.com", "duckduckgo.com", "yahoo.com", "yandex.com", "yandex.ru", "baidu.com",
  "facebook.com", "instagram.com", "tiktok.com", "x.com", "twitter.com", "reddit.com",
  "pinterest.com", "youtube.com", "youtu.be", "threads.net", "wikipedia.org",
  // Translation and AMP proxies, caches.
  "translate.goog", "ampproject.org", "amp.dev", "googleusercontent.com", "googleapis.com",
  "bingj.com", "microsofttranslator.com", "translatoruser.net", "translate.yandex.net",
  // CDNs and cloud storage that serve anybody's files.
  "amazonaws.com", "cloudfront.net", "akamaihd.net", "akamaized.net", "fastly.net",
  "azureedge.net", "blob.core.windows.net", "r2.dev", "firebaseapp.com", "web.app",
  // Archives and their mirrors.
  "archive.org", "archive.ph", "archive.today", "archive.is", "archive.li", "archive.md",
  "archive.vn", "archive.fo", "cachedview.nl",
];

/**
 * Shared hosting where each subdomain is somebody else's site: the bare
 * domain is refused (*exactly*, no subdomains), so `mum.blogspot.com` can be
 * added and allows only itself, never the rest of blogspot.
 */
export const BLOCKED_EXACT: readonly string[] = [
  "blogspot.com", "wordpress.com", "medium.com", "substack.com", "github.io",
  "netlify.app", "vercel.app", "pages.dev", "wixsite.com", "weebly.com",
  "squarespace.com", "tumblr.com", "herokuapp.com", "onrender.com", "glitch.me",
];

/**
 * The host a site is stored and allowed under: the URL's own host,
 * lowercased, with only a leading `www.` taken off. Never shortened to a
 * parent: `x.herokuapp.com` allows itself and its subdomains, not Heroku.
 * Applied to the address typed and to the one redirects end on.
 */
export function siteHost(rawHost: string): string {
  return rawHost.toLowerCase().replace(/\.$/, "").replace(/^www\./, "");
}

/** Whether `host` is `domain` or one of its subdomains. */
export function withinDomain(host: string, domain: string): boolean {
  const h = host.toLowerCase().replace(/\.$/, "");
  return h === domain || h.endsWith(`.${domain}`);
}

export type Blocklist = { subtree: string[]; exact: string[] };

/** The blocklist: the constants plus `RECIPE_SITES_BLOCK` (domain and subdomains). */
export function blockedDomains(): Blocklist {
  const extra = (process.env.RECIPE_SITES_BLOCK ?? "")
    .split(",")
    .map((d) => siteHost(d.trim()))
    .filter((d) => d.length > 0 && d.includes("."));
  return { subtree: [...BLOCKED_DOMAINS, ...extra], exact: [...BLOCKED_EXACT] };
}

/** Whether a site host is blocked: under a blocked domain, or a bare shared-hosting domain. */
export function isBlocked(host: string, blocked: Blocklist = blockedDomains()): boolean {
  const h = siteHost(host);
  return blocked.exact.includes(h) || blocked.subtree.some((b) => withinDomain(h, b));
}

/** An IP address written as a host (`1.2.3.4`, `[::1]`, `0x7f.1`): never a site. */
export function isIpHost(host: string): boolean {
  const h = host.toLowerCase().replace(/\.$/, "");
  if (h.startsWith("[") || h.includes(":")) return true;
  // No top-level domain is numeric, so a numeric last label is an address
  // (the URL parser already turned `0x7f.1` into dotted decimal).
  const last = h.split(".").pop() ?? "";
  return /^(\d+|0x[0-9a-f]+)$/.test(last);
}

/** The suggested sites for an app language (`tr`, `tr-TR`, `sv_SE`), falling back to `en`. */
export function suggestedFor(language: string | undefined): SuggestedSite[] {
  const code = (language ?? "").toLowerCase().split(/[-_]/)[0];
  return SUGGESTED_SITES[code] ?? SUGGESTED_SITES.en;
}

/** Whether a domain is suggested in any language (added without fetching). */
export function suggestedSite(domain: string): SuggestedSite | undefined {
  for (const list of Object.values(SUGGESTED_SITES)) {
    const hit = list.find((s) => s.domain === domain);
    if (hit) return hit;
  }
  return undefined;
}

/** Sites one house may add. */
export const SITES_PER_HOUSE = 30;
/** Site adds one person may start per UTC day (counted before the fetch). */
export const SITE_ADDS_PER_DAY = 20;

/**
 * A URL somebody typed, as a URL: trimmed, `https://` added when there is no
 * scheme ("koket.se"), http(s) only, a named host (never an IP address).
 * Null for anything else.
 */
export function parseSiteUrl(raw: string): URL | null {
  const text = raw.trim();
  if (text.length === 0 || text.length > 2048) return null;
  const withScheme = /^[a-z][a-z0-9+.-]*:\/\//i.test(text) ? text : `https://${text}`;
  try {
    const url = new URL(withScheme);
    if (url.protocol !== "https:" && url.protocol !== "http:") return null;
    if (url.username || url.password) return null;
    const host = url.hostname.toLowerCase();
    if (!host.includes(".") || isIpHost(host)) return null;
    url.hash = "";
    return url;
  } catch {
    return null;
  }
}
