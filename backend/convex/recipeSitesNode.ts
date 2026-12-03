"use node";

// The Node half of `recipeSites:add`: fetch a site and decide whether it
// really carries recipes. Uses recipeImport.ts's fenced fetch (public
// addresses only, three fenced redirects, 3 MB, HTML only) and its parser.
//
// Accepted when the page itself has a schema.org Recipe (JSON-LD or
// microdata), or when one of up to three same-site links on it that look
// like a single recipe does. Every fetch shares one ten-second budget.

import { ConvexError, v } from "convex/values";
import { internalAction } from "./_generated/server";
import { fenced, fetchPage, pageHasRecipe, recipeLinks, siteNameOf } from "./recipeImport";
import { isIpHost, siteHost, withinDomain } from "./lib/recipeSites";

const BUDGET_MS = 10_000;
const LINKS_CHECKED = 3;

export const verify = internalAction({
  args: { url: v.string(), domain: v.string() },
  returns: v.object({ domain: v.string(), name: v.string(), url: v.string() }),
  handler: async (_ctx, { url }) => {
    const deadline = Date.now() + BUDGET_MS;
    const start = fenced(url);
    let page: { url: URL; html: string };
    try {
      page = await fetchPage(start, deadline);
    } catch (err) {
      if (err instanceof ConvexError) throw err;
      throw new ConvexError({ code: "IMPORT_FAILED", reason: "unexpected" });
    }
    // The site is where the page ended up, after any redirect: its exact
    // host (only `www.` dropped), never a parent of it.
    const domain = siteHost(page.url.hostname);
    if (!domain.includes(".") || isIpHost(domain)) {
      throw new ConvexError({ code: "SITE_INVALID" });
    }
    const sameSite = (host: string) => withinDomain(host, domain);

    let found = pageHasRecipe(page.html);
    if (!found) {
      for (const link of recipeLinks(page.html, page.url, sameSite, LINKS_CHECKED)) {
        if (Date.now() >= deadline) break;
        try {
          const next = await fetchPage(fenced(link.toString()), deadline);
          if (pageHasRecipe(next.html)) {
            found = true;
            break;
          }
        } catch {
          // One unreadable recipe page is not the site's verdict.
        }
      }
    }
    if (!found) {
      console.warn(`recipeSites:add ${domain}: no recipe`);
      throw new ConvexError({ code: "SITE_NO_RECIPE" });
    }

    const startUrl = page.url.toString();
    return {
      domain,
      name: siteNameOf(page.html) ?? domain,
      url: startUrl.length <= 2048 ? startUrl : `https://${page.url.hostname}/`,
    };
  },
});
