// Documents on money: the invoice on a bill, the PDF receipt on an expense.
//
// One row per file in `money_files`, whatever it hangs off, so a bill and an
// expense share one way in, one way out and one report kind. An expense's
// receipt *photos* stay where 2.1.0 put them (`expenses.receipts`): builds
// before 2.2.0 draw that array as pictures, and a PDF in it would be a broken
// image they cannot be patched out of. Everything new goes here.
//
// The helpers below are the only things that delete a row, and every one of
// them frees the file through `discardFile`, so a reported document is kept
// for the moderators until its report is settled.

import { Doc, Id } from "../_generated/dataModel";
import { MutationCtx, QueryCtx } from "../_generated/server";
import { discardFile } from "./moderation";

export type MoneyFileParent = "expense" | "bill";

/** Documents one bill or expense keeps at most. */
export const MAX_MONEY_FILES = 6;
/** A PDF's size limit. A scanned lease is a few megabytes; this is the ceiling. */
export const MAX_PDF_BYTES = 20 * 1024 * 1024;
/** A photo's, after the phone compressed it. */
export const MAX_IMAGE_BYTES = 8 * 1024 * 1024;
/** The small copy's. */
export const MAX_THUMB_BYTES = 1024 * 1024;

const IMAGE_TYPES = new Set(["image/jpeg", "image/jpg", "image/png", "image/heic", "image/heif"]);

/** What a stored file is, by the content type it was uploaded with. */
export function moneyFileType(contentType: string | undefined): "image" | "pdf" | null {
  const type = (contentType ?? "").split(";")[0].trim().toLowerCase();
  if (type === "application/pdf") return "pdf";
  if (IMAGE_TYPES.has(type)) return "image";
  return null;
}

/** The documents on one bill or expense, oldest first. */
export async function moneyFilesOf(
  ctx: QueryCtx | MutationCtx,
  parentId: string,
): Promise<Doc<"money_files">[]> {
  return await ctx.db
    .query("money_files")
    .withIndex("by_parent", (q) => q.eq("parent_id", parentId))
    // Twice the cap: a row a retried write doubled is still found and freed.
    .take(MAX_MONEY_FILES * 2);
}

/** Takes one document off and frees its file and small copy. */
export async function detachMoneyFile(ctx: MutationCtx, row: Doc<"money_files">): Promise<void> {
  await ctx.db.delete(row._id);
  await discardFile(ctx, row.file);
  if (row.thumb && row.thumb !== row.file) await discardFile(ctx, row.thumb);
}

/** Frees every document of a bill or expense that has gone. */
export async function discardMoneyFiles(ctx: MutationCtx, parentId: string): Promise<number> {
  const rows = await moneyFilesOf(ctx, parentId);
  for (const row of rows) await detachMoneyFile(ctx, row);
  return rows.length;
}

/** The row a storage id belongs to, by the file or by its small copy. */
export async function moneyFileByStorage(
  ctx: QueryCtx | MutationCtx,
  storageId: Id<"_storage">,
): Promise<Doc<"money_files"> | null> {
  return await ctx.db
    .query("money_files")
    .withIndex("by_file", (q) => q.eq("file", storageId))
    .first();
}

/**
 * How many documents each bill (or expense) in a house carries, and the first
 * one's small copy. One bounded index range for the whole house, so a list of
 * bills costs one read more, not one per bill.
 */
export async function moneyFileSummary(
  ctx: QueryCtx | MutationCtx,
  homeId: Id<"homes">,
  parent: MoneyFileParent,
): Promise<Map<string, { count: number; thumb: Id<"_storage"> | undefined }>> {
  const rows = await ctx.db
    .query("money_files")
    .withIndex("by_home_parent", (q) => q.eq("home_id", homeId).eq("parent", parent))
    // Newest first: past the bound it is the oldest that lose their count.
    .order("desc")
    .take(600);
  const out = new Map<string, { count: number; thumb: Id<"_storage"> | undefined }>();
  for (const row of rows) {
    const kept = out.get(row.parent_id);
    if (kept) {
      kept.count += 1;
      // Older as it goes, so the last one kept is the first document's.
      if (row.thumb) kept.thumb = row.thumb;
    } else {
      out.set(row.parent_id, { count: 1, thumb: row.thumb });
    }
  }
  return out;
}
