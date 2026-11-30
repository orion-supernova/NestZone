import { v } from "convex/values";
import { query } from "./_generated/server";

/**
 * What a phone asks to find out whether its websocket still carries anything.
 *
 * `nonce` is the point: the client hands a second subscriber to a query it
 * already holds the cached value without asking the server, so only a query
 * nobody has asked before proves a round trip. Reads nothing, needs nobody.
 */
export const ping = query({
  args: { nonce: v.string() },
  handler: async () => null,
});
