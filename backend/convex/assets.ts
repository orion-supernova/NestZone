// Appliances and warranties: the house's record of the things that break.
//
// Part of House problems, so Plus (`issues`): every write refuses for a free
// house except the removes; every read stays open. A problem names an asset
// (`issues.asset_id`), and that link is the whole repair history: the
// problems filed against it, and what they cost (their `expenses.issue_id`),
// summed per currency, never across currencies.
//
// Photos ride the problems' upload URL (`issues:uploadUrl`) and are the same
// pair a problem keeps (`photos` / `photo_thumbs`): claimed as new by this
// house (lib/files.ts `claimNewFile`, so a problem's photo can't be attached
// here and deleted from under it), freed through `discardFile`.
//
// A daily sweep (crons.ts) tells the house once, 30 days before a warranty
// ends (`reminded` keyed `<warranty_until>:30d`, so a new date re-arms it).

import { v } from "convex/values";
import { internalMutation, mutation, query, MutationCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import { Doc, Id } from "./_generated/dataModel";
import { requireDocHome, requireHomeMember, requireUser } from "./lib/auth";
import { proAllows, requirePro } from "./lib/pro";
import { claimNewFile } from "./lib/files";
import { discardFile } from "./lib/moderation";
import { assetKind } from "./lib/recordTables";
import {
  MAX_ASSET_PHOTOS,
  clean,
  cleanCurrency,
  cleanUrl,
  invalid,
  patchValue,
  requireMinor,
} from "./lib/houseRecords";

const DAY_MS = 24 * 60 * 60 * 1000;
/** Assets a house lists. Far past a real house's appliances. */
const LIST_CAP = 500;
/** Problems an asset's history reads. */
const HISTORY_CAP = 100;
/** How long before a warranty ends the house hears about it. */
const WARRANTY_NOTICE_DAYS = 30;
/** Assets per warranty sweep page; the sweep chains itself. */
const WARRANTY_SWEEP_PAGE = 100;

type Asset = Doc<"home_assets">;

async function photoRefs(
  ctx: { storage: { getUrl: (id: Id<"_storage">) => Promise<string | null> } },
  asset: Asset,
): Promise<{ id: Id<"_storage">; url: string; thumb_url: string }[]> {
  const photos = asset.photos ?? [];
  if (photos.length === 0) return [];
  const thumbs = asset.photo_thumbs ?? [];
  const [full, small] = await Promise.all([
    Promise.all(photos.map((id) => ctx.storage.getUrl(id))),
    Promise.all(photos.map((id, i) => ctx.storage.getUrl(thumbs[i] ?? id))),
  ]);
  return photos.flatMap((id, i) => {
    const url = full[i];
    if (url === null) return [];
    return [{ id, url, thumb_url: small[i] ?? url }];
  });
}

async function claimPhotos(
  ctx: MutationCtx,
  homeId: Id<"homes">,
  userId: Id<"users">,
  photos: Id<"_storage">[],
  thumbs: Id<"_storage">[] | undefined,
): Promise<void> {
  if (thumbs && thumbs.length !== photos.length) throw invalid("One thumbnail per photo");
  // Each id is claimed once: a thumbnail that is its own photo (an old build
  // sending the same id twice) is already claimed as the photo, and a second
  // `claimNewFile` would refuse it as taken.
  const photoIds = new Set(photos);
  for (const id of photoIds) await claimNewFile(ctx, id, { homeId, userId, kind: "asset_photo" });
  for (const id of new Set(thumbs ?? [])) {
    if (photoIds.has(id)) continue;
    await claimNewFile(ctx, id, { homeId, userId, kind: "asset_thumb" });
  }
}

/** Frees an asset's photos and thumbnails. */
export async function discardAssetPhotos(
  ctx: MutationCtx,
  asset: Pick<Asset, "photos" | "photo_thumbs">,
): Promise<number> {
  const ids = new Set<Id<"_storage">>([...(asset.photos ?? []), ...(asset.photo_thumbs ?? [])]);
  for (const id of ids) await discardFile(ctx, id);
  return ids.size;
}

// MARK: - Reads

/** The house's assets, by name, each with its first thumbnail. Live. */
export const list = query({
  args: { homeId: v.id("homes") },
  handler: async (ctx, { homeId }) => {
    await requireHomeMember(ctx, homeId);
    const rows = await ctx.db
      .query("home_assets")
      .withIndex("by_home", (q) => q.eq("home_id", homeId))
      .take(LIST_CAP);
    const now = Date.now();
    const out = await Promise.all(
      rows.map(async (a) => {
        const first = a.photo_thumbs?.[0] ?? a.photos?.[0];
        return {
          _id: a._id,
          name: a.name,
          kind: a.kind,
          brand: a.brand ?? null,
          model: a.model ?? null,
          room: a.room ?? null,
          warranty_until: a.warranty_until ?? null,
          under_warranty: a.warranty_until !== undefined && a.warranty_until > now,
          thumb_url: first ? await ctx.storage.getUrl(first) : null,
          photo_count: a.photos?.length ?? 0,
        };
      }),
    );
    return out.sort((x, y) => x.name.localeCompare(y.name));
  },
});

/**
 * One asset with its photos, its repair history (the problems that name it,
 * newest first), what they cost per currency, and its maintenance jobs.
 */
export const detail = query({
  args: { id: v.id("home_assets") },
  handler: async (ctx, { id }) => {
    const asset = await ctx.db.get(id);
    if (!asset) return null;
    await requireDocHome(ctx, asset, "Asset");
    const [photos, issues, jobs] = await Promise.all([
      photoRefs(ctx, asset),
      ctx.db
        .query("issues")
        .withIndex("by_asset", (q) => q.eq("asset_id", id))
        .order("desc")
        .take(HISTORY_CAP),
      ctx.db
        .query("maintenance_tasks")
        .withIndex("by_asset", (q) => q.eq("asset_id", id))
        .take(50),
    ]);
    const mine = issues.filter((i) => i.home_id === asset.home_id);
    const expenses = (
      await Promise.all(
        mine.map((i) =>
          ctx.db
            .query("expenses")
            .withIndex("by_issue", (q) => q.eq("issue_id", i._id))
            .take(100),
        ),
      )
    ).flat();
    const spent = new Map<string, number>();
    const perIssue = new Map<string, Map<string, number>>();
    for (const e of expenses) {
      if (e.home_id !== asset.home_id || !e.issue_id) continue;
      spent.set(e.currency, (spent.get(e.currency) ?? 0) + e.amount);
      const m = perIssue.get(e.issue_id) ?? new Map<string, number>();
      m.set(e.currency, (m.get(e.currency) ?? 0) + e.amount);
      perIssue.set(e.issue_id, m);
    }
    const now = Date.now();
    return {
      asset: {
        ...asset,
        photo_refs: photos,
        under_warranty: asset.warranty_until !== undefined && asset.warranty_until > now,
      },
      repairs: mine.map((i) => ({
        _id: i._id,
        title: i.title ?? "",
        status: i.status,
        severity: i.severity,
        is_open: i.is_open,
        created: i.created ?? i._creationTime,
        resolved_at: i.resolved_at ?? null,
        resolution: i.resolution ?? null,
        spent: [...(perIssue.get(i._id)?.entries() ?? [])].map(([currency, amount]) => ({ currency, amount })),
      })),
      /** What its repairs cost, one total per currency. */
      spent: [...spent.entries()]
        .map(([currency, amount]) => ({ currency, amount }))
        .sort((a, b) => b.amount - a.amount),
      repair_count: mine.length,
      maintenance: jobs
        .filter((j) => j.home_id === asset.home_id)
        .map((j) => ({ _id: j._id, title: j.title, every: j.every, next_due: j.next_due, last_done_at: j.last_done_at ?? null })),
    };
  },
});

// MARK: - Writes

const assetFields = {
  brand: v.optional(v.union(v.string(), v.null())),
  model: v.optional(v.union(v.string(), v.null())),
  serial: v.optional(v.union(v.string(), v.null())),
  room: v.optional(v.union(v.string(), v.null())),
  boughtAt: v.optional(v.union(v.number(), v.null())),
  warrantyUntil: v.optional(v.union(v.number(), v.null())),
  /** Minor units; `currency` with it. */
  price: v.optional(v.union(v.number(), v.null())),
  currency: v.optional(v.union(v.string(), v.null())),
  manualUrl: v.optional(v.union(v.string(), v.null())),
  notes: v.optional(v.union(v.string(), v.null())),
};

export const create = mutation({
  args: {
    homeId: v.id("homes"),
    name: v.string(),
    kind: assetKind,
    ...assetFields,
    photos: v.optional(v.array(v.id("_storage"))),
    photoThumbs: v.optional(v.array(v.id("_storage"))),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    await requirePro(ctx, home, "issues");
    const name = clean(args.name, 120);
    if (!name) throw invalid("Give it a name");
    const price = args.price == null ? undefined : requireMinor(args.price, "A price");
    const currency = cleanCurrency(args.currency);
    if (price !== undefined && !currency) throw invalid("A price needs its currency");
    const photos = (args.photos ?? []).slice(0, MAX_ASSET_PHOTOS);
    const thumbs = args.photoThumbs?.slice(0, MAX_ASSET_PHOTOS);
    await claimPhotos(ctx, home._id, user._id, photos, thumbs);
    const now = Date.now();
    return await ctx.db.insert("home_assets", {
      home_id: home._id,
      name,
      kind: args.kind,
      brand: clean(args.brand, 80),
      model: clean(args.model, 80),
      serial: clean(args.serial, 80),
      room: clean(args.room, 80),
      bought_at: args.boughtAt ?? undefined,
      warranty_until: args.warrantyUntil ?? undefined,
      price,
      currency,
      manual_url: cleanUrl(args.manualUrl),
      photos: photos.length ? photos : undefined,
      photo_thumbs: thumbs?.length ? thumbs : undefined,
      photo_uploaders: photos.length ? photos.map(() => user._id) : undefined,
      notes: clean(args.notes),
      reminded: [],
      created_by: user._id,
      created: now,
      updated: now,
    });
  },
});

/** Every field: absent leaves it, `null` clears it. */
export const update = mutation({
  args: {
    id: v.id("home_assets"),
    name: v.optional(v.string()),
    kind: v.optional(assetKind),
    ...assetFields,
  },
  handler: async (ctx, { id, ...f }) => {
    const asset = await ctx.db.get(id);
    if (!asset) throw invalid("Asset not found");
    const home = await requireDocHome(ctx, asset, "Asset");
    await requirePro(ctx, home, "issues");
    const name = f.name === undefined ? asset.name : clean(f.name, 120);
    if (!name) throw invalid("Give it a name");
    const price = f.price === undefined ? asset.price : f.price === null ? undefined : requireMinor(f.price, "A price");
    const currency = f.currency === undefined ? asset.currency : cleanCurrency(f.currency);
    if (price !== undefined && !currency) throw invalid("A price needs its currency");
    const warranty = patchValue(f.warrantyUntil, asset.warranty_until);
    const text = (next: string | null | undefined, current: string | undefined, limit: number) =>
      next === undefined ? current : clean(next, limit);
    await ctx.db.patch(id, {
      name,
      kind: f.kind ?? asset.kind,
      brand: text(f.brand, asset.brand, 80),
      model: text(f.model, asset.model, 80),
      serial: text(f.serial, asset.serial, 80),
      room: text(f.room, asset.room, 80),
      bought_at: patchValue(f.boughtAt, asset.bought_at),
      warranty_until: warranty,
      price,
      currency,
      manual_url: f.manualUrl === undefined ? asset.manual_url : cleanUrl(f.manualUrl),
      notes: text(f.notes, asset.notes, 4000),
      // A new date is a new warranty: its notice may fire.
      reminded: warranty === asset.warranty_until ? asset.reminded : [],
      updated: Date.now(),
    });
    return await ctx.db.get(id);
  },
});

/** Adds photos (with their thumbnails, one each) up to six. */
export const attachPhotos = mutation({
  args: {
    id: v.id("home_assets"),
    photos: v.array(v.id("_storage")),
    photoThumbs: v.optional(v.array(v.id("_storage"))),
  },
  handler: async (ctx, { id, photos, photoThumbs }) => {
    const user = await requireUser(ctx);
    const asset = await ctx.db.get(id);
    if (!asset) throw invalid("Asset not found");
    const home = await requireDocHome(ctx, asset, "Asset");
    await requirePro(ctx, home, "issues");
    const room = MAX_ASSET_PHOTOS - (asset.photos?.length ?? 0);
    if (room <= 0) throw invalid(`At most ${MAX_ASSET_PHOTOS} photos`);
    const adding = photos.slice(0, room);
    const thumbs = photoThumbs?.slice(0, room);
    await claimPhotos(ctx, home._id, user._id, adding, thumbs);
    const current = asset.photos ?? [];
    // Thumbnails stay parallel: a photo without one is its own.
    const currentThumbs = asset.photo_thumbs ?? current;
    // Who attached each photo, parallel to `photos`, so a report names them.
    const currentUploaders = current.map((_, i) => asset.photo_uploaders?.[i] ?? asset.created_by);
    await ctx.db.patch(id, {
      photos: [...current, ...adding],
      photo_thumbs: [...currentThumbs, ...(thumbs ?? adding)],
      photo_uploaders: [...currentUploaders, ...adding.map(() => user._id)],
      updated: Date.now(),
    });
    return await ctx.db.get(id);
  },
});

/**
 * Takes one photo (by its full-size id) and its thumbnail off an asset, by
 * index so the three arrays stay parallel, and frees both through
 * `discardFile` (held while a report is open). The member's remove and a
 * moderator's delete both come through here. False when it was not there.
 */
export async function detachAssetPhoto(
  ctx: MutationCtx,
  asset: Asset,
  photo: Id<"_storage">,
): Promise<boolean> {
  const photos = asset.photos ?? [];
  const index = photos.indexOf(photo);
  if (index < 0) return false;
  const thumbs = asset.photo_thumbs ?? [];
  const thumb = thumbs[index];
  await ctx.db.patch(asset._id, {
    photos: photos.filter((_, i) => i !== index),
    photo_thumbs: thumbs.length ? thumbs.filter((_, i) => i !== index) : undefined,
    photo_uploaders: asset.photo_uploaders?.filter((_, i) => i !== index),
    updated: Date.now(),
  });
  await discardFile(ctx, photo);
  if (thumb && thumb !== photo) await discardFile(ctx, thumb);
  return true;
}

/** Removes one photo and its thumbnail. Free, like every remove. */
export const removePhoto = mutation({
  args: { id: v.id("home_assets"), photo: v.id("_storage") },
  handler: async (ctx, { id, photo }) => {
    const asset = await ctx.db.get(id);
    if (!asset) return { ok: true };
    await requireDocHome(ctx, asset, "Asset");
    await detachAssetPhoto(ctx, asset, photo);
    return { ok: true };
  },
});

/**
 * Deletes an asset and its photos. Free. The problems and maintenance jobs
 * that named it stay, detached: a repair is still a repair.
 */
export const remove = mutation({
  args: { id: v.id("home_assets") },
  handler: async (ctx, { id }) => {
    const asset = await ctx.db.get(id);
    if (!asset) return { ok: true };
    await requireDocHome(ctx, asset, "Asset");
    const [issues, jobs] = await Promise.all([
      ctx.db.query("issues").withIndex("by_asset", (q) => q.eq("asset_id", id)).take(500),
      ctx.db.query("maintenance_tasks").withIndex("by_asset", (q) => q.eq("asset_id", id)).take(200),
    ]);
    await Promise.all([
      ...issues.map((i) => ctx.db.patch(i._id, { asset_id: undefined })),
      ...jobs.map((j) => ctx.db.patch(j._id, { asset_id: undefined })),
    ]);
    await ctx.db.delete(id);
    await discardAssetPhotos(ctx, asset);
    return { ok: true };
  },
});

// MARK: - Warranty notice

/** The key of a warranty's notice: per end date, so a new date re-arms it. */
export function warrantyKey(until: number): string {
  return `${until}:30d`;
}

/**
 * Daily (crons.ts): each warranty ending in the next 30 days is told to its
 * house once. The key is written in the same transaction that schedules the
 * push, so a rerun sends nothing twice. Category `issues` (silenced for a free
 * house by push.ts like every Problems push), topic `issues.reminders`.
 */
export const sweepWarranties = internalMutation({
  // Paged with a cursor and the same `now` for the whole pass, so an asset
  // already warned (or a big day) never holds back the rest.
  args: { cursor: v.optional(v.union(v.string(), v.null())), now: v.optional(v.number()) },
  returns: v.object({ sent: v.number() }),
  handler: async (ctx, args) => {
    const now = args.now ?? Date.now();
    const result = await ctx.db
      .query("home_assets")
      .withIndex("by_warranty", (q) =>
        q.gt("warranty_until", now).lte("warranty_until", now + WARRANTY_NOTICE_DAYS * DAY_MS),
      )
      .paginate({ cursor: args.cursor ?? null, numItems: WARRANTY_SWEEP_PAGE });
    if (!result.isDone) {
      await ctx.scheduler.runAfter(0, internal.assets.sweepWarranties, {
        cursor: result.continueCursor,
        now,
      });
    }
    const rows = result.page;
    let sent = 0;
    for (const asset of rows) {
      const until = asset.warranty_until;
      if (until === undefined) continue;
      const key = warrantyKey(until);
      if ((asset.reminded ?? []).includes(key)) continue;
      // A lapsed-Plus house is skipped without writing the key (no-op while
      // PRO_ENFORCE is off), so Plus coming back still hears it.
      const home = await ctx.db.get(asset.home_id);
      if (!home || !(await proAllows(ctx, home))) continue;
      await ctx.db.patch(asset._id, { reminded: [...(asset.reminded ?? []), key].slice(-10) });
      const days = Math.max(1, Math.ceil((until - now) / DAY_MS));
      await ctx.scheduler.runAfter(0, internal.push.notifyHome, {
        homeId: asset.home_id,
        title: "A warranty is ending",
        body: `${asset.name}: the warranty ends in ${days} ${days === 1 ? "day" : "days"}`,
        category: "issues",
        topic: "issues.reminders",
        link: `asset:${asset._id}`,
      });
      sent += 1;
    }
    return { sent };
  },
});
