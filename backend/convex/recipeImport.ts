"use node";

// Import a recipe from a link (Dinner Plus, `recipeImport`).
//
// The phone sends a URL; this fetches the page and reads the recipe the site
// already publishes for search engines (schema.org `Recipe` in JSON-LD, which
// nearly every recipe site has), and hands back a *draft*. Nothing is saved
// here: the app opens the draft in the recipe composer, the person fixes what
// they like, and `recipes:create` saves it with `sourceUrl`, the same path as
// a recipe typed by hand.
//
// The server fetching a URL somebody typed is a door into the server's own
// network, so the fetch is fenced:
//   - http and https only, ports 80 and 443 only, no user:password@ in the URL;
//   - no localhost, single-label, `.local`, `.lan`, `.internal` or `.home.arpa`
//     names;
//   - every address the name resolves to must be public (no loopback,
//     private, link-local or metadata ranges, v4 or v6, mapped or not), and
//     that check happens inside the connection's own DNS lookup, so the
//     address checked is the address connected to (no rebinding between a
//     check and the fetch);
//   - redirects are followed by hand, at most three, each hop fenced again;
//   - ten seconds in all, 3 MB at most (after decompression), HTML only.
//
// Who and how often is recipeImportStore.ts (`begin`): signed in, a member,
// Plus, and 30 imports a day per person, counted before the fetch.
//
// Errors are `ConvexError`s with a `code`: `IMPORT_BLOCKED` (the link is not
// one this fetches), `IMPORT_FAILED` (it could not be read: timeout, not
// HTML, too big, an error status), `IMPORT_NO_RECIPE` (read, but no recipe on
// it), `RATE_LIMITED`, and `PRO_REQUIRED` from the gate.

import { ConvexError, v } from "convex/values";
import * as dns from "node:dns";
import * as http from "node:http";
import * as https from "node:https";
import * as net from "node:net";
import * as zlib from "node:zlib";
import type { Readable } from "node:stream";
import { action } from "./_generated/server";
import { internal } from "./_generated/api";

const TIMEOUT_MS = 10_000;
const MAX_BYTES = 3 * 1024 * 1024;
const MAX_REDIRECTS = 3;
const MAX_URL = 2048;
const MAX_TITLE = 200;
const MAX_LINE = 500;
const MAX_INGREDIENTS = 100;
const MAX_STEPS = 100;
const MAX_DESCRIPTION = 1000;
/**
 * How much of a page is read for the recipe. JSON-LD sits in the head or near
 * it on every site seen; the rest of a 3 MB page is markup and scripts.
 */
const MAX_PARSE = 1024 * 1024;
/** The longest start tag the scanner reads. Real ones are a few hundred bytes. */
const MAX_TAG = 2048;
/** The furthest an itemprop element's closing tag is looked for. */
const MAX_ELEMENT = 20_000;
/** Parsing stops looking for more after this long, and uses what it found. */
const PARSE_BUDGET_MS = 1500;

type Code = "IMPORT_FAILED" | "IMPORT_BLOCKED" | "IMPORT_NO_RECIPE";

function fail(code: Code, reason: string): ConvexError<{ code: string; reason: string }> {
  return new ConvexError({ code, reason });
}

/** Thrown from inside the socket's DNS lookup; mapped to `IMPORT_BLOCKED`. */
class BlockedAddress extends Error {}

// MARK: - The fence

// Two lists, not one: a v4 address is also checked against a list's v6 rules
// (as v4-compatible), so `::/96` in a shared list would refuse every v4 site.
const BLOCKED_V4 = new net.BlockList();
const BLOCKED_V6 = new net.BlockList();
for (const [address, prefix] of [
  ["0.0.0.0", 8],
  ["10.0.0.0", 8],
  ["100.64.0.0", 10],
  ["127.0.0.0", 8],
  ["169.254.0.0", 16],
  ["172.16.0.0", 12],
  ["192.0.0.0", 24],
  ["192.0.2.0", 24],
  ["192.88.99.0", 24],
  ["192.168.0.0", 16],
  ["198.18.0.0", 15],
  ["198.51.100.0", 24],
  ["203.0.113.0", 24],
  ["224.0.0.0", 4],
  ["240.0.0.0", 4],
] as const) {
  BLOCKED_V4.addSubnet(address, prefix, "ipv4");
}
for (const [address, prefix] of [
  ["::", 96], // unspecified, loopback, v4-compatible
  ["::ffff:0:0", 96], // v4-mapped that did not parse below
  ["64:ff9b::", 96], // NAT64
  ["64:ff9b:1::", 48],
  ["100::", 64], // discard
  ["2001::", 23], // protocol assignments, Teredo
  ["2001:db8::", 32], // documentation
  ["2002::", 16], // 6to4, which can carry a private v4
  ["fc00::", 7], // unique local
  ["fe80::", 10], // link-local
  ["fec0::", 10], // site-local
  ["ff00::", 8], // multicast
] as const) {
  BLOCKED_V6.addSubnet(address, prefix, "ipv6");
}

/** The v4 address inside a v4-mapped v6 one (`::ffff:a.b.c.d` or `::ffff:hhhh:hhhh`). */
function mappedV4(address: string): string | null {
  const dotted = /^::ffff:(\d{1,3}(?:\.\d{1,3}){3})$/i.exec(address);
  if (dotted) return dotted[1];
  const hex = /^::ffff:([0-9a-f]{1,4}):([0-9a-f]{1,4})$/i.exec(address);
  if (!hex) return null;
  const hi = parseInt(hex[1], 16);
  const lo = parseInt(hex[2], 16);
  return `${hi >> 8}.${hi & 255}.${lo >> 8}.${lo & 255}`;
}

function blockedAddress(address: string): boolean {
  const family = net.isIP(address);
  if (family === 4) return BLOCKED_V4.check(address, "ipv4");
  if (family === 6) {
    const v4 = mappedV4(address);
    if (v4) return BLOCKED_V4.check(v4, "ipv4");
    return BLOCKED_V6.check(address, "ipv6");
  }
  return true;
}

/** The connection's own DNS lookup: refuses a name with any non-public address. */
function safeLookup(hostname: string, options: any, callback: any): void {
  dns.lookup(hostname, { all: true, verbatim: true }, (err, addresses) => {
    if (err) return callback(err);
    const list = addresses as dns.LookupAddress[];
    if (list.length === 0 || list.some((a) => blockedAddress(a.address))) {
      return callback(new BlockedAddress("private address"));
    }
    if (options && options.all) return callback(null, list);
    return callback(null, list[0].address, list[0].family);
  });
}

/** A URL this will fetch, or a refusal. Run on the link and on every redirect. */
export function fenced(raw: string): URL {
  let url: URL;
  try {
    url = new URL(raw);
  } catch {
    throw fail("IMPORT_BLOCKED", "not a URL");
  }
  if (url.protocol !== "https:" && url.protocol !== "http:") {
    throw fail("IMPORT_BLOCKED", "scheme");
  }
  if (url.username || url.password) throw fail("IMPORT_BLOCKED", "credentials");
  if (url.port !== "" && url.port !== "80" && url.port !== "443") {
    throw fail("IMPORT_BLOCKED", "port");
  }
  const host = url.hostname.toLowerCase().replace(/^\[|\]$/g, "").replace(/\.$/, "");
  if (!host) throw fail("IMPORT_BLOCKED", "host");
  if (net.isIP(host)) {
    if (blockedAddress(host)) throw fail("IMPORT_BLOCKED", "private address");
  } else if (
    !host.includes(".") ||
    host === "localhost" ||
    /\.(localhost|local|internal|home\.arpa|lan)$/.test(host)
  ) {
    throw fail("IMPORT_BLOCKED", "local name");
  }
  url.hash = "";
  return url;
}

// MARK: - The fetch

type Hop = { kind: "redirect"; location: string } | { kind: "page"; html: string };

function charsetOf(contentType: string, head: Buffer): string {
  const fromHeader = /charset\s*=\s*"?([\w.:-]+)/i.exec(contentType)?.[1];
  if (fromHeader) return fromHeader;
  const sniff = head.subarray(0, 4096).toString("latin1");
  return /<meta[^>]+charset\s*=\s*["']?([\w.:-]+)/i.exec(sniff)?.[1] ?? "utf-8";
}

function decode(body: Buffer, charset: string): string {
  try {
    return new TextDecoder(charset.toLowerCase()).decode(body);
  } catch {
    return new TextDecoder("utf-8").decode(body);
  }
}

/** One request, no redirects followed. */
function fetchOnce(url: URL, deadline: number): Promise<Hop> {
  return new Promise((resolve, reject) => {
    const remaining = deadline - Date.now();
    if (remaining <= 0) return reject(fail("IMPORT_FAILED", "timeout"));
    const transport = url.protocol === "https:" ? https : http;
    let settled = false;
    const finish = (err: unknown, hop?: Hop) => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      // Anything but a page read to its end leaves the socket with nothing
      // more to say: an error, or a redirect whose body may never end.
      if (err || hop?.kind !== "page") {
        response?.destroy();
        request.destroy();
      }
      if (err) reject(err);
      else resolve(hop!);
    };
    let response: http.IncomingMessage | undefined;
    const request = transport.request(
      url,
      {
        method: "GET",
        agent: false,
        lookup: safeLookup as any,
        headers: {
          "User-Agent": "Mozilla/5.0 (compatible; NestZoneRecipeImport/1.0)",
          Accept: "text/html,application/xhtml+xml;q=0.9,*/*;q=0.1",
          "Accept-Encoding": "gzip, deflate, br",
          "Accept-Language": "en,tr;q=0.8,sv;q=0.7,*;q=0.5",
        },
      },
      (res) => {
        response = res;
        const status = res.statusCode ?? 0;
        if (status >= 300 && status < 400 && res.headers.location) {
          return finish(null, { kind: "redirect", location: res.headers.location });
        }
        if (status < 200 || status >= 300) {
          return finish(fail("IMPORT_FAILED", `status ${status}`));
        }
        const type = String(res.headers["content-type"] ?? "");
        if (!/text\/html|application\/xhtml\+xml/i.test(type)) {
          return finish(fail("IMPORT_FAILED", "not html"));
        }
        const length = Number(res.headers["content-length"] ?? 0);
        if (length > MAX_BYTES) {
          return finish(fail("IMPORT_FAILED", "too big"));
        }

        const encoding = String(res.headers["content-encoding"] ?? "").toLowerCase().trim();
        let stream: Readable = res;
        if (encoding === "gzip" || encoding === "x-gzip") stream = res.pipe(zlib.createGunzip());
        else if (encoding === "deflate") stream = res.pipe(zlib.createInflate());
        else if (encoding === "br") stream = res.pipe(zlib.createBrotliDecompress());
        else if (encoding !== "" && encoding !== "identity") {
          return finish(fail("IMPORT_FAILED", "encoding"));
        }

        const chunks: Buffer[] = [];
        let size = 0;
        stream.on("data", (chunk: Buffer) => {
          size += chunk.length;
          // Counted after decompression, so a small gzip bomb stops here too.
          if (size > MAX_BYTES) return finish(fail("IMPORT_FAILED", "too big"));
          chunks.push(chunk);
        });
        stream.on("error", (err) => finish(err));
        stream.on("end", () => {
          const body = Buffer.concat(chunks);
          finish(null, { kind: "page", html: decode(body, charsetOf(type, body)) });
        });
      },
    );
    const timer = setTimeout(() => finish(fail("IMPORT_FAILED", "timeout")), remaining);
    request.on("error", (err) => finish(err));
    request.end();
  });
}

/**
 * The page at `start`, following up to three redirects, each one fenced.
 * `deadline` (epoch ms) lets a caller fetching several pages share one budget
 * (`recipeSitesNode.ts`); it is never later than ten seconds from now.
 */
export async function fetchPage(
  start: URL,
  deadline: number = Date.now() + TIMEOUT_MS,
): Promise<{ url: URL; html: string }> {
  deadline = Math.min(deadline, Date.now() + TIMEOUT_MS);
  let url = start;
  for (let hop = 0; ; hop++) {
    let result: Hop;
    try {
      result = await fetchOnce(url, deadline);
    } catch (err) {
      if (err instanceof ConvexError) throw err;
      if (err instanceof BlockedAddress) throw fail("IMPORT_BLOCKED", "private address");
      throw fail("IMPORT_FAILED", "network");
    }
    if (result.kind === "page") return { url, html: result.html };
    if (hop >= MAX_REDIRECTS) throw fail("IMPORT_FAILED", "too many redirects");
    let next: string;
    try {
      next = new URL(result.location, url).toString();
    } catch {
      throw fail("IMPORT_FAILED", "bad redirect");
    }
    url = fenced(next);
  }
}

// MARK: - Reading the page

const ENTITIES: Record<string, string> = {
  amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: " ", ndash: "–", mdash: "—",
  hellip: "…", rsquo: "’", lsquo: "‘", rdquo: "”", ldquo: "“", deg: "°", frac12: "½",
  frac14: "¼", frac34: "¾", times: "×", eacute: "é", egrave: "è", uuml: "ü", ouml: "ö",
  ccedil: "ç", auml: "ä", aring: "å", szlig: "ß", iacute: "í", aacute: "á", oacute: "ó",
};

function decodeEntities(text: string): string {
  return text.replace(/&(#x[0-9a-f]{1,6}|#\d{1,7}|[a-z][a-z0-9]{0,31});/gi, (whole, body: string) => {
    if (body[0] === "#") {
      const code = body[1] === "x" || body[1] === "X" ? parseInt(body.slice(2), 16) : parseInt(body.slice(1), 10);
      return Number.isFinite(code) && code > 0 && code <= 0x10ffff ? String.fromCodePoint(code) : whole;
    }
    return ENTITIES[body.toLowerCase()] ?? whole;
  });
}

/** Plain text: tags out, entities decoded, whitespace collapsed, capped. */
function plain(value: unknown, max = MAX_LINE): string {
  if (typeof value !== "string" && typeof value !== "number") return "";
  // Cut before any work, so a megabyte-long field costs what a line does.
  return decodeEntities(String(value).slice(0, max * 8).replace(/<[^>]*>/g, " "))
    .replace(/\s+/g, " ")
    .trim()
    .slice(0, max);
}

/** Text that may hold several lines (`<br>`, `<p>`, `<li>`, newlines), as lines. */
function lines(value: string): string[] {
  return value
    .slice(0, 100_000)
    .replace(/<\s*(br|\/p|\/li|\/div|\/h\d)\s*\/?>/gi, "\n")
    .split(/\n+/)
    .map((l) => plain(l))
    .filter((l) => l.length > 0);
}

function asArray(value: unknown): unknown[] {
  if (value === undefined || value === null) return [];
  return Array.isArray(value) ? value : [value];
}

function isRecipe(node: Record<string, unknown>): boolean {
  return asArray(node["@type"]).some(
    (t) => typeof t === "string" && /(^|[/:])recipe$/i.test(t.trim()),
  );
}

/** The first schema.org Recipe anywhere in a JSON-LD tree (`@graph`, arrays, `mainEntity`, ...). */
function findRecipe(root: unknown): Record<string, unknown> | null {
  const queue: [unknown, number][] = [[root, 0]];
  let visited = 0;
  while (queue.length > 0 && visited < 5000) {
    const [node, depth] = queue.shift()!;
    visited++;
    if (Array.isArray(node)) {
      if (depth < 10) for (const child of node) queue.push([child, depth + 1]);
      continue;
    }
    if (!node || typeof node !== "object") continue;
    const obj = node as Record<string, unknown>;
    if (isRecipe(obj)) return obj;
    if (depth < 10) {
      for (const value of Object.values(obj)) {
        if (value && typeof value === "object") queue.push([value, depth + 1]);
      }
    }
  }
  return null;
}

function parseJsonLd(text: string): unknown {
  const body = text
    .trim()
    .replace(/^<!--/, "")
    .replace(/-->$/, "")
    .replace(/^\s*\/\/\s*<!\[CDATA\[/, "")
    .replace(/\/\/\s*\]\]>\s*$/, "")
    .trim();
  try {
    return JSON.parse(body);
  } catch {
    // Raw newlines and tabs inside strings are common and not JSON.
    try {
      return JSON.parse(body.replace(/[\u0000-\u001f]+/g, " "));
    } catch {
      return null;
    }
  }
}

/** Steps out of `recipeInstructions`: text, lists, HowToStep, HowToSection, ItemList. */
function steps(value: unknown, out: string[], depth = 0): void {
  if (depth > 6 || out.length >= MAX_STEPS) return;
  if (typeof value === "string") {
    out.push(...lines(value));
    return;
  }
  if (Array.isArray(value)) {
    for (const item of value) steps(item, out, depth + 1);
    return;
  }
  if (!value || typeof value !== "object") return;
  const obj = value as Record<string, unknown>;
  if (obj.itemListElement !== undefined) {
    steps(obj.itemListElement, out, depth + 1);
    return;
  }
  const text = obj.text ?? obj.name ?? obj.description;
  if (typeof text === "string") out.push(...lines(text));
}

/** Minutes in an ISO-8601 duration (`PT1H30M`, `P1DT2H`), or undefined. */
function minutes(value: unknown): number | undefined {
  if (typeof value !== "string") return undefined;
  const m = /^P(?:(\d+(?:\.\d+)?)W)?(?:(\d+(?:\.\d+)?)D)?(?:T(?:(\d+(?:\.\d+)?)H)?(?:(\d+(?:\.\d+)?)M)?(?:(\d+(?:\.\d+)?)S)?)?$/i.exec(
    value.trim(),
  );
  if (!m) return undefined;
  const n = (i: number) => (m[i] ? Number(m[i]) : 0);
  const total = n(1) * 10080 + n(2) * 1440 + n(3) * 60 + n(4) + n(5) / 60;
  const rounded = Math.round(total);
  return rounded > 0 && rounded <= 7 * 1440 ? rounded : undefined;
}

/** Servings from `recipeYield`: a number, "4 servings", ["4", "4 servings"]. */
function servings(value: unknown): number | undefined {
  for (const item of asArray(value)) {
    const n = typeof item === "number" ? item : Number(/\d+/.exec(String(item))?.[0]);
    if (Number.isFinite(n) && n >= 1 && n <= 100) return Math.round(n);
  }
  return undefined;
}

/** An absolute http(s) URL, resolved against the page, or undefined. */
function absolute(value: unknown, base: URL): string | undefined {
  if (typeof value !== "string" || !value.trim()) return undefined;
  try {
    const url = new URL(decodeEntities(value.trim()), base);
    if (url.protocol !== "https:" && url.protocol !== "http:") return undefined;
    const s = url.toString();
    return s.length <= MAX_URL ? s : undefined;
  } catch {
    return undefined;
  }
}

/** The first image URL in `image`: a string, an ImageObject, or a list of either. */
function imageOf(value: unknown, base: URL): string | undefined {
  for (const item of asArray(value)) {
    if (typeof item === "string") {
      const url = absolute(item, base);
      if (url) return url;
    } else if (item && typeof item === "object") {
      const obj = item as Record<string, unknown>;
      const url = absolute(obj.url ?? obj.contentUrl ?? obj["@id"], base);
      if (url) return url;
    }
  }
  return undefined;
}

// A tag scanner instead of open-ended regexes: every search either moves
// forward through the page or looks at a bounded window, so a hostile page
// (a megabyte of `<meta ` never closed) costs one pass, not one pass per tag.

/** A start tag: where it begins, where its `>` ends, and its attribute text. */
type StartTag = { at: number; end: number; attrs: string };

/** Each start tag named `name` (`meta`, `script`, `title`), in order. Linear. */
function* startTags(html: string, name: string, deadline: number): Generator<StartTag> {
  const open = new RegExp(`<${name}(?=[\\s/>])`, "gi");
  let match: RegExpExecArray | null;
  while ((match = open.exec(html)) !== null) {
    if (Date.now() > deadline) return;
    const at = match.index;
    const from = at + name.length + 1;
    const close = html.slice(from, from + MAX_TAG).indexOf(">");
    if (close < 0) continue;
    const end = from + close + 1;
    yield { at, end, attrs: html.slice(from, from + close) };
    open.lastIndex = end;
  }
}

/** A start tag's attributes, names lowercased. Bounded by `MAX_TAG`. */
function attributes(text: string): Map<string, string> {
  const attrs = new Map<string, string>();
  for (const m of text.matchAll(/([a-zA-Z_:.-]{1,64})\s{0,8}=\s{0,8}(?:"([^"]*)"|'([^']*)'|([^\s>]+))/g)) {
    const key = m[1].toLowerCase();
    if (!attrs.has(key)) attrs.set(key, m[2] ?? m[3] ?? m[4] ?? "");
  }
  return attrs;
}

/** Where the element opened at `from` closes (`</name>`), within `limit` characters. */
function closingTag(html: string, name: string, from: number, limit: number): number {
  const window = html.slice(from, from + limit);
  const m = new RegExp(`</${name}\\s{0,8}>`, "i").exec(window);
  return m ? from + m.index : -1;
}

/** `<meta property|name=... content=...>` values, first one wins. */
function metaTags(html: string, deadline: number): Map<string, string> {
  const out = new Map<string, string>();
  for (const tag of startTags(html, "meta", deadline)) {
    const attrs = attributes(tag.attrs);
    const key = (attrs.get("property") ?? attrs.get("name") ?? attrs.get("itemprop") ?? "").toLowerCase();
    const content = attrs.get("content");
    if (key && content !== undefined && !out.has(key)) out.set(key, content);
  }
  return out;
}

/** The bodies of every `<script type="application/ld+json">`, in order. */
function* jsonLdBlocks(html: string, deadline: number): Generator<string> {
  for (const tag of startTags(html, "script", deadline)) {
    if (!/application\/ld\+json/i.test(attributes(tag.attrs).get("type") ?? "")) continue;
    const close = closingTag(html, "script", tag.end, html.length - tag.end);
    // No closing tag anywhere after this one: there is no further block either.
    if (close < 0) return;
    yield html.slice(tag.end, close);
  }
}

/** The page's `<title>`. */
function titleOf(html: string, deadline: number): string | undefined {
  for (const tag of startTags(html, "title", deadline)) {
    const close = closingTag(html, "title", tag.end, MAX_ELEMENT);
    return close < 0 ? undefined : html.slice(tag.end, close);
  }
  return undefined;
}

/** Text of every element carrying one of `props` (lowercase) as an `itemprop`. */
function itemprops(html: string, props: string[], deadline: number): string[] {
  const out: string[] = [];
  const wanted = new Set(props);
  const re = /itemprop\s{0,8}=\s{0,8}["']([^"'<>]{1,200})["']/gi;
  let m: RegExpExecArray | null;
  while ((m = re.exec(html)) !== null && out.length < MAX_INGREDIENTS) {
    if (Date.now() > deadline) break;
    if (!m[1].toLowerCase().split(/\s+/).some((p) => wanted.has(p))) continue;
    // The tag this attribute sits in: back to its `<`, forward to its `>`.
    const back = html.slice(Math.max(0, m.index - MAX_TAG), m.index);
    const lt = back.lastIndexOf("<");
    if (lt < 0) continue;
    const name = /^<([a-z][a-z0-9]{0,15})/i.exec(back.slice(lt))?.[1];
    const forward = html.slice(re.lastIndex, re.lastIndex + MAX_TAG).indexOf(">");
    if (!name || forward < 0 || /^(meta|link|img|br|input)$/i.test(name)) continue;
    const bodyStart = re.lastIndex + forward + 1;
    const close = closingTag(html, name, bodyStart, MAX_ELEMENT);
    if (close < 0) continue;
    out.push(html.slice(bodyStart, close));
  }
  return out;
}

type Draft = {
  title: string;
  description?: string;
  ingredients: string[];
  steps: string[];
  servings?: number;
  prepMinutes?: number;
  cookMinutes?: number;
  imageUrl?: string;
  sourceUrl: string;
  complete: boolean;
};

function fromRecipe(recipe: Record<string, unknown>, base: URL, meta: Map<string, string>): Draft {
  const ingredients = asArray(recipe.recipeIngredient ?? recipe.ingredients)
    .map((i) => plain(i))
    .filter((i) => i.length > 0)
    .slice(0, MAX_INGREDIENTS);
  const stepList: string[] = [];
  steps(recipe.recipeInstructions, stepList);
  let prep = minutes(recipe.prepTime);
  const cook = minutes(recipe.cookTime);
  const total = minutes(recipe.totalTime);
  if (prep === undefined && cook === undefined && total !== undefined) prep = total;
  const title =
    plain(recipe.name, MAX_TITLE) ||
    plain(recipe.headline, MAX_TITLE) ||
    plain(meta.get("og:title"), MAX_TITLE);
  return {
    title,
    description: plain(recipe.description, MAX_DESCRIPTION) || undefined,
    ingredients,
    steps: stepList.slice(0, MAX_STEPS),
    servings: servings(recipe.recipeYield),
    prepMinutes: prep,
    cookMinutes: cook,
    imageUrl: imageOf(recipe.image, base) ?? absolute(meta.get("og:image"), base),
    sourceUrl: base.toString(),
    complete: ingredients.length > 0,
  };
}

/** The draft on a page: JSON-LD first, then microdata, then just the page's title and picture. */
function readRecipe(page: string, base: URL): Draft {
  const html = page.slice(0, MAX_PARSE);
  const deadline = Date.now() + PARSE_BUDGET_MS;
  const meta = metaTags(html, deadline);

  for (const block of jsonLdBlocks(html, deadline)) {
    const recipe = findRecipe(parseJsonLd(block));
    if (recipe) {
      const draft = fromRecipe(recipe, base, meta);
      if (draft.title) return draft;
    }
  }

  const pageTitle =
    plain(meta.get("og:title"), MAX_TITLE) ||
    plain(meta.get("twitter:title"), MAX_TITLE) ||
    plain(titleOf(html, deadline), MAX_TITLE);
  const imageUrl =
    absolute(meta.get("og:image"), base) ??
    absolute(meta.get("og:image:secure_url"), base) ??
    absolute(meta.get("twitter:image"), base);

  if (/itemtype\s*=\s*["']?https?:\/\/schema\.org\/Recipe\b/i.test(html)) {
    const ingredients = [
      ...itemprops(html, ["recipeingredient", "ingredients"], deadline).map((i) => plain(i)),
      ...["recipeingredient", "ingredients"].flatMap((k) => (meta.has(k) ? [plain(meta.get(k))] : [])),
    ]
      .filter((i) => i.length > 0)
      .slice(0, MAX_INGREDIENTS);
    const stepList = itemprops(html, ["recipeinstructions"], deadline).flatMap(lines).slice(0, MAX_STEPS);
    const title = plain(itemprops(html, ["name"], deadline)[0], MAX_TITLE) || pageTitle;
    if (title) {
      return {
        title,
        ingredients,
        steps: stepList,
        prepMinutes: minutes(meta.get("preptime")),
        cookMinutes: minutes(meta.get("cooktime")),
        servings: servings(meta.get("recipeyield")),
        imageUrl,
        sourceUrl: base.toString(),
        complete: ingredients.length > 0,
      };
    }
  }

  // A page that says nothing about a recipe, but names itself: a start the
  // person can finish by hand.
  if (pageTitle && (meta.has("og:title") || meta.has("og:type"))) {
    return {
      title: pageTitle,
      ingredients: [],
      steps: [],
      imageUrl,
      sourceUrl: base.toString(),
      complete: false,
    };
  }
  throw fail("IMPORT_NO_RECIPE", "none on the page");
}

// MARK: - Reading a site (recipeSitesNode.ts)

/**
 * Whether a page carries a schema.org Recipe: JSON-LD anywhere in its first
 * megabyte, or microdata (`itemtype=".../Recipe"`). Unlike `readRecipe`, an
 * OpenGraph title alone is not a recipe.
 */
export function pageHasRecipe(page: string): boolean {
  const html = page.slice(0, MAX_PARSE);
  const deadline = Date.now() + PARSE_BUDGET_MS;
  for (const block of jsonLdBlocks(html, deadline)) {
    if (findRecipe(parseJsonLd(block))) return true;
  }
  return /itemtype\s*=\s*["']?https?:\/\/schema\.org\/Recipe\b/i.test(html);
}

/** A site's own name: `og:site_name`, else `application-name`, else `<title>`. */
export function siteNameOf(page: string): string | undefined {
  const html = page.slice(0, MAX_PARSE);
  const deadline = Date.now() + PARSE_BUDGET_MS;
  const meta = metaTags(html, deadline);
  const name =
    plain(meta.get("og:site_name"), 80) ||
    plain(meta.get("application-name"), 80) ||
    plain(titleOf(html, deadline), 80);
  return name || undefined;
}

/** Path words that say "this is a recipe page" in the languages the app speaks, and a few more. */
const RECIPE_PATH =
  /(^|[/_.-])(recipes?|recept|recepten|tarif|tarifi|tarifler|rezept|rezepte|ricett[ae]|recetas?|recettes?|oppskrift(er)?|opskrift(er)?|resepti)([/_.-]|$)/i;

/**
 * Up to `limit` links on the page that stay on `sameSite` (a host test) and
 * look like a single recipe: a recipe word in the path and something after it
 * (a slug), never the page itself. Ordered as they appear.
 */
export function recipeLinks(
  page: string,
  base: URL,
  sameSite: (host: string) => boolean,
  limit: number,
): URL[] {
  const html = page.slice(0, MAX_PARSE);
  const deadline = Date.now() + PARSE_BUDGET_MS;
  const out: URL[] = [];
  const seen = new Set<string>([base.toString()]);
  for (const tag of startTags(html, "a", deadline)) {
    if (out.length >= limit) break;
    const href = attributes(tag.attrs).get("href");
    const resolved = absolute(href, base);
    if (!resolved) continue;
    let url: URL;
    try {
      url = new URL(resolved);
    } catch {
      continue;
    }
    url.hash = "";
    const key = url.toString();
    if (seen.has(key)) continue;
    seen.add(key);
    if (!sameSite(url.hostname.toLowerCase())) continue;
    const path = url.pathname;
    const segments = path.split("/").filter((s) => s.length > 0);
    // A recipe word plus at least one more segment, or a slug carrying the
    // word ("/tavuk-sote-tarifi"), but not the bare index ("/recipes/").
    const slugged =
      segments.length >= 2 ||
      (segments.length === 1 && segments[0].length > 12);
    if (!slugged || !RECIPE_PATH.test(path)) continue;
    out.push(url);
  }
  return out;
}

// MARK: - The action

/**
 * A recipe draft from a web page. Plus (`recipeImport`), 30 a day per person.
 * One-shot; saves nothing (save with `recipes:create`, passing `sourceUrl`).
 *
 * Returns `{ title, description?, ingredients[], steps[], servings?,
 * prepMinutes?, cookMinutes?, imageUrl?, sourceUrl, complete }`. `complete`
 * is false when the page gave no ingredients (a title and a picture from its
 * OpenGraph tags, or a microdata recipe without ingredients): the composer
 * should open for the person to fill in. `sourceUrl` is the page after any
 * redirects. `imageUrl` is the site's own picture, for the phone to download
 * and upload as the recipe's image if it wants it.
 */
export const fromUrl = action({
  args: { homeId: v.id("homes"), url: v.string() },
  returns: v.object({
    title: v.string(),
    description: v.optional(v.string()),
    ingredients: v.array(v.string()),
    steps: v.array(v.string()),
    servings: v.optional(v.number()),
    prepMinutes: v.optional(v.number()),
    cookMinutes: v.optional(v.number()),
    imageUrl: v.optional(v.string()),
    sourceUrl: v.string(),
    complete: v.boolean(),
  }),
  handler: async (ctx, { homeId, url }): Promise<Draft> => {
    const raw = url.trim();
    if (raw.length === 0 || raw.length > MAX_URL) throw fail("IMPORT_BLOCKED", "not a URL");
    // Refused links cost nothing; the rest are counted before the fetch.
    const start = fenced(raw);
    await ctx.runMutation(internal.recipeImportStore.begin, { homeId });

    try {
      const page = await fetchPage(start);
      const draft = readRecipe(page.html, page.url);
      // Optional fields go absent rather than undefined-valued.
      return Object.fromEntries(
        Object.entries(draft).filter(([, value]) => value !== undefined),
      ) as Draft;
    } catch (err) {
      const code = err instanceof ConvexError ? (err.data as { code?: string }).code : "unexpected";
      console.warn(`recipeImport:fromUrl ${start.hostname}: ${code}`);
      if (err instanceof ConvexError) throw err;
      throw fail("IMPORT_FAILED", "unexpected");
    }
  },
});
