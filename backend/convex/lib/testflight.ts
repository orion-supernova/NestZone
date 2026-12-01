// What TestFlight would actually let somebody install, asked of App Store
// Connect. The App Store lookup knows nothing about TestFlight builds.
//
//   npx convex env set ASC_API_KEY_ID     <10-char key id>
//   npx convex env set ASC_API_ISSUER_ID  <issuer uuid>
//   npx convex env set -- ASC_API_KEY_P8  "$(cat AuthKey_XXXXXXXXXX.p8)"
//   npx convex env set APPLE_APP_ID       <the app's numeric Apple ID>
//
// A key with the **Developer** role is enough, and nothing here writes. A team
// key covers every app in the team, so never give the server a stronger one.
// Unset: no TestFlight version is ever reported.

import { SignJWT, importPKCS8 } from "jose";

type Resource = {
  type: string;
  id: string;
  attributes?: Record<string, unknown>;
  relationships?: Record<string, { data?: { id: string } | null }>;
};

export type BuildsPayload = { data?: Resource[]; included?: Resource[] };

/**
 * The newest version testers have. There are only internal testers (the owner
 * retired the external group, 2026-11-30); the app is on the App Store for
 * everybody else.
 *
 * `IN_BETA_TESTING` is the only state that means "testers have it now": a
 * build can be processed and still waiting to be handed out.
 */
export function pickTestFlightVersion(
  payload: BuildsPayload,
  compare: (a: string, b: string) => number,
): string | null {
  const included = new Map(
    (payload.included ?? []).map((r) => [`${r.type}:${r.id}`, r.attributes ?? {}]),
  );
  let newest: string | null = null;

  for (const build of payload.data ?? []) {
    if (build.attributes?.processingState !== "VALID") continue;
    if (build.attributes?.expired) continue;
    const related = (type: string, name: string) => {
      const id = build.relationships?.[name]?.data?.id;
      return id ? included.get(`${type}:${id}`) : undefined;
    };
    const version = related("preReleaseVersions", "preReleaseVersion")?.version;
    if (typeof version !== "string") continue;
    if (related("buildBetaDetails", "buildBetaDetail")?.internalBuildState !== "IN_BETA_TESTING") {
      continue;
    }
    if (newest === null || compare(version, newest) > 0) newest = version;
  }
  return newest;
}

export type VersionsPayload = {
  data?: { attributes?: { versionString?: string } }[];
};

/**
 * Never offer anything newer than a version that is with App Review. A
 * reviewer's install carries a sandbox receipt, so the app takes it for a
 * TestFlight one; a newer build would put "update from TestFlight" in front of
 * them.
 */
export function capToReview(
  testFlight: string | null,
  inReview: VersionsPayload,
  compare: (a: string, b: string) => number,
): string | null {
  let capped = testFlight;
  for (const item of inReview.data ?? []) {
    const version = item.attributes?.versionString;
    if (version && capped !== null && compare(capped, version) > 0) capped = version;
  }
  return capped;
}

/**
 * `undefined` when the key is not configured, `null` when testers have no
 * build. Throws when App Store Connect cannot
 * be asked, so the caller keeps its last answer.
 */
export async function fetchTestFlightVersion(
  compare: (a: string, b: string) => number,
): Promise<string | null | undefined> {
  const keyId = process.env.ASC_API_KEY_ID;
  const issuer = process.env.ASC_API_ISSUER_ID;
  const pem = process.env.ASC_API_KEY_P8;
  const appId = process.env.APPLE_APP_ID;
  if (!keyId || !issuer || !pem || !appId) return undefined;

  const key = await importPKCS8(pem, "ES256");
  const jwt = await new SignJWT({})
    .setProtectedHeader({ alg: "ES256", kid: keyId, typ: "JWT" })
    .setIssuer(issuer)
    .setIssuedAt()
    .setExpirationTime("5m")
    .setAudience("appstoreconnect-v1")
    .sign(key);

  const query = new URLSearchParams({
    "filter[app]": appId,
    "filter[processingState]": "VALID",
    "filter[expired]": "false",
    sort: "-uploadedDate",
    limit: "30",
    include: "preReleaseVersion,buildBetaDetail",
  });
  const get = async (path: string) => {
    const response = await fetch(`https://api.appstoreconnect.apple.com${path}`, {
      headers: { authorization: `Bearer ${jwt}` },
    });
    if (!response.ok) throw new Error(`App Store Connect answered ${response.status}`);
    return await response.json();
  };
  const reviewQuery = new URLSearchParams({
    "filter[platform]": "IOS",
    // Rejected too: a reviewer can open that build again from Resolution Center.
    "filter[appStoreState]": "WAITING_FOR_REVIEW,IN_REVIEW,REJECTED,METADATA_REJECTED",
  });
  const ask = async () => {
    // Both or neither: without the review answer the newest build is not safe
    // to name, so the caller keeps its last one.
    const [builds, inReview] = await Promise.all([
      get(`/v1/builds?${query}`),
      get(`/v1/apps/${appId}/appStoreVersions?${reviewQuery}`),
    ]);
    return capToReview(pickTestFlightVersion(builds, compare), inReview, compare);
  };
  // The phone is waiting on this for the App Store's answer and a forced
  // update too, so Apple does not get long.
  let timer: ReturnType<typeof setTimeout> | undefined;
  const tooSlow = new Promise<never>((_, reject) => {
    timer = setTimeout(() => reject(new Error("App Store Connect took too long")), 5000);
  });
  try {
    return await Promise.race([ask(), tooSlow]);
  } finally {
    clearTimeout(timer);
  }
}
