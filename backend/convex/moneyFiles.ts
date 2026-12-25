// Documents on a bill or an expense (2.2.0): photos, scans and PDFs.
//
// The invoice on the electricity bill, the lease on the rent, the PDF receipt
// a shop emailed. See lib/moneyFiles.ts for why this is a table of its own and
// not another array on the expense.
//
// Who may do what follows the receipts beside it (`finance:attachReceipts`):
// any member reads and attaches; whoever attached a document, wrote the thing
// it is on, or is the bill's responsible person may take it off. Attaching to
// a bill is a Plus write, as every bill write is; attaching to an expense is
// free, as a receipt photo is; taking one off never refuses.

import { ConvexError, v } from "convex/values";
import { mutation, query } from "./_generated/server";
import type { MutationCtx, QueryCtx } from "./_generated/server";
import { Doc, Id } from "./_generated/dataModel";
import { requireUser, requireHomeMember, requireDocHome } from "./lib/auth";
import { requirePro } from "./lib/pro";
import { claimNewFile } from "./lib/files";
import {
  MAX_IMAGE_BYTES,
  MAX_MONEY_FILES,
  MAX_PDF_BYTES,
  MAX_THUMB_BYTES,
  MoneyFileParent,
  detachMoneyFile,
  moneyFileType,
  moneyFilesOf,
} from "./lib/moneyFiles";

const parentKind = v.union(v.literal("expense"), v.literal("bill"));

/** The longest name kept. A name is a label, not a path. */
const MAX_NAME = 120;

function refuse(code: string, message: string): ConvexError<{ code: string; message: string }> {
  return new ConvexError({ code, message });
}

/**
 * The bill or expense a document hangs off, if it is still there. `null` for
 * an id that is not one, or one that has gone.
 */
async function loadParent(
  ctx: QueryCtx | MutationCtx,
  parent: MoneyFileParent,
  parentId: string,
): Promise<Doc<"expenses"> | Doc<"bills"> | null> {
  if (parent === "expense") {
    const id = ctx.db.normalizeId("expenses", parentId);
    return id ? await ctx.db.get(id) : null;
  }
  const id = ctx.db.normalizeId("bills", parentId);
  return id ? await ctx.db.get(id) : null;
}

/** A one-shot URL to upload a document or its small copy to. */
export const uploadUrl = mutation({
  args: { homeId: v.id("homes") },
  handler: async (ctx, { homeId }) => {
    await requireHomeMember(ctx, homeId);
    return await ctx.storage.generateUploadUrl();
  },
});

/**
 * Attaches freshly uploaded documents, up to `MAX_MONEY_FILES` on one bill or
 * expense. What a file *is* comes from the content type storage recorded, not
 * from the phone: only pictures and PDFs, each under its size limit. A file
 * that is refused stays unclaimed and the weekly reaper takes it.
 */
export const attach = mutation({
  args: {
    parent: parentKind,
    parentId: v.string(),
    files: v.array(
      v.object({
        file: v.id("_storage"),
        thumb: v.optional(v.id("_storage")),
        name: v.optional(v.string()),
        pages: v.optional(v.number()),
      }),
    ),
  },
  handler: async (ctx, { parent, parentId, files }) => {
    const user = await requireUser(ctx);
    const doc = await loadParent(ctx, parent, parentId);
    if (!doc) throw new ConvexError({ code: "NOT_FOUND" });
    const home = await requireDocHome(ctx, doc, parent === "bill" ? "Bill" : "Expense");
    if (parent === "bill") await requirePro(ctx, home, "finance");

    const have = await moneyFilesOf(ctx, doc._id);
    let room = MAX_MONEY_FILES - have.length;

    const seen = new Set<string>(have.flatMap((row) => [row.file, ...(row.thumb ? [row.thumb] : [])]));
    // A repeat of a write that landed is not one too many.
    if (room <= 0 && files.some((entry) => !seen.has(entry.file))) {
      throw refuse("TOO_MANY", `At most ${MAX_MONEY_FILES} documents here`);
    }
    const now = Date.now();
    let added = 0;
    for (const entry of files) {
      if (room <= 0) break;
      if (seen.has(entry.file)) continue;
      const stored = await ctx.db.system.get("_storage", entry.file);
      if (!stored) throw new ConvexError({ code: "NOT_FOUND" });
      const type = moneyFileType(stored.contentType);
      if (!type) throw refuse("UNSUPPORTED", "Only photos and PDFs can be attached");
      if (stored.size > (type === "pdf" ? MAX_PDF_BYTES : MAX_IMAGE_BYTES)) {
        throw refuse("TOO_LARGE", "That file is too large");
      }

      // The small copy is optional and never worth refusing the document for:
      // one that is not a small picture is simply not kept.
      let thumb: Id<"_storage"> | undefined;
      if (entry.thumb && entry.thumb !== entry.file && !seen.has(entry.thumb)) {
        const small = await ctx.db.system.get("_storage", entry.thumb);
        if (small && moneyFileType(small.contentType) === "image" && small.size <= MAX_THUMB_BYTES) {
          thumb = entry.thumb;
        }
      }

      // Only files nothing has claimed yet: removing the document deletes
      // them, so one that belongs to a problem or a recipe must not get in.
      await claimNewFile(ctx, entry.file, { homeId: home._id, userId: user._id, kind: "money_file" });
      if (thumb) {
        await claimNewFile(ctx, thumb, { homeId: home._id, userId: user._id, kind: "money_thumb" });
      }

      const name = entry.name?.trim().slice(0, MAX_NAME);
      const pages = entry.pages !== undefined && Number.isFinite(entry.pages)
        ? Math.max(1, Math.min(Math.floor(entry.pages), 9999))
        : undefined;
      await ctx.db.insert("money_files", {
        home_id: home._id,
        parent,
        parent_id: doc._id,
        file: entry.file,
        ...(thumb ? { thumb } : {}),
        type,
        ...(name ? { name } : {}),
        size: stored.size,
        ...(type === "pdf" && pages !== undefined ? { pages } : {}),
        uploaded_by: user._id,
        // Strictly increasing within the call, so the order picked is kept.
        created: now + added,
      });
      seen.add(entry.file);
      if (thumb) seen.add(thumb);
      room -= 1;
      added += 1;
    }
    return { added };
  },
});

/**
 * Takes a document off and frees it. Whoever attached it, whoever wrote the
 * bill or expense, and a bill's responsible person may; anybody may once the
 * thing it was on has gone. Never refuses for Plus.
 */
export const remove = mutation({
  args: { id: v.id("money_files") },
  handler: async (ctx, { id }) => {
    const user = await requireUser(ctx);
    const row = await ctx.db.get(id);
    if (!row) return { removed: false };
    await requireHomeMember(ctx, row.home_id);
    const doc = await loadParent(ctx, row.parent, row.parent_id);
    const allowed =
      !doc ||
      row.uploaded_by === user._id ||
      doc.created_by === user._id ||
      ("responsible" in doc && doc.responsible === user._id);
    if (!allowed) throw new ConvexError({ code: "FORBIDDEN" });
    await detachMoneyFile(ctx, row);
    return { removed: true };
  },
});

/**
 * The documents on one bill or expense, oldest first, with URLs the phone can
 * open. Empty for something that has gone. `canRemove` is the server's answer
 * to who may take each one off, so the screen and `remove` cannot disagree.
 */
export const forParent = query({
  args: { parent: parentKind, parentId: v.string() },
  handler: async (ctx, { parent, parentId }) => {
    const user = await requireUser(ctx);
    const doc = await loadParent(ctx, parent, parentId);
    if (!doc) return [];
    await requireDocHome(ctx, doc, parent === "bill" ? "Bill" : "Expense");
    const owns =
      doc.created_by === user._id || ("responsible" in doc && doc.responsible === user._id);
    const rows = (await moneyFilesOf(ctx, doc._id)).slice(0, MAX_MONEY_FILES);
    return await Promise.all(
      rows.map(async (row) => {
        const [url, thumbUrl] = await Promise.all([
          ctx.storage.getUrl(row.file),
          row.thumb ? ctx.storage.getUrl(row.thumb) : Promise.resolve(null),
        ]);
        return {
          _id: row._id,
          file: row.file,
          url,
          // A photo with no small copy is its own; a PDF without one has none.
          thumbUrl: thumbUrl ?? (row.type === "image" ? url : null),
          type: row.type,
          name: row.name ?? null,
          size: row.size,
          pages: row.pages ?? null,
          uploadedBy: row.uploaded_by,
          created: row.created,
          canRemove: owns || row.uploaded_by === user._id,
        };
      }),
    );
  },
});
