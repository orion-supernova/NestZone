// The house's contacts book: the plumber, the electrician, the landlord, the
// cleaner. People the house calls, not people who sign in, so nothing here
// is anybody's account and nothing is pushed to them.
//
// Part of House problems, so Plus (`issues`) to add or edit; reading and
// removing stay free. A problem's visit names one (`issues.contact_id`,
// `issues:scheduleVisit` / `update`), which stamps `last_used_at` so the
// book sorts the people the house actually uses first. Deleting a contact
// detaches the problems that named it; the old free-text vendor fields on a
// problem are untouched and still read as the fallback.

import { v } from "convex/values";
import { mutation, query } from "./_generated/server";
import { requireDocHome, requireHomeMember, requireUser } from "./lib/auth";
import { requirePro } from "./lib/pro";
import { contactRole } from "./lib/recordTables";
import { clean, cleanEmail, cleanPhone, invalid } from "./lib/houseRecords";

const LIST_CAP = 300;
const MAX_CONTACTS = 200;

function cleanRating(value: number | null | undefined): number | undefined {
  if (value == null) return undefined;
  if (!Number.isInteger(value) || value < 1 || value > 5) throw invalid("A rating is 1 to 5");
  return value;
}

/** The book: most recently used first, then by name. Live. */
export const list = query({
  args: { homeId: v.id("homes") },
  handler: async (ctx, { homeId }) => {
    await requireHomeMember(ctx, homeId);
    const rows = await ctx.db
      .query("home_contacts")
      .withIndex("by_home", (q) => q.eq("home_id", homeId))
      .take(LIST_CAP);
    return rows.sort(
      (a, b) => (b.last_used_at ?? 0) - (a.last_used_at ?? 0) || a.name.localeCompare(b.name),
    );
  },
});

export const create = mutation({
  args: {
    homeId: v.id("homes"),
    name: v.string(),
    role: contactRole,
    phone: v.optional(v.string()),
    email: v.optional(v.string()),
    notes: v.optional(v.string()),
    rating: v.optional(v.number()),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    await requirePro(ctx, home, "issues");
    const name = clean(args.name, 120);
    if (!name) throw invalid("Give them a name");
    const count = await ctx.db
      .query("home_contacts")
      .withIndex("by_home", (q) => q.eq("home_id", home._id))
      .take(MAX_CONTACTS);
    if (count.length >= MAX_CONTACTS) throw invalid(`At most ${MAX_CONTACTS} contacts`);
    const now = Date.now();
    return await ctx.db.insert("home_contacts", {
      home_id: home._id,
      name,
      role: args.role,
      phone: cleanPhone(args.phone),
      email: cleanEmail(args.email),
      notes: clean(args.notes),
      rating: cleanRating(args.rating),
      created_by: user._id,
      created: now,
      updated: now,
    });
  },
});

/** Every field: absent leaves it, `null` clears it. */
export const update = mutation({
  args: {
    id: v.id("home_contacts"),
    name: v.optional(v.string()),
    role: v.optional(contactRole),
    phone: v.optional(v.union(v.string(), v.null())),
    email: v.optional(v.union(v.string(), v.null())),
    notes: v.optional(v.union(v.string(), v.null())),
    rating: v.optional(v.union(v.number(), v.null())),
  },
  handler: async (ctx, { id, ...f }) => {
    const contact = await ctx.db.get(id);
    if (!contact) throw invalid("Contact not found");
    const home = await requireDocHome(ctx, contact, "Contact");
    await requirePro(ctx, home, "issues");
    const name = f.name === undefined ? contact.name : clean(f.name, 120);
    if (!name) throw invalid("Give them a name");
    await ctx.db.patch(id, {
      name,
      role: f.role ?? contact.role,
      phone: f.phone === undefined ? contact.phone : cleanPhone(f.phone),
      email: f.email === undefined ? contact.email : cleanEmail(f.email),
      notes: f.notes === undefined ? contact.notes : clean(f.notes),
      rating: f.rating === undefined ? contact.rating : cleanRating(f.rating),
      updated: Date.now(),
    });
    return await ctx.db.get(id);
  },
});

/** Deletes a contact. Free. Problems that named it are detached. */
export const remove = mutation({
  args: { id: v.id("home_contacts") },
  handler: async (ctx, { id }) => {
    const contact = await ctx.db.get(id);
    if (!contact) return { ok: true };
    await requireDocHome(ctx, contact, "Contact");
    const issues = await ctx.db
      .query("issues")
      .withIndex("by_contact", (q) => q.eq("contact_id", id))
      .take(500);
    await Promise.all(issues.map((i) => ctx.db.patch(i._id, { contact_id: undefined })));
    await ctx.db.delete(id);
    return { ok: true };
  },
});
