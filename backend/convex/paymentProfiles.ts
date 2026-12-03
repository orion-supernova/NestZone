// "How to pay me": the details a housemate needs to send a person money in
// their own banking app (an IBAN to copy, a revolut.me or paypal.me link, a
// Swish number). NestZone never holds or moves money, and never keeps card
// data: these are handed to another app, and recording the payment stays a
// separate tap (`finance:settle`), confirmed by the receiver.
//
// Per person, not per home: the same IBAN is good in every house, and one row
// is simpler to delete. Personal data, so:
//   - only the owner writes it (`set`), and reads it whole (`mine`);
//   - `forHome` shows it only to the people the owner currently shares that
//     home with, never through `publicUser`; leaving a home ends it there
//     with nothing to clean up, because nothing is copied per home;
//   - account deletion deletes the row (`users:deleteAccountStep`).
// Free: settling a debt is never behind Plus.

import { query, mutation } from "./_generated/server";
import { ConvexError, v } from "convex/values";
import { Doc } from "./_generated/dataModel";
import { requireUser, requireHomeMember } from "./lib/auth";

const MAX_HOLDER = 70; // the SEPA limit for a name

function invalid(field: string): ConvexError<{ code: string; field: string }> {
  return new ConvexError({ code: "INVALID_PAYMENT_DETAIL", field });
}

/**
 * ISO 13616: two letters, two check digits, then up to 30 letters and digits,
 * whose mod-97 (letters as 10-35, the first four moved to the end) is 1.
 */
export function normaliseIban(raw: string): string | null {
  const iban = raw.replace(/[\s-]/g, "").toUpperCase();
  if (!/^[A-Z]{2}\d{2}[A-Z0-9]{11,30}$/.test(iban)) return null;
  const moved = iban.slice(4) + iban.slice(0, 4);
  let rest = 0;
  for (const ch of moved) {
    const code = ch.charCodeAt(0);
    const digits = code >= 65 ? String(code - 55) : ch;
    for (const d of digits) rest = (rest * 10 + Number(d)) % 97;
  }
  return rest === 1 ? iban : null;
}

/**
 * Whether free text might carry a card or account number: all digits, or a
 * run of twelve or more digits with spaces and dashes ignored (every card
 * number, Luhn-valid or not, is 12 to 19 digits). Never stored: this table
 * holds no card data.
 */
export function carriesNumber(text: string): boolean {
  const compact = text.replace(/[\s-]/g, "");
  return /^\d+$/.test(compact) || /\d{12,}/.test(compact);
}

/** A revolut.me handle: what follows revolut.me/ or @, lower case. */
export function normaliseRevolut(raw: string): string | null {
  const handle = raw
    .trim()
    .replace(/^https?:\/\//i, "")
    .replace(/^(www\.)?revolut\.me\//i, "")
    .replace(/^@/, "")
    .replace(/\/+$/, "")
    .toLowerCase();
  return /^[a-z0-9][a-z0-9._-]{2,31}$/.test(handle) && !carriesNumber(handle) ? handle : null;
}

/** A paypal.me name: letters and digits, up to 20, as typed. */
export function normalisePaypal(raw: string): string | null {
  const name = raw
    .trim()
    .replace(/^https?:\/\//i, "")
    .replace(/^(www\.)?paypal\.me\//i, "")
    .replace(/^@/, "")
    .replace(/\/.*$/, "");
  return /^[A-Za-z0-9]{1,20}$/.test(name) && !carriesNumber(name) ? name : null;
}

/**
 * A Swish number: a Swedish mobile (07X XXX XX XX, also written +46 7...)
 * or a business number (123 XXX XX XX). Stored as 07XXXXXXXX / 123XXXXXXX.
 */
export function normaliseSwish(raw: string): string | null {
  let n = raw.replace(/[\s\-()]/g, "");
  if (n.startsWith("+46")) n = "0" + n.slice(3);
  else if (n.startsWith("0046")) n = "0" + n.slice(4);
  else if (/^467\d{8}$/.test(n)) n = "0" + n.slice(2);
  return /^07\d{8}$/.test(n) || /^123\d{7}$/.test(n) ? n : null;
}

/** A name, never a number: a long run of digits there is a card or an account. */
function cleanHolder(raw: string): string | null {
  const name = raw.trim().replace(/\s+/g, " ");
  if (!name || name.length > MAX_HOLDER) return null;
  if (/\d{6,}/.test(name.replace(/[\s-]/g, "")) || carriesNumber(name)) return null;
  return name;
}

type Profile = Pick<
  Doc<"payment_profiles">,
  "iban" | "account_holder" | "revolut" | "swish" | "paypal"
>;

function shape(row: Doc<"payment_profiles">) {
  return {
    user_id: row.user_id,
    iban: row.iban ?? null,
    account_holder: row.account_holder ?? null,
    revolut: row.revolut ?? null,
    swish: row.swish ?? null,
    paypal: row.paypal ?? null,
    updated: row.updated,
  };
}

const nullableText = v.optional(v.union(v.string(), v.null()));

/**
 * Sets the caller's own details. Each field: absent keeps it, `null` or an
 * empty string clears it, anything else is checked and normalised, or refused
 * with `INVALID_PAYMENT_DETAIL` naming the field. Clearing every field deletes
 * the row. Returns what is stored now, or null.
 */
export const set = mutation({
  args: {
    iban: nullableText,
    accountHolder: nullableText,
    revolut: nullableText,
    swish: nullableText,
    paypal: nullableText,
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const existing = await ctx.db
      .query("payment_profiles")
      .withIndex("by_user", (q) => q.eq("user_id", user._id))
      .unique();

    const pick = (
      value: string | null | undefined,
      current: string | undefined,
      normalise: (raw: string) => string | null,
      field: string,
    ): string | undefined => {
      if (value === undefined) return current;
      if (value === null || !value.trim()) return undefined;
      const clean = normalise(value);
      if (clean === null) throw invalid(field);
      return clean;
    };

    const next: Profile = {
      iban: pick(args.iban, existing?.iban, normaliseIban, "iban"),
      account_holder: pick(args.accountHolder, existing?.account_holder, cleanHolder, "accountHolder"),
      revolut: pick(args.revolut, existing?.revolut, normaliseRevolut, "revolut"),
      swish: pick(args.swish, existing?.swish, normaliseSwish, "swish"),
      paypal: pick(args.paypal, existing?.paypal, normalisePaypal, "paypal"),
    };
    const empty = Object.values(next).every((value) => value === undefined);

    if (empty) {
      if (existing) await ctx.db.delete(existing._id);
      return null;
    }
    const now = Date.now();
    if (existing) {
      await ctx.db.patch(existing._id, { ...next, updated: now });
      const row = await ctx.db.get(existing._id);
      return row ? shape(row) : null;
    }
    const id = await ctx.db.insert("payment_profiles", { user_id: user._id, ...next, updated: now });
    const row = await ctx.db.get(id);
    return row ? shape(row) : null;
  },
});

/** The caller's own details, or null. */
export const mine = query({
  args: {},
  handler: async (ctx) => {
    const user = await requireUser(ctx);
    const row = await ctx.db
      .query("payment_profiles")
      .withIndex("by_user", (q) => q.eq("user_id", user._id))
      .unique();
    return row ? shape(row) : null;
  },
});

/**
 * The details of everyone currently in this home who has set any, the
 * caller's own included. Only for members: a person who has left is not
 * listed, whatever they still owe.
 */
export const forHome = query({
  args: { homeId: v.id("homes") },
  handler: async (ctx, { homeId }) => {
    const home = await requireHomeMember(ctx, homeId);
    const rows = await Promise.all(
      (home.members ?? []).map((userId) =>
        ctx.db
          .query("payment_profiles")
          .withIndex("by_user", (q) => q.eq("user_id", userId))
          .unique(),
      ),
    );
    return rows.flatMap((row) => (row ? [shape(row)] : []));
  },
});
