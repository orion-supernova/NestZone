// "Pay me back" (2.1.0, free): one housemate asks another for an amount, in
// the 1:1 chat when the house has Messages (Plus), and always as a push.
//
// NestZone never moves money. A request is a note with an amount; the payer
// pays however they pay (their bank, a "how to pay me" link) and either side
// marks it paid, which records an ordinary settlement through the same code
// as `finance:settle` (`recordSettlement`), so the balances move exactly as
// for any payment. Recorded by the one who asked, it is confirmed at once.
//
// In chat it is a plain text message ("Payment request: €12.50 · groceries")
// carrying `payment_request_id`: every build shows the text, a build that
// knows the field draws a card from the request (its status live here). A
// new `message_type` was not used: the schema's union would have to widen,
// builds from before September 2026 may decode the type strictly, and a
// thread is decoded as one array. When marked paid or
// cancelled the text is rewritten to say so, for the builds that only read
// text.
//
// Statuses: open, paid, cancelled. The house's record, purged with it.

import { ConvexError, v } from "convex/values";
import { mutation, query } from "./_generated/server";
import type { MutationCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import { Doc, Id } from "./_generated/dataModel";
import { requireDocHome, requireHomeMember, requireUser } from "./lib/auth";
import { requireMembers } from "./lib/relations";
import { proAllows } from "./lib/pro";
import { blockedEitherWay } from "./lib/moderation";
import { applyRequestPayment, formatMoney, paymentCardText, requireAmount } from "./lib/money";
import { recordSettlement } from "./finance";
import { refreshPreview } from "./messages";

const MAX_NOTE = 140;
/** Open requests one person may have out in one house. */
const MAX_OPEN = 20;
/** Rows one list returns. */
const PAGE = 100;

const cardText = paymentCardText;

/**
 * The 1:1 conversation between two people in a house, made if there is none.
 * Null when the house has no Messages (Plus) or either person may not chat.
 */
async function directConversation(
  ctx: MutationCtx,
  home: Doc<"homes">,
  me: Doc<"users">,
  other: Id<"users">,
): Promise<Id<"conversations"> | null> {
  if (me.chat_suspended_at !== undefined) return null;
  if (!(await proAllows(ctx, home))) return null;
  const threads = await ctx.db
    .query("conversations")
    .withIndex("by_home", (q) => q.eq("home_id", home._id))
    .take(500);
  const pair = new Set<string>([me._id, other]);
  const found = threads.find(
    (c) =>
      !c.is_group_chat &&
      (c.participants ?? []).length === 2 &&
      (c.participants ?? []).every((p) => pair.has(p)),
  );
  if (found) return found._id;
  const now = Date.now();
  return await ctx.db.insert("conversations", {
    home_id: home._id,
    participants: [me._id, other],
    is_group_chat: false,
    created: now,
    updated: now,
  });
}

/**
 * Asks `toUserId` for an amount. Answers the request's id. `BLOCKED` when
 * either has blocked the other. The chat card is posted only where the house
 * has Messages; the push goes either way.
 */
export const create = mutation({
  args: {
    homeId: v.id("homes"),
    toUserId: v.id("users"),
    amount: v.number(),
    currency: v.string(),
    note: v.optional(v.string()),
  },
  handler: async (ctx, args) => {
    const user = await requireUser(ctx);
    const home = await requireHomeMember(ctx, args.homeId);
    if (args.toUserId === user._id) throw new Error("You can't ask yourself");
    await requireMembers(ctx, home, [args.toUserId], "Request");
    if (await blockedEitherWay(ctx, user._id, args.toUserId)) {
      throw new ConvexError({ code: "BLOCKED" });
    }
    const amount = requireAmount(args.amount);
    const currency = args.currency.trim().toUpperCase();
    if (!/^[A-Z]{3}$/.test(currency)) throw new Error("That is not a currency");
    const note = args.note?.trim().slice(0, MAX_NOTE) || undefined;

    const open = await ctx.db
      .query("payment_requests")
      .withIndex("by_from_status", (q) => q.eq("from_user", user._id).eq("status", "open"))
      .take(MAX_OPEN * 4);
    if (open.filter((r) => r.home_id === home._id).length >= MAX_OPEN) {
      throw new Error(`You have ${MAX_OPEN} requests waiting already`);
    }

    const now = Date.now();
    const id = await ctx.db.insert("payment_requests", {
      home_id: home._id,
      from_user: user._id,
      to_user: args.toUserId,
      amount,
      currency,
      note,
      status: "open",
      created: now,
      updated: now,
    });

    const text = cardText({ amount, currency, note, status: "open" });
    const conversationId = await directConversation(ctx, home, user, args.toUserId);
    if (conversationId) {
      const messageId = await ctx.db.insert("messages", {
        conversation_id: conversationId,
        sender_id: user._id,
        content: text,
        message_type: "text",
        read_by: [user._id],
        payment_request_id: id,
        created: now,
        updated: now,
      });
      await ctx.db.patch(conversationId, { last_message: text, last_message_at: now, updated: now });
      await ctx.db.patch(id, { conversation_id: conversationId, message_id: messageId });
    }

    // One push, to the person asked; the feed row is theirs and the asker's.
    await ctx.scheduler.runAfter(0, internal.push.notifyUsers, {
      userIds: [args.toUserId],
      actor: user._id,
      homeId: home._id,
      title: user.name ? `${user.name} asks you to pay` : "A payment request",
      body: note ? `${formatMoney(amount, currency)} · ${note}` : formatMoney(amount, currency),
      category: "finance",
      topic: "finance.reminders",
      link: `paymentRequest:${id}`,
      ...(conversationId ? { threadId: conversationId } : {}),
      planExempt: true,
    });
    return id;
  },
});

/**
 * Rewrites the chat card's text after a payment or a cancel, and the
 * conversation's preview with it when the card is still the newest message.
 */
async function refreshCard(ctx: MutationCtx, row: Doc<"payment_requests">) {
  if (!row.message_id) return;
  const message = await ctx.db.get(row.message_id);
  if (!message) return;
  await ctx.db.patch(message._id, { content: cardText(row), updated: Date.now() });
  const [newest] = await ctx.db
    .query("messages")
    .withIndex("by_conversation", (q) => q.eq("conversation_id", message.conversation_id))
    .order("desc")
    .take(1);
  if (newest?._id === message._id) await refreshPreview(ctx, message.conversation_id);
}

/**
 * Records a payment against a request (`finance:settle`'s code), from the
 * person asked to the person who asked: the rest of it, or `amount`, a part
 * (more than zero, at most what is still owed). A part keeps the request open
 * with the remainder; paying the rest closes it. Either of the two may.
 * A request already paid or cancelled answers as it stands and records
 * nothing.
 */
export const markPaid = mutation({
  args: { id: v.id("payment_requests"), amount: v.optional(v.number()) },
  handler: async (ctx, { id, amount }) => {
    const user = await requireUser(ctx);
    const row = await ctx.db.get(id);
    if (!row) throw new ConvexError({ code: "NOT_FOUND" });
    const home = await requireDocHome(ctx, row, "Request");
    if (user._id !== row.from_user && user._id !== row.to_user) {
      throw new ConvexError({ code: "FORBIDDEN" });
    }
    const paidSoFar = row.paid_amount ?? 0;
    if (row.status !== "open") {
      return {
        status: row.status,
        settlementId: row.settlement_id ?? null,
        paidAmount: row.status === "paid" ? Math.max(paidSoFar, row.amount) : paidSoFar,
        remaining: row.status === "paid" ? 0 : row.amount - paidSoFar,
      };
    }
    const part = amount ?? row.amount - paidSoFar;
    const { paid, remaining, closes } = applyRequestPayment(row.amount, paidSoFar, part);
    const settlementId = await recordSettlement(ctx, user, home, {
      fromUser: row.to_user,
      toUser: row.from_user,
      amount: part,
      currency: row.currency,
      note: row.note,
    });
    const now = Date.now();
    const next: Doc<"payment_requests"> = {
      ...row,
      status: closes ? "paid" : "open",
      paid_amount: paid,
      settlement_id: settlementId,
      settlement_ids: [...(row.settlement_ids ?? (row.settlement_id ? [row.settlement_id] : [])), settlementId],
      ...(closes ? { resolved_by: user._id, resolved_at: now } : {}),
      updated: now,
    };
    const { _id, _creationTime, ...fields } = next;
    await ctx.db.patch(id, fields);
    await refreshCard(ctx, next);
    return { status: next.status, settlementId, paidAmount: paid, remaining };
  },
});

/** Withdraws a request. Only the person who asked; a paid one stays paid. */
export const cancel = mutation({
  args: { id: v.id("payment_requests") },
  handler: async (ctx, { id }) => {
    const user = await requireUser(ctx);
    const row = await ctx.db.get(id);
    if (!row) return { status: "cancelled" as const };
    await requireDocHome(ctx, row, "Request");
    if (user._id !== row.from_user) throw new ConvexError({ code: "FORBIDDEN" });
    if (row.status !== "open") return { status: row.status };
    const now = Date.now();
    await ctx.db.patch(id, { status: "cancelled", resolved_by: user._id, resolved_at: now, updated: now });
    await refreshCard(ctx, { ...row, status: "cancelled" });
    return { status: "cancelled" as const };
  },
});

/** One request, for its card. Only the two people in it see it; `null` for anybody else. */
export const get = query({
  args: { id: v.id("payment_requests") },
  handler: async (ctx, { id }) => {
    const user = await requireUser(ctx);
    const row = await ctx.db.get(id);
    if (!row) return null;
    await requireDocHome(ctx, row, "Request");
    if (user._id !== row.from_user && user._id !== row.to_user) return null;
    return row;
  },
});

/**
 * The caller's requests in a house, newest first: the ones they asked
 * (`asked`) and the ones asked of them (`owed`). `status` absent: open ones.
 */
export const mine = query({
  args: {
    homeId: v.id("homes"),
    status: v.optional(v.union(v.literal("open"), v.literal("paid"), v.literal("cancelled"))),
  },
  handler: async (ctx, { homeId, status }) => {
    const user = await requireUser(ctx);
    await requireHomeMember(ctx, homeId);
    const wanted = status ?? "open";
    const [asked, owed] = await Promise.all([
      ctx.db
        .query("payment_requests")
        .withIndex("by_from_status", (q) => q.eq("from_user", user._id).eq("status", wanted))
        .order("desc")
        .take(PAGE),
      ctx.db
        .query("payment_requests")
        .withIndex("by_to_status", (q) => q.eq("to_user", user._id).eq("status", wanted))
        .order("desc")
        .take(PAGE),
    ]);
    return {
      asked: asked.filter((r) => r.home_id === homeId),
      owed: owed.filter((r) => r.home_id === homeId),
    };
  },
});
