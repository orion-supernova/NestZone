// Apple Push Notification service, spoken directly.
//
// No third-party SDK: APNs is an HTTP/2 JSON API with a signed JWT for auth, and
// `jose` (already here for Apple sign-in) does the signing. Convex's default
// runtime negotiates HTTP/2, which is the only reason this can live in a normal
// action — APNs has no HTTP/1.1 endpoint, so an HTTP/1.1-only fetch would fail
// at the protocol level rather than with a useful error.
//
// Configure the deployment once:
//   npx convex env set APNS_KEY_ID      <10-char key id from the .p8 filename>
//   npx convex env set APNS_TEAM_ID     <10-char Apple Developer team id>
//   npx convex env set APNS_BUNDLE_ID   com.walhallaa.NestZone
//   npx convex env set APNS_KEY_P8    "$(cat AuthKey_XXXXXXXXXX.p8)"
//
// The .p8 is an ES256 (P-256) key. Apple issues it once and never again, so
// keep it out of the repo — it lives only in the deployment environment.

import { v } from "convex/values";
import { SignJWT, importPKCS8 } from "jose";
import {
  action,
  internalAction,
  internalMutation,
  internalQuery,
  mutation,
  MutationCtx,
} from "./_generated/server";
import { internal } from "./_generated/api";
import { Doc, Id } from "./_generated/dataModel";
import { requireUser, requireHomeMember } from "./lib/auth";
import { proEnforced } from "./lib/pro";
import { blockersOf } from "./lib/moderation";
import { Delivery, deliveryFor, prefsOf, topicFor } from "./lib/notificationPrefs";
import { compareVersions } from "./inbox";

/// Apple rejects a provider that mints tokens more often than once per 20
/// minutes, and accepts one for up to an hour. Refreshing at 40 keeps us clear
/// of both edges.
const TOKEN_TTL_MS = 40 * 60 * 1000;

const environment = v.union(v.literal("sandbox"), v.literal("production"));

function gateway(env: "sandbox" | "production"): string {
  return env === "production"
    ? "https://api.push.apple.com"
    : "https://api.sandbox.push.apple.com";
}

function requireEnv(name: string): string {
  const value = process.env[name];
  if (!value) {
    throw new Error(
      `${name} is not set on this deployment. See the header of convex/push.ts.`,
    );
  }
  return value;
}

/// Whether this deployment has APNs credentials at all.
///
/// Until the keys are set, every note and shopping item would otherwise throw
/// inside its scheduled push — one logged error per write, for a feature that is
/// simply not configured yet. Sending is skipped quietly instead.
function isConfigured(): boolean {
  return Boolean(
    process.env.APNS_KEY_ID &&
      process.env.APNS_TEAM_ID &&
      process.env.APNS_BUNDLE_ID &&
      process.env.APNS_KEY_P8,
  );
}

// MARK: - Device registration

/**
 * Records this device's APNs token against the signed-in user.
 *
 * Keyed on the token, not the user: a device handed to someone else must move
 * with them rather than keep receiving the previous owner's notifications.
 */
export const registerDevice = mutation({
  args: {
    token: v.string(),
    environment,
    /**
     * What this build calls itself.
     *
     * **Optional, and it must stay optional.** Every version of this app that
     * is already on somebody's phone calls this mutation without it, and
     * Convex rejects the whole request on an unexpected argument — so making
     * it required would break notifications for every device that has not
     * updated yet. See `backend/DEPRECATIONS.md` for the rule this is an
     * instance of.
     */
    appVersion: v.optional(v.string()),
  },
  handler: async (ctx, { token, environment, appVersion }) => {
    const user = await requireUser(ctx);
    const now = Date.now();

    const existing = await ctx.db
      .query("push_tokens")
      .withIndex("by_token", (q) => q.eq("token", token))
      .unique();

    if (existing) {
      // A device handed to someone else: its Live Activity tokens were the
      // previous owner's, and the new owner's app registers its own.
      if (existing.user_id !== user._id) await dropLiveTokensOfDevice(ctx, token);
      await ctx.db.patch(existing._id, {
        user_id: user._id,
        environment,
        // Only when the client said. An absent argument means "a build too old
        // to tell us", and overwriting a known version with nothing would turn
        // the one signal that says old builds exist into silence.
        ...(appVersion ? { app_version: appVersion } : {}),
        updated: now,
      });
      return;
    }

    await ctx.db.insert("push_tokens", {
      user_id: user._id,
      token,
      environment,
      app_version: appVersion,
      created: now,
      updated: now,
    });
  },
});

/** Called on sign-out so a shared device stops receiving the old user's pushes. */
export const unregisterDevice = mutation({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    await requireUser(ctx);
    const existing = await ctx.db
      .query("push_tokens")
      .withIndex("by_token", (q) => q.eq("token", token))
      .unique();
    if (existing) await ctx.db.delete(existing._id);
    // The device's Live Activity tokens (push-to-start and running), when the
    // app registered them with this device token (liveActivity.ts).
    await dropLiveTokensOfDevice(ctx, token);
  },
});

/** Every Live Activity token registered with this device token. Bounded. */
async function dropLiveTokensOfDevice(ctx: MutationCtx, raw: string): Promise<void> {
  // Stored lowercased by liveActivity.ts.
  const deviceToken = raw.trim().toLowerCase();
  const [starts, running] = await Promise.all([
    ctx.db
      .query("live_start_tokens")
      .withIndex("by_device", (q) => q.eq("device_token", deviceToken))
      .take(50),
    ctx.db
      .query("live_activities")
      .withIndex("by_device", (q) => q.eq("device_token", deviceToken))
      .take(100),
  ]);
  await Promise.all([...starts, ...running].map((r) => ctx.db.delete(r._id)));
}

// MARK: - Internals used by the sender

export const tokensForHome = internalQuery({
  args: {
    homeId: v.id("homes"),
    exclude: v.optional(v.id("users")),
    /** Only devices on this APNs gateway. Absent: every device, as always. */
    environment: v.optional(environment),
    /**
     * The push's topic (lib/notificationPrefs.ts). Present: a member who
     * switched it off is left out, and one inside their quiet hours gets it
     * passively. Absent: every device, as always.
     */
    topic: v.optional(v.string()),
    /**
     * `notifyHome`'s `personal`: these members answer to this topic first,
     * and to `topic` if they switched this one off.
     */
    personal: v.optional(v.object({ userIds: v.array(v.id("users")), topic: v.string() })),
    /** `notifyHome`'s `minAppVersion`: only devices that reported this version or newer. */
    minAppVersion: v.optional(v.string()),
  },
  handler: async (ctx, { homeId, exclude, environment: only, topic, personal, minAppVersion }) => {
    const home = await ctx.db.get(homeId);
    if (!home) return [];
    // Nobody hears from somebody they have blocked (lib/moderation.ts).
    const blockers = exclude ? await blockersOf(ctx, exclude) : new Set<Id<"users">>();
    const recipients = (home.members ?? []).filter(
      (m) => m !== exclude && !blockers.has(m),
    );

    // One round for the whole household. This runs on the way out of every
    // write that notifies, so a sequential scan per member is a cost every
    // mutation in the app pays.
    // The members' preferences in the same round, and only for a push that
    // says what it is about.
    const [tokens, prefs] = await Promise.all([
      Promise.all(
        recipients.map((userId) =>
          ctx.db
            .query("push_tokens")
            .withIndex("by_user", (q) => q.eq("user_id", userId))
            .collect(),
        ),
      ),
      topic ? prefsOf(ctx, recipients) : Promise.resolve(new Map()),
    ]);

    const now = Date.now();
    const personalIds = new Set(personal?.userIds ?? []);
    const devices: Device[] = [];
    recipients.forEach((userId, i) => {
      // Once per person. `personal` falls back like `notifyUsers`' variant:
      // an assignee with their own topic off still hears the house's alert if
      // that topic is on; it is one alert either way, never two.
      let delivery: Delivery = "normal";
      if (topic) {
        const own = prefs.get(userId);
        delivery = deliveryFor(own, topic, now);
        if (personal && personalIds.has(userId)) {
          const mine = deliveryFor(own, personal.topic, now);
          if (mine !== "off") delivery = mine;
        }
      }
      if (delivery === "off") return;
      for (const r of tokens[i]) {
        if (only && r.environment !== only) continue;
        // A build too old to report its version is too old for this push.
        if (minAppVersion && (!r.app_version || compareVersions(r.app_version, minAppVersion) < 0)) continue;
        devices.push({
          id: r._id,
          token: r.token,
          environment: r.environment,
          ...(delivery === "passive" ? { passive: true } : {}),
        });
      }
    });
    return devices;
  },
});

/**
 * `notifyUsers`' devices, sorted by which alert each person hears and how.
 *
 * `variantUserIds` hear the variant (a mention) on `variantTopic`; one who
 * switched that off falls back to the main alert on `topic`, so switching
 * mentions off is "treat me like everyone else", not "never tell me". Nobody
 * hears both.
 */
export const devicesForUsers = internalQuery({
  args: {
    userIds: v.array(v.id("users")),
    topic: v.string(),
    variantUserIds: v.optional(v.array(v.id("users"))),
    variantTopic: v.optional(v.string()),
  },
  handler: async (ctx, { userIds, topic, variantUserIds, variantTopic }) => {
    const people = Array.from(new Set(userIds));
    const [prefs, tokens] = await Promise.all([
      prefsOf(ctx, people),
      Promise.all(
        people.map((userId) =>
          ctx.db
            .query("push_tokens")
            .withIndex("by_user", (q) => q.eq("user_id", userId))
            .collect(),
        ),
      ),
    ]);
    const now = Date.now();
    const alternate = new Set(variantUserIds ?? []);
    const main: Device[] = [];
    const variant: Device[] = [];
    people.forEach((userId, i) => {
      const own = prefs.get(userId);
      let target = main;
      let delivery = deliveryFor(own, topic, now);
      if (alternate.has(userId) && variantTopic) {
        const mention = deliveryFor(own, variantTopic, now);
        if (mention !== "off") {
          target = variant;
          delivery = mention;
        }
      }
      if (delivery === "off") return;
      for (const r of tokens[i]) {
        target.push({
          id: r._id,
          token: r.token,
          environment: r.environment,
          ...(delivery === "passive" ? { passive: true } : {}),
        });
      }
    });
    return { main, variant };
  },
});

/**
 * The token turned out to live on the other gateway. Remember that, so the
 * next send goes straight there instead of paying for a rejection first.
 */
export const correctTokenEnvironment = internalMutation({
  args: { id: v.id("push_tokens"), environment },
  handler: async (ctx, { id, environment }) => {
    const row = await ctx.db.get(id);
    if (!row) return;
    await ctx.db.patch(id, { environment, updated: Date.now() });
  },
});

/** APNs told us a token is dead; stop sending to it. */
export const dropToken = internalMutation({
  args: { id: v.id("push_tokens") },
  handler: async (ctx, { id }) => {
    await ctx.db.delete(id);
  },
});

export const cachedJWT = internalQuery({
  args: {},
  handler: async (ctx) => {
    const row = await ctx.db.query("apns_credentials").first();
    if (!row) return null;
    if (Date.now() - row.issued > TOKEN_TTL_MS) return null;
    return row.jwt;
  },
});

export const storeJWT = internalMutation({
  args: { jwt: v.string() },
  handler: async (ctx, { jwt }) => {
    const existing = await ctx.db.query("apns_credentials").first();
    const now = Date.now();
    if (existing) {
      await ctx.db.patch(existing._id, { jwt, issued: now });
      return;
    }
    await ctx.db.insert("apns_credentials", { jwt, issued: now });
  },
});

// MARK: - Sending

type Device = {
  id: Id<"push_tokens">;
  token: string;
  environment: "sandbox" | "production";
  /**
   * Inside its owner's quiet hours: delivered without sound at the `passive`
   * interruption level, so it waits in Notification Center instead of
   * lighting the screen.
   */
  passive?: boolean;
};

async function providerToken(ctx: {
  runQuery: (ref: any, args: any) => Promise<any>;
  runMutation: (ref: any, args: any) => Promise<any>;
}): Promise<string> {
  const cached: string | null = await ctx.runQuery(internal.push.cachedJWT, {});
  if (cached) return cached;

  const key = await importPKCS8(requireEnv("APNS_KEY_P8"), "ES256");
  const jwt = await new SignJWT({})
    .setProtectedHeader({ alg: "ES256", kid: requireEnv("APNS_KEY_ID") })
    .setIssuer(requireEnv("APNS_TEAM_ID"))
    .setIssuedAt()
    .sign(key);

  await ctx.runMutation(internal.push.storeJWT, { jwt });
  return jwt;
}

type Alert = {
  title: string;
  subtitle?: string;
  body: string;
  /// Routes the tap. The app reads this to open the right tab.
  category?: string;
  /// Groups related alerts on the lock screen. Defaults to the home, so a
  /// household's activity stacks together.
  threadId?: string;
  /// Set only to deliberately REPLACE an earlier notification.
  collapseId?: string;
  /// The home it is about, sent as `home` so a tap lands in that house even
  /// when the phone is showing another one.
  homeId?: string;
  /// The one thing it is about (`alertArgs.link`), sent as `link`.
  link?: string;
};

/// The shape every notifying action takes, so a caller writes the same thing
/// whether it is addressing a home or a handful of people.
const alertArgs = {
  title: v.string(),
  subtitle: v.optional(v.string()),
  body: v.string(),
  category: v.optional(v.string()),
  threadId: v.optional(v.string()),
  collapseId: v.optional(v.string()),
  /**
   * What the push is about, for the recipients' preferences
   * (lib/notificationPrefs.ts `TOPICS`). Filters the push only, never the
   * feed. Absent: derived from `category`, so nothing is unclassified.
   */
  topic: v.optional(v.string()),
  /**
   * The one thing a tap should open, sent beside `category` as `link`. The
   * app parses exactly these: `event:<eventId>:<occurrenceStartMs>` (or
   * `event:<eventId>` when the occurrence is not known), `issue:<issueId>`,
   * `conversation:<conversationId>`, `recipe:<recipeId>`. Absent: the tap
   * goes by `category` alone, which is right for anything that is not one
   * specific thing.
   */
  link: v.optional(v.string()),
};

/**
 * Posts one alert to one device.
 *
 * Per-device because APNs has no multi-device endpoint, and per-device errors
 * because one dead token must not stop the rest of the household hearing about
 * it.
 */
async function post(
  env: "sandbox" | "production",
  token: string,
  jwt: string,
  topic: string,
  body: unknown,
  extraHeaders: Record<string, string>,
): Promise<{ status: number; text: string }> {
  const response = await fetch(`${gateway(env)}/3/device/${token}`, {
    method: "POST",
    headers: {
      authorization: `bearer ${jwt}`,
      "apns-topic": topic,
      "apns-push-type": "alert",
      "apns-priority": "10",
      ...extraHeaders,
    },
    body: JSON.stringify(body),
  });
  if (response.status === 200) return { status: 200, text: "" };
  return { status: response.status, text: await response.text() };
}

async function deliver(
  ctx: { runMutation: (ref: any, args: any) => Promise<any> },
  device: Device,
  jwt: string,
  topic: string,
  body: unknown,
  extraHeaders: Record<string, string>,
  /**
   * Only this gateway, for a send meant for some builds and not others
   * (`notifyHome`'s `environment`). A `BadDeviceToken` is then skipped: no
   * try on the other gateway — which would reach exactly the build the caller
   * meant to leave out, a TestFlight build that misreported "sandbox" — and no
   * correcting or dropping the token, which a normal send will do properly.
   */
  strict = false,
): Promise<"sent" | "dropped" | "failed"> {
  try {
    const first = await post(
      device.environment,
      device.token,
      jwt,
      topic,
      body,
      extraHeaders,
    );
    if (first.status === 200) return "sent";

    // 410 Unregistered is the app being gone from the device. That is final on
    // either gateway, and the token is genuinely dead.
    if (first.status === 410) {
      console.warn(`APNs 410 dropping token ${device.token.slice(0, 8)}…`);
      await ctx.runMutation(internal.push.dropToken, { id: device.id });
      return "dropped";
    }

    // `BadDeviceToken` almost never means a malformed token — it means a real
    // token posted to the wrong gateway. The client has to guess sandbox or
    // production from its build configuration, and it guesses wrong for whole
    // classes of build, so ask the other gateway before writing the device off.
    // Getting this wrong is expensive: it deletes the only way to reach a phone.
    if (first.status === 400 && first.text.includes("BadDeviceToken")) {
      if (strict) return "failed";
      const other = device.environment === "sandbox" ? "production" : "sandbox";
      const retry = await post(other, device.token, jwt, topic, body, extraHeaders);

      if (retry.status === 200) {
        console.warn(
          `APNs token ${device.token.slice(0, 8)}… was registered as ` +
            `${device.environment} but lives on ${other}; corrected.`,
        );
        await ctx.runMutation(internal.push.correctTokenEnvironment, {
          id: device.id,
          environment: other,
        });
        return "sent";
      }

      // Rejected by both. Now it really is a dead token.
      console.warn(
        `APNs dropping token ${device.token.slice(0, 8)}… ` +
          `(${device.token.length / 2} bytes): ` +
          `${device.environment} ${first.status} ${first.text}; ` +
          `${other} ${retry.status} ${retry.text}`,
      );
      await ctx.runMutation(internal.push.dropToken, { id: device.id });
      return "dropped";
    }

    console.error(`APNs ${first.status} for device: ${first.text}`);
    return "failed";
  } catch (error) {
    console.error(`APNs request failed: ${String(error)}`);
    return "failed";
  }
}

/** Sends one alert to a list of devices, in parallel. */
async function fanOut(
  ctx: {
    runQuery: (ref: any, args: any) => Promise<any>;
    runMutation: (ref: any, args: any) => Promise<any>;
  },
  devices: Device[],
  alert: Alert,
  /** `deliver`'s `strict`: this gateway only. */
  strict = false,
): Promise<{ sent: number; dropped: number }> {
  if (devices.length === 0) return { sent: 0, dropped: 0 };

  const jwt = await providerToken(ctx);
  const topic = requireEnv("APNS_BUNDLE_ID");

  // What a tap opens: the house, and the one thing in it when there is one.
  // Top level beside `category`, so a build that reads neither ignores both.
  const where = {
    ...(alert.homeId ? { home: alert.homeId } : {}),
    ...(alert.link ? { link: alert.link } : {}),
  };
  const alertBlock = {
    title: alert.title,
    ...(alert.subtitle ? { subtitle: alert.subtitle } : {}),
    body: alert.body,
  };
  const payload = {
    aps: {
      alert: alertBlock,
      sound: "default",
      ...(alert.threadId ? { "thread-id": alert.threadId } : {}),
    },
    category: alert.category ?? "activity",
    ...where,
  };
  // The same alert for a device inside its owner's quiet hours: no sound, and
  // `passive`, which iOS (15+) files in Notification Center without lighting
  // the screen or making a sound. Not withheld: it is still there in the
  // morning.
  const quietPayload = {
    aps: {
      alert: alertBlock,
      "interruption-level": "passive",
      ...(alert.threadId ? { "thread-id": alert.threadId } : {}),
    },
    category: alert.category ?? "activity",
    ...where,
  };

  // A collapse id REPLACES whatever is already showing under the same id, so
  // only a caller that genuinely means to supersede an earlier alert may set
  // one. This used to be the category on every send, which meant the evening's
  // second shopping item silently erased the first and the household saw one
  // notification no matter how many things were added.
  const headers: Record<string, string> = alert.collapseId
    ? { "apns-collapse-id": alert.collapseId.slice(0, 64) }
    : {};

  const results = await Promise.all(
    devices.map((device) =>
      deliver(
        ctx,
        device,
        jwt,
        topic,
        device.passive ? quietPayload : payload,
        headers,
        strict,
      ),
    ),
  );

  return {
    sent: results.filter((r) => r === "sent").length,
    dropped: results.filter((r) => r === "dropped").length,
  };
}

/** The notification categories that belong to Household Pro. */
// Calendar reminders are free (the basic calendar is), so "calendar" is not here.
const PRO_CATEGORIES = new Set(["finance", "issues", "messages"]);

/**
 * Whether a Pro-domain notification must not reach this house. Asks the
 * database only for a Pro category while enforcement is on, so the other
 * thirty-odd senders pay nothing for it.
 */
async function silencedForPlan(
  ctx: { runQuery: (ref: any, args: any) => Promise<any> },
  homeId: Id<"homes">,
  category: string | undefined,
): Promise<boolean> {
  if (!category || !PRO_CATEGORIES.has(category) || !proEnforced()) return false;
  const allowed: boolean = await ctx.runQuery(internal.pro.homeAllows, { homeId });
  return !allowed;
}

/**
 * Fans a notification out to every device in a home except the one that caused
 * it.
 */
export const notifyHome = internalAction({
  args: {
    homeId: v.id("homes"),
    actor: v.optional(v.id("users")),
    ...alertArgs,
    /**
     * Only devices on this APNs gateway. For a feature that only some builds
     * draw: `sandbox` is a development-signed install from Xcode, the only
     * kind that draws Nestie until it ships (`COMPANION_NOTIFY`). Absent, as
     * at every other caller: every device in the home.
     */
    environment: v.optional(environment),
    /**
     * Leave the household's feed alone. Only for the same case: a row in the
     * feed is read on every build, including the ones that can't show what it
     * is about. Absent, as at every other caller: the feed is written first.
     */
    skipFeed: v.optional(v.boolean()),
    /**
     * Some members hear this as a different topic: the person a new chore is
     * for hears `tasks.assigned` while the rest of the house hears
     * `tasks.new`. Same alert, only the preference it answers to differs; one
     * with `tasks.assigned` off still hears it if `tasks.new` is on, like
     * `notifyUsers`' variant.
     */
    personal: v.optional(v.object({ userIds: v.array(v.id("users")), topic: v.string() })),
    /**
     * Only devices on this app version or newer, for a push older builds can
     * neither switch off nor open (Nestie's care and thirsty, 1.14.0). The feed
     * row is written for the whole house regardless. Absent: every device.
     */
    minAppVersion: v.optional(v.string()),
    /**
     * Heard whatever the house's plan: about a debt (a payment recorded,
     * confirmed, a nudge), which Plus never gates. Absent: the plan rule.
     */
    planExempt: v.optional(v.boolean()),
  },
  handler: async (
    ctx,
    { environment: only, skipFeed, topic, personal, minAppVersion, planExempt, ...args },
  ): Promise<{ sent: number; dropped: number }> => {
    // Money and Calendar are Household Pro. A house without it hears nothing
    // about either — no push and no feed row — which silences every reminder
    // sweep and every mutation's announcement in both domains in one place.
    // A no-op while PRO_ENFORCE is off.
    if (!planExempt && (await silencedForPlan(ctx, args.homeId, args.category))) {
      return { sent: 0, dropped: 0 };
    }

    // The feed first, and unconditionally.
    //
    // A push is a tap on the shoulder that may not arrive — the phone is off,
    // the permission was declined, this deployment has no APNs keys yet — and
    // the in-app panel is the half that has to be there afterwards either way.
    // Putting it above the configuration check is what makes the bell work on
    // a deployment that has never sent a notification in its life.
    //
    // Here rather than at the thirty-odd call sites for the same reason the
    // notification itself is: a module that learns to notify a household gets
    // the record for free, and cannot ship having remembered one and not the
    // other.
    if (!skipFeed) {
      await ctx.runMutation(internal.inbox.record, {
        homeId: args.homeId,
        category: args.category,
        title: args.title,
        body: args.body,
        actor: args.actor,
      });
    }

    if (!isConfigured()) return { sent: 0, dropped: 0 };

    // The members' preferences decide who hears the push (never the feed,
    // which is written above whatever they say).
    const devices: Device[] = await ctx.runQuery(internal.push.tokensForHome, {
      homeId: args.homeId,
      exclude: args.actor,
      environment: only,
      topic: topicFor(topic, args.category),
      personal,
      minAppVersion,
    });
    const resolvedHomeName: string | null = args.subtitle
      ? args.subtitle
      : await ctx.runQuery(internal.push.homeName, { homeId: args.homeId });
    return await fanOut(
      ctx,
      devices,
      {
        ...args,
        subtitle: resolvedHomeName ?? undefined,
        threadId: args.threadId ?? args.homeId,
      },
      only !== undefined,
    );
  },
});

/**
 * Fans out to a named set of people rather than to a whole home.
 *
 * Conversations are the case that needs it: the participants are a subset of
 * the household, and notifying everyone would tell the rest that the chat
 * exists.
 */
export const notifyUsers = internalAction({
  args: {
    userIds: v.array(v.id("users")),
    actor: v.optional(v.id("users")),
    /**
     * Which household this belongs to, so it can be filed in that home's feed.
     *
     * Optional only because an addressed notification does not *need* a home to
     * be delivered — but every caller in this backend has one in hand, and one
     * that omits it sends a push that leaves no trace in the app.
     */
    homeId: v.optional(v.id("homes")),
    ...alertArgs,
    /**
     * A different alert for some of `userIds`: they hear this instead of the
     * main one, never both. A chat message uses it for the people it
     * mentions. The feed is untouched: one row, the main alert, the whole
     * audience. Ids outside `userIds` are ignored.
     */
    variant: v.optional(
      v.object({
        userIds: v.array(v.id("users")),
        title: v.string(),
        body: v.string(),
        /**
         * The variant's own topic (`messages.mentions`). Someone with it on
         * hears the variant even with the main topic off; someone with it off
         * hears the main alert if that is on. Absent: the main topic.
         */
        topic: v.optional(v.string()),
      }),
    ),
    /** As `notifyHome`'s: about a debt, heard whatever the plan. */
    planExempt: v.optional(v.boolean()),
  },
  handler: async (ctx, { userIds, variant, topic: named, planExempt, ...rest }) => {
    // Nobody hears from somebody they have blocked: not the push, and not the
    // row in their feed. One indexed read, and only when there is an actor.
    const blockers: Id<"users">[] = rest.actor
      ? await ctx.runQuery(internal.push.blockersOfUser, { userId: rest.actor })
      : [];
    const args = {
      ...rest,
      userIds: blockers.length ? userIds.filter((id) => !blockers.includes(id)) : userIds,
    };
    // No caller addresses Money or Calendar to people today; the same rule as
    // `notifyHome` holds anyway, so one that starts to cannot leak past it.
    if (
      args.homeId &&
      !planExempt &&
      (await silencedForPlan(ctx, args.homeId, args.category))
    ) {
      return { sent: 0, dropped: 0 };
    }

    // Filed with an explicit audience, which is what keeps it out of everybody
    // else's feed. `notifyHome` needs no such thing: its audience is the home.
    if (args.homeId) {
      await ctx.runMutation(internal.inbox.record, {
        homeId: args.homeId,
        category: args.category,
        title: args.title,
        body: args.body,
        actor: args.actor,
        // The actor included: the sender of a message belongs in the thread's
        // own record of itself even though the push deliberately skips them.
        audience: Array.from(
          new Set([...args.userIds, ...(args.actor ? [args.actor] : [])]),
        ),
      });
    }

    if (!isConfigured()) return { sent: 0, dropped: 0 };

    const recipients = args.userIds.filter((id) => id !== args.actor);
    // The variant's people come out of the main fan-out, so nobody gets two;
    // each person's preferences decide which, if either, and how loudly.
    const topic = topicFor(named, args.category);
    const routed: { main: Device[]; variant: Device[] } = await ctx.runQuery(
      internal.push.devicesForUsers,
      {
        userIds: recipients,
        topic,
        ...(variant
          ? { variantUserIds: variant.userIds, variantTopic: variant.topic ?? topic }
          : {}),
      },
    );
    const devices = routed.main;
    const variantDevices = routed.variant;
    // One after the other, so the provider token is minted at most once.
    const main = await fanOut(ctx, devices, args);
    if (!variant) return main;
    const other = await fanOut(ctx, variantDevices, {
      ...args,
      title: variant.title,
      body: variant.body,
    });
    return { sent: main.sent + other.sent, dropped: main.dropped + other.dropped };
  },
});

/**
 * Sends a notification to the caller's own devices.
 *
 * Used to verify the whole chain end to end after configuring the keys, without
 * bothering anyone else in the home.
 */
export const sendTestToSelf = action({
  args: {},
  handler: async (ctx): Promise<{ sent: number; dropped: number }> => {
    const userId: Id<"users"> | null = await ctx.runQuery(
      internal.push.currentUserId,
      {},
    );
    if (!userId) throw new Error("Not authenticated");
    if (!isConfigured()) {
      throw new Error(
        "APNs is not configured on this deployment. Set APNS_KEY_ID, " +
          "APNS_TEAM_ID, APNS_BUNDLE_ID and APNS_KEY_P8.",
      );
    }
    return await ctx.runAction(internal.push.notifyToUser, {
      userId,
      title: "NestZone",
      body: "Push notifications are working.",
    });
  },
});

export const currentUserId = internalQuery({
  args: {},
  handler: async (ctx) => {
    const user = await requireUser(ctx);
    return user._id;
  },
});

/** Who has blocked `userId`, for the senders above. */
export const blockersOfUser = internalQuery({
  args: { userId: v.id("users") },
  returns: v.array(v.id("users")),
  handler: async (ctx, { userId }) => Array.from(await blockersOf(ctx, userId)),
});

export const tokensForUser = internalQuery({
  args: { userId: v.id("users") },
  handler: async (ctx, { userId }) => {
    const rows = await ctx.db
      .query("push_tokens")
      .withIndex("by_user", (q) => q.eq("user_id", userId))
      .collect();
    return rows.map((r) => ({
      id: r._id,
      token: r.token,
      environment: r.environment,
    }));
  },
});

export const homeName = internalQuery({
  args: { homeId: v.id("homes") },
  returns: v.union(v.string(), v.null()),
  handler: async (ctx, { homeId }): Promise<string | null> => {
    const home = await ctx.db.get(homeId);
    return home?.name?.trim() || null;
  },
});

export const notifyToUser = internalAction({
  args: {
    userId: v.id("users"),
    title: v.string(),
    subtitle: v.optional(v.string()),
    body: v.string(),
    collapseId: v.optional(v.string()),
  },
  handler: async (ctx, args) => {
    const devices: Device[] = await ctx.runQuery(internal.push.tokensForUser, {
      userId: args.userId,
    });
    return await fanOut(ctx, devices, {
      title: args.title,
      subtitle: args.subtitle,
      body: args.body,
      collapseId: args.collapseId,
      category: "test",
    });
  },
});

// MARK: - Live Activities
//
// Pushes to a Live Activity (lib/liveActivity.ts has the shapes): the same
// provider JWT and gateways as alerts, but `apns-push-type: liveactivity` and
// the topic `<bundle>.push-type.liveactivity`. Tokens are per activity (an
// update token) or per device and activity type (a push-to-start token), each
// in its own table, and a dead one is dropped as a dead device token is.

export type LiveTarget = {
  table: "live_activities" | "live_start_tokens";
  id: string;
  token: string;
  environment: "sandbox" | "production";
};

const liveTarget = v.object({
  table: v.union(v.literal("live_activities"), v.literal("live_start_tokens")),
  id: v.string(),
  token: v.string(),
  environment,
});

/** A Live Activity token APNs called dead. */
export const dropLiveToken = internalMutation({
  args: { table: liveTarget.fields.table, id: v.string() },
  handler: async (ctx, { table, id }) => {
    const normal = ctx.db.normalizeId(table, id);
    if (!normal) return;
    const row = await ctx.db.get(normal);
    if (row) await ctx.db.delete(normal);
  },
});

/** The token lives on the other gateway: remember it. */
export const correctLiveEnvironment = internalMutation({
  args: { table: liveTarget.fields.table, id: v.string(), environment },
  handler: async (ctx, { table, id, environment }) => {
    const normal = ctx.db.normalizeId(table, id);
    if (!normal) return;
    const row = await ctx.db.get(normal);
    if (row) await ctx.db.patch(normal, { environment, updated: Date.now() });
  },
});

/**
 * Sends one Live Activity payload to each target, in parallel. A no-op
 * (zero sent) until APNs is configured. `priority` 10 is delivered at once
 * and counts against the activity's budget; 5 is for updates that can wait
 * (iOS may coalesce them). Returns how many went and how many tokens died.
 */
export async function sendLiveActivity(
  ctx: {
    runQuery: (ref: any, args: any) => Promise<any>;
    runMutation: (ref: any, args: any) => Promise<any>;
  },
  targets: LiveTarget[],
  payload: unknown,
  options: { priority: 5 | 10; collapseId?: string },
): Promise<{ sent: number; dropped: number }> {
  if (targets.length === 0 || !isConfigured()) return { sent: 0, dropped: 0 };
  const jwt = await providerToken(ctx);
  const topic = `${requireEnv("APNS_BUNDLE_ID")}.push-type.liveactivity`;
  const headers: Record<string, string> = {
    "apns-push-type": "liveactivity",
    "apns-priority": String(options.priority),
    ...(options.collapseId ? { "apns-collapse-id": options.collapseId.slice(0, 64) } : {}),
  };
  const results = await Promise.all(
    targets.map(async (target): Promise<"sent" | "dropped" | "failed"> => {
      try {
        const first = await post(target.environment, target.token, jwt, topic, payload, headers);
        if (first.status === 200) return "sent";
        if (first.status === 410 || (first.status === 400 && first.text.includes("ExpiredToken"))) {
          await ctx.runMutation(internal.push.dropLiveToken, { table: target.table, id: target.id });
          return "dropped";
        }
        if (first.status === 400 && first.text.includes("BadDeviceToken")) {
          const other = target.environment === "sandbox" ? "production" : "sandbox";
          const retry = await post(other, target.token, jwt, topic, payload, headers);
          if (retry.status === 200) {
            await ctx.runMutation(internal.push.correctLiveEnvironment, {
              table: target.table,
              id: target.id,
              environment: other,
            });
            return "sent";
          }
          await ctx.runMutation(internal.push.dropLiveToken, { table: target.table, id: target.id });
          return "dropped";
        }
        console.error(`APNs live ${first.status}: ${first.text}`);
        return "failed";
      } catch (error) {
        console.error(`APNs live request failed: ${String(error)}`);
        return "failed";
      }
    }),
  );
  return {
    sent: results.filter((r) => r === "sent").length,
    dropped: results.filter((r) => r === "dropped").length,
  };
}

/** `sendLiveActivity` as an action, for a mutation to schedule. */
export const liveSend = internalAction({
  args: {
    targets: v.array(liveTarget),
    payload: v.any(),
    priority: v.union(v.literal(5), v.literal(10)),
    collapseId: v.optional(v.string()),
  },
  handler: async (ctx, { targets, payload, priority, collapseId }) => {
    return await sendLiveActivity(ctx, targets, payload, { priority, collapseId });
  },
});
