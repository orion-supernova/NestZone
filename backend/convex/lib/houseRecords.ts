// Shared by the Problems records (convex/assets.ts, maintenance.ts,
// contacts.ts, issueShares.ts) and convex/issues.ts: text cleaning, money,
// links, and the one way a repair or a maintenance job becomes a chore.

import { ConvexError } from "convex/values";
import { Doc, Id } from "../_generated/dataModel";
import { MutationCtx } from "../_generated/server";

export const MAX_TEXT = 4000;
/** The largest amount any money field takes, in minor units. */
export const MAX_MINOR_UNITS = 1_000_000_000_000;
/** Photos one asset keeps. */
export const MAX_ASSET_PHOTOS = 6;

export function invalid(message: string): ConvexError<{ code: string; message: string }> {
  return new ConvexError({ code: "INVALID", message });
}

/** Trimmed and cut to `limit`, or undefined when empty. */
export function clean(value: string | undefined | null, limit = MAX_TEXT): string | undefined {
  const trimmed = value?.trim();
  return trimmed ? trimmed.slice(0, limit) : undefined;
}

/** A whole, positive, representable amount in minor units. */
export function requireMinor(amount: number, label = "An amount"): number {
  if (!Number.isFinite(amount) || Math.round(amount) !== amount) {
    throw invalid(`${label} has to be a whole number of cents`);
  }
  if (amount < 0) throw invalid(`${label} can't be negative`);
  if (amount > MAX_MINOR_UNITS) throw invalid(`${label} is too large`);
  return amount;
}

/** ISO 4217-shaped, upper case. */
export function cleanCurrency(code: string | undefined | null): string | undefined {
  const c = code?.trim().toUpperCase();
  if (!c) return undefined;
  if (!/^[A-Z]{3}$/.test(c)) throw invalid("A currency is three letters");
  return c;
}

/**
 * A currency code, or undefined when it is not three letters. For fields old
 * builds already send (issues' `currency`): coerced, never refused.
 */
export function coerceCurrency(code: string | undefined | null): string | undefined {
  const c = code?.trim().toUpperCase();
  return c && /^[A-Z]{3}$/.test(c) ? c : undefined;
}

/** An http(s) URL, or undefined. Anything else is refused, never stored. */
export function cleanUrl(value: string | undefined | null): string | undefined {
  const t = clean(value, 1000);
  if (!t) return undefined;
  let url: URL;
  try {
    url = new URL(t);
  } catch {
    throw invalid("That link doesn't look right");
  }
  if (url.protocol !== "https:" && url.protocol !== "http:") throw invalid("Only web links");
  return url.toString();
}

/** A plausible email, lower-cased, or undefined. */
export function cleanEmail(value: string | undefined | null): string | undefined {
  const t = clean(value, 200)?.toLowerCase();
  if (!t) return undefined;
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(t)) throw invalid("That email doesn't look right");
  return t;
}

/** Digits, spaces and the usual phone punctuation, or undefined. */
export function cleanPhone(value: string | undefined | null): string | undefined {
  const t = clean(value, 40);
  if (!t) return undefined;
  if (!/^[0-9+()\-.\s/]{3,40}$/.test(t)) throw invalid("That phone number doesn't look right");
  return t;
}

/** `undefined` leaves a field alone, `null` clears it, a value sets it. */
export function patchValue<T>(next: T | null | undefined, current: T | undefined): T | undefined {
  if (next === undefined) return current;
  return next ?? undefined;
}

/**
 * Inserts a maintenance chore: the one shape `issues:makeChore` and
 * `maintenance:makeChore` (and its sweep) share, so a repair and a recurring
 * job land on the task list the same way.
 */
export async function insertChore(
  ctx: MutationCtx,
  fields: {
    homeId: Id<"homes">;
    title: string;
    description?: string;
    createdBy: Id<"users">;
    assignee?: Id<"users">;
    priority: "low" | "medium" | "high";
    dueDate?: number;
    issueId?: Id<"issues">;
  },
): Promise<Id<"tasks">> {
  const now = Date.now();
  return await ctx.db.insert("tasks", {
    home_id: fields.homeId,
    title: fields.title,
    description: fields.description,
    created_by: fields.createdBy,
    updated_by: fields.createdBy,
    assigned_to: fields.assignee,
    is_completed: false,
    priority: fields.priority,
    type: "maintenance",
    due_date: fields.dueDate,
    ...(fields.issueId ? { issue_id: fields.issueId } : {}),
    created: now,
    updated: now,
  });
}

/** Problem severity in the task list's vocabulary. */
export function priorityFor(severity: Doc<"issues">["severity"]): "low" | "medium" | "high" {
  return severity === "urgent" ? "high" : severity === "major" ? "medium" : "low";
}

/** The asset or contact, if it is this house's; refuses anything else. */
export async function requireHouseRow<T extends "home_assets" | "home_contacts">(
  ctx: MutationCtx,
  table: T,
  id: Id<T>,
  homeId: Id<"homes">,
): Promise<Doc<T>> {
  const row = (await ctx.db.get(id)) as Doc<T> | null;
  if (!row || (row as unknown as { home_id: Id<"homes"> }).home_id !== homeId) {
    throw new ConvexError({ code: "NOT_FOUND" });
  }
  return row;
}
