// The landlord link's page (http.ts `/p/<token>`, data from
// issueShares.ts `page`): one self-contained HTML document, no script, no
// outside style, images from the deployment's storage only. English, like the
// invite page. Pure, so scripts/test-records.mjs can render it.

export type SharePicture = { thumb: string; full: string };

export type SharePage = {
  home: string;
  note: string | null;
  expires_at: number;
  generated_at: number;
  /** Minutes east of UTC the house keeps (lib/away.ts `houseOffset`). */
  tz: number;
  issues: {
    title: string;
    details: string | null;
    area: string;
    category: string;
    severity: string;
    status: string;
    reported_at: number;
    due_by: number | null;
    resolved_at: number | null;
    visit: { starts_at: number; ends_at: number } | null;
    photos: SharePicture[];
    timeline: {
      kind: string;
      author: string | null;
      body: string | null;
      from: string | null;
      to: string | null;
      at: number;
      photos: SharePicture[];
    }[];
    costs: {
      estimate: { amount: number; currency: string } | null;
      spent: { amount: number; currency: string }[];
    } | null;
  }[];
};

export function escapeHtml(text: string): string {
  return text
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

const STATUS: Record<string, string> = {
  reported: "Reported",
  acknowledged: "Seen",
  scheduled: "Visit booked",
  inProgress: "Being fixed",
  blocked: "Stuck",
  fixed: "Fixed",
  wontFix: "Won't fix",
};
const SEVERITY: Record<string, string> = {
  cosmetic: "Cosmetic",
  minor: "Minor",
  major: "Major",
  urgent: "Urgent",
};
const AREA: Record<string, string> = {
  kitchen: "Kitchen",
  bathroom: "Bathroom",
  bedroom: "Bedroom",
  living: "Living room",
  hallway: "Hallway",
  laundry: "Laundry",
  garage: "Garage",
  garden: "Garden",
  balcony: "Balcony",
  basement: "Basement",
  roof: "Roof",
  exterior: "Outside",
  whole: "Whole home",
  other: "Elsewhere",
};
const CATEGORY: Record<string, string> = {
  plumbing: "Plumbing",
  electrical: "Electrical",
  heating: "Heating",
  appliance: "Appliance",
  furniture: "Furniture",
  structural: "Structural",
  internet: "Internet",
  pest: "Pests",
  damp: "Damp",
  safety: "Safety",
  cosmetic: "Cosmetic",
  other: "Other",
};

const label = (table: Record<string, string>, key: string) => table[key] ?? key;

/** A date in the house's own time, e.g. "3 Dec 2026". */
export function formatDate(at: number, tz: number): string {
  const d = new Date(at + tz * 60_000);
  return d.toLocaleDateString("en-GB", { day: "numeric", month: "short", year: "numeric", timeZone: "UTC" });
}

export function formatDateTime(at: number, tz: number): string {
  const d = new Date(at + tz * 60_000);
  const time = d.toLocaleTimeString("en-GB", { hour: "2-digit", minute: "2-digit", timeZone: "UTC" });
  return `${formatDate(at, tz)}, ${time}`;
}

/**
 * A system entry's body as the landlord page shows it: first names only.
 * "Assigned to <full name>" is rewritten with the assignee's first name (from
 * `assignee_id` when the entry has one, else the first word stored).
 */
export function pageSystemBody(body: string, assigneeFirstName: string | null): string {
  const prefix = "Assigned to ";
  if (!body.startsWith(prefix)) return body;
  const stored = body.slice(prefix.length).trim();
  if (stored === "a member of the household") return body;
  const first = assigneeFirstName || (stored.split(/\s+/)[0] ?? "");
  return first ? `${prefix}${first}` : "Assigned";
}

/** Minor units as money, e.g. 12345 TRY → "TRY 123.45". */
export function formatAmount(minor: number, currency: string): string {
  let digits = 2;
  try {
    digits = new Intl.NumberFormat("en", { style: "currency", currency }).resolvedOptions()
      .maximumFractionDigits ?? 2;
  } catch {
    digits = 2;
  }
  const value = minor / 10 ** digits;
  try {
    return new Intl.NumberFormat("en-GB", { style: "currency", currency, minimumFractionDigits: digits }).format(value);
  } catch {
    return `${currency} ${value.toFixed(digits)}`;
  }
}

function pictures(list: SharePicture[]): string {
  if (list.length === 0) return "";
  return `<div class="photos">${list
    .map(
      (p) =>
        `<a href="${escapeHtml(p.full)}" target="_blank" rel="noopener noreferrer"><img src="${escapeHtml(p.thumb)}" alt="Photo" loading="lazy"></a>`,
    )
    .join("")}</div>`;
}

function entryLine(e: SharePage["issues"][number]["timeline"][number]): string {
  const who = e.author ? escapeHtml(e.author) : "";
  if (e.kind === "status" && e.to) {
    const move = `${who ? `${who} moved it to` : "Moved to"} <b>${escapeHtml(label(STATUS, e.to))}</b>`;
    return e.body ? `${move}: ${escapeHtml(e.body)}` : move;
  }
  const body = e.body ? escapeHtml(e.body) : "";
  if (e.kind === "comment") return who ? `<b>${who}</b>: ${body}` : body;
  return who && body ? `${who}: ${body}` : body;
}

export function renderSharePage(data: SharePage): string {
  const tz = data.tz;
  const sections = data.issues
    .map((issue) => {
      const facts = [
        `<span class="pill sev-${escapeHtml(issue.severity)}">${escapeHtml(label(SEVERITY, issue.severity))}</span>`,
        `<span class="pill">${escapeHtml(label(STATUS, issue.status))}</span>`,
        `<span class="pill">${escapeHtml(label(AREA, issue.area))}</span>`,
        `<span class="pill">${escapeHtml(label(CATEGORY, issue.category))}</span>`,
      ].join("");
      const dates = [
        `Reported ${formatDate(issue.reported_at, tz)}`,
        issue.due_by !== null ? `needed by ${formatDate(issue.due_by, tz)}` : null,
        issue.resolved_at !== null ? `settled ${formatDate(issue.resolved_at, tz)}` : null,
      ]
        .filter(Boolean)
        .join(" · ");
      const visit = issue.visit
        ? `<p class="visit">Visit: ${formatDateTime(issue.visit.starts_at, tz)}</p>`
        : "";
      const costs = issue.costs
        ? `<p class="costs">${[
            issue.costs.estimate
              ? `Estimate ${escapeHtml(formatAmount(issue.costs.estimate.amount, issue.costs.estimate.currency))}`
              : null,
            issue.costs.spent.length
              ? `Spent ${issue.costs.spent.map((s) => escapeHtml(formatAmount(s.amount, s.currency))).join(" + ")}`
              : null,
          ]
            .filter(Boolean)
            .join(" · ") || "No costs recorded"}</p>`
        : "";
      const timeline = issue.timeline
        .map((e) => {
          const line = entryLine(e);
          if (!line && e.photos.length === 0) return "";
          return `<li><time>${formatDateTime(e.at, tz)}</time><div>${line}</div>${pictures(e.photos)}</li>`;
        })
        .filter(Boolean)
        .join("");
      return `<section class="card">
<h2>${escapeHtml(issue.title || "A problem")}</h2>
<div class="facts">${facts}</div>
<p class="muted">${dates}</p>
${issue.details ? `<p class="details">${escapeHtml(issue.details)}</p>` : ""}
${visit}${costs}
${pictures(issue.photos)}
${timeline ? `<h3>What has happened</h3><ol class="timeline">${timeline}</ol>` : ""}
</section>`;
    })
    .join("\n");

  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="robots" content="noindex, nofollow">
<meta name="color-scheme" content="light dark">
<title>${escapeHtml(data.home)}: problems</title>
<style>
:root{--bg:#f6f4f0;--card:#fff;--text:#1c1b1a;--muted:#5f5b55;--line:#d9d4cc;--pill:#efebe4;--urgent:#c2361f;--major:#b86a00}
@media (prefers-color-scheme: dark){:root{--bg:#121212;--card:#1e1e1f;--text:#f2f0ec;--muted:#b3aea6;--line:#3a3836;--pill:#2a2928;--urgent:#ff7a63;--major:#ffb547}}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--text);font:16px/1.5 -apple-system,BlinkMacSystemFont,"SF Pro Text","Helvetica Neue",Arial,sans-serif;padding:24px 16px}
main{max-width:720px;margin:0 auto}
header{margin-bottom:20px}
h1{font-size:26px;line-height:1.2;margin:0 0 6px}
h2{font-size:20px;margin:0 0 8px}
h3{font-size:15px;margin:18px 0 8px;color:var(--muted);font-weight:600}
.card{background:var(--card);border:1px solid var(--line);border-radius:18px;padding:20px;margin-bottom:16px}
.muted,time{color:var(--muted);font-size:14px}
.facts{display:flex;flex-wrap:wrap;gap:6px;margin-bottom:8px}
.pill{background:var(--pill);border-radius:999px;padding:2px 10px;font-size:13px}
.sev-urgent{color:var(--urgent);font-weight:600}.sev-major{color:var(--major);font-weight:600}
.details{white-space:pre-wrap}
.photos{display:flex;flex-wrap:wrap;gap:8px;margin:10px 0}
.photos img{width:104px;height:104px;object-fit:cover;border-radius:12px;border:1px solid var(--line);display:block}
.timeline{list-style:none;margin:0;padding:0;border-left:2px solid var(--line)}
.timeline li{padding:0 0 14px 14px;position:relative}
.timeline li div{white-space:pre-wrap}
footer{color:var(--muted);font-size:13px;text-align:center;margin-top:24px}
</style>
</head>
<body>
<main>
<header>
<h1>${escapeHtml(data.home)}</h1>
${data.note ? `<p>${escapeHtml(data.note)}</p>` : ""}
<p class="muted">Shared from NestZone, read-only. Updated ${formatDateTime(data.generated_at, tz)}.</p>
</header>
${sections || `<section class="card"><p>Nothing to show here any more.</p></section>`}
<footer>This link works until ${formatDate(data.expires_at, tz)}, or until the home turns it off.</footer>
</main>
</body>
</html>`;
}

/** The page for a link that does not work (unknown, revoked or expired). */
export function renderGonePage(): string {
  return `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex, nofollow"><meta name="color-scheme" content="light dark"><title>NestZone</title>
<style>body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;padding:24px;font:17px/1.45 -apple-system,BlinkMacSystemFont,"Helvetica Neue",Arial,sans-serif;background:#f6f4f0;color:#1c1b1a}@media (prefers-color-scheme: dark){body{background:#121212;color:#f2f0ec}}main{max-width:420px;text-align:center}</style>
</head><body><main><h1>This link doesn't work any more</h1><p>It may have expired or been turned off. Ask the home for a new one.</p></main></body></html>`;
}
