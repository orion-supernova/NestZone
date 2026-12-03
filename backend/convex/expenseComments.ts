// Comments on an expense (2.1.0, free): "that was the big shop, the wine
// was mine", "paid the plumber in cash". Part of Money's basics.
//
// A comment is the house's record, like a message: it stays when its author
// leaves (readers tolerate an author who is gone), goes with the expense
// (`finance.cascadeExpense`) and with the house (HOME_TABLES). Only its author
// may edit or delete it. The people the expense is about hear it, addressed
// (`notifyUsers` with the house, so the feed row has the same audience), and
// heard whatever the plan: a comment is about a debt, which Plus never gates.

import { ConvexError, v } from "convex/values";
import { mutation, query } from "./_generated/server";
import type { MutationCtx } from "./_generated/server";
import { Doc, Id } from "./_generated/dataModel";
import { blockedEitherWay } from "./lib/moderation";
import { internal } from "./_generated/api";
import { requireDocHome, requireUser } from "./lib/auth";
import { expensePeople } from "./finance";

/** The longest comment kept. */
const MAX_BODY = 1000;
/** Comments one read returns, oldest first. A household writes a handful. */
const PAGE = 200;

function clean(body: string): string {
  const text = body.trim().slice(0, MAX_BODY);
  if (!text) throw new Error("Write something first");
  return text;
}

/**
 * Deletes a comment and takes it off its expense's count. The author's
 * `remove` and a moderator's delete (moderation.ts) both go through here.
 */
export async function deleteExpenseComment(ctx: MutationCtx, row: Doc<"expense_comments">) {
  await ctx.db.delete(row._id);
  const expense = await ctx.db.get(row.expense_id);
  if (expense) {
    await ctx.db.patch(expense._id, {
      comment_count: Math.max(0, (expense.comment_count ?? 1) - 1),
    });
  }
}

/**
 * An expense's comments, oldest first, at most 200 (the newest 200 when
 * there are more). Leaves out what the caller reported (`hidden_content`,
 * kind `expenseComment`) and anything by somebody either of them has blocked.
 */
export const list = query({
  args: { expenseId: v.id("expenses") },
  handler: async (ctx, { expenseId }) => {
    const user = await requireUser(ctx);
    const expense = await ctx.db.get(expenseId);
    if (!expense) return [];
    await requireDocHome(ctx, expense, "Expense");
    const rows = await ctx.db
      .query("expense_comments")
      .withIndex("by_expense", (q) => q.eq("expense_id", expenseId))
      .order("desc")
      .take(PAGE);
    const hidden = new Set(
      (
        await ctx.db
          .query("hidden_content")
          .withIndex("by_user_kind_target", (q) => q.eq("user_id", user._id).eq("kind", "expenseComment"))
          .take(1000)
      ).map((h) => h.target_id),
    );
    const authors = [...new Set(rows.map((r) => r.author_id))].filter((id) => id !== user._id);
    const blocked = new Set<Id<"users">>();
    for (const id of authors) if (await blockedEitherWay(ctx, user._id, id)) blocked.add(id);
    return rows.filter((r) => !hidden.has(r._id) && !blocked.has(r.author_id)).reverse();
  },
});

export const add = mutation({
  args: { expenseId: v.id("expenses"), body: v.string() },
  handler: async (ctx, { expenseId, body }) => {
    const user = await requireUser(ctx);
    const expense = await ctx.db.get(expenseId);
    if (!expense) throw new ConvexError({ code: "NOT_FOUND" });
    const home = await requireDocHome(ctx, expense, "Expense");
    const text = clean(body);
    const now = Date.now();
    const id = await ctx.db.insert("expense_comments", {
      home_id: home._id,
      expense_id: expenseId,
      author_id: user._id,
      body: text,
      created: now,
    });
    await ctx.db.patch(expenseId, { comment_count: (expense.comment_count ?? 0) + 1 });

    await ctx.scheduler.runAfter(0, internal.push.notifyUsers, {
      userIds: expensePeople(expense),
      actor: user._id,
      homeId: home._id,
      title: user.name
        ? `${user.name} on ${expense.title ?? "an expense"}`
        : `New comment on ${expense.title ?? "an expense"}`,
      body: text.slice(0, 120),
      category: "finance",
      topic: "finance.expenses",
      link: `expense:${expenseId}`,
      planExempt: true,
    });
    return id;
  },
});

/** Changes a comment's text. Its author only. */
export const edit = mutation({
  args: { id: v.id("expense_comments"), body: v.string() },
  handler: async (ctx, { id, body }) => {
    const user = await requireUser(ctx);
    const row = await ctx.db.get(id);
    if (!row) throw new ConvexError({ code: "NOT_FOUND" });
    await requireDocHome(ctx, row, "Comment");
    if (row.author_id !== user._id) throw new ConvexError({ code: "FORBIDDEN" });
    await ctx.db.patch(id, { body: clean(body), updated: Date.now() });
    return await ctx.db.get(id);
  },
});

/** Deletes a comment. Its author only; already gone is not an error. */
export const remove = mutation({
  args: { id: v.id("expense_comments") },
  handler: async (ctx, { id }) => {
    const user = await requireUser(ctx);
    const row = await ctx.db.get(id);
    if (!row) return { ok: true };
    await requireDocHome(ctx, row, "Comment");
    if (row.author_id !== user._id) throw new ConvexError({ code: "FORBIDDEN" });
    await deleteExpenseComment(ctx, row);
    return { ok: true };
  },
});
