// A movie round's phases, worked out from its items and votes. Pure: no
// database, so scripts/test-movie-round.mjs can run it on its own.
//
// Voting: somebody the round is waiting for still has cards to swipe.
// Decided: everyone it waits for has answered every card. The round stays
//   `active` so its matches stay in front of the house for the evening; the
//   poll carries `decided_at` and `result` (the top film) for the dock.
// Closed: somebody closed it, or `polls:sweepMovieRounds` did (a decided round
//   once the evening is over, an untouched one after a day).

/** How long a decided round stays in the dock before the sweep closes it. */
export const DECIDED_KEEP_MS = 6 * 60 * 60 * 1000;
/** A round nobody has touched for this long is closed by the sweep. */
export const IDLE_CLOSE_MS = 24 * 60 * 60 * 1000;

export type RoundItemInput = {
  external_id: string;
  label?: string;
  thumbnail_url?: string;
  order?: number;
};
export type RoundVoteInput = {
  user_id: string;
  target_external_id: string;
  vote: boolean;
  created?: number;
  updated?: number;
};

export type RoundResult = {
  external_id: string;
  label?: string;
  thumbnail_url?: string;
  /** How many of the people the round waited for said yes. */
  yes: number;
  /** Every one of them said yes: a match, not just the closest. */
  agreed: boolean;
};

export type RoundProgress = {
  /** Who the round waits for: the house now, less anybody who joined after it began. */
  required: string[];
  /** Of those, who has answered every card. */
  finished: string[];
  complete: boolean;
  /** The top film: most yeses, ties to the earlier card. Null when nobody said yes. */
  result: RoundResult | null;
  /** When the last vote landed (or 0 when there is none). */
  lastVoteAt: number;
};

export function roundProgress(input: {
  items: RoundItemInput[];
  votes: RoundVoteInput[];
  /** The house's members now. */
  members: string[];
  /** The house's members when the round began; absent on rounds older than this field. */
  startedWith?: string[];
}): RoundProgress {
  const began = input.startedWith && input.startedWith.length > 0 ? new Set(input.startedWith) : null;
  const required = [...new Set(input.members)].filter((m) => !began || began.has(m));
  const people = new Set(required);
  const targets = new Set(input.items.map((i) => i.external_id));

  const answered = new Map<string, Set<string>>();
  const yes = new Map<string, Set<string>>();
  let lastVoteAt = 0;
  for (const v of input.votes) {
    lastVoteAt = Math.max(lastVoteAt, v.updated ?? 0, v.created ?? 0);
    if (!targets.has(v.target_external_id) || !people.has(v.user_id)) continue;
    const mine = answered.get(v.user_id) ?? new Set<string>();
    mine.add(v.target_external_id);
    answered.set(v.user_id, mine);
    if (v.vote) {
      const s = yes.get(v.target_external_id) ?? new Set<string>();
      s.add(v.user_id);
      yes.set(v.target_external_id, s);
    }
  }

  const finished = targets.size === 0
    ? []
    : required.filter((m) => (answered.get(m)?.size ?? 0) >= targets.size);
  const complete = targets.size > 0 && required.length > 0 && finished.length === required.length;

  const ordered = input.items
    .map((item, index) => ({ item, index }))
    .sort((a, b) => (a.item.order ?? a.index) - (b.item.order ?? b.index));
  let best: { item: RoundItemInput; yes: number } | null = null;
  for (const { item } of ordered) {
    const n = yes.get(item.external_id)?.size ?? 0;
    if (n > 0 && (best === null || n > best.yes)) best = { item, yes: n };
  }
  const result: RoundResult | null = best
    ? {
        external_id: best.item.external_id,
        ...(best.item.label !== undefined ? { label: best.item.label } : {}),
        ...(best.item.thumbnail_url !== undefined ? { thumbnail_url: best.item.thumbnail_url } : {}),
        yes: best.yes,
        agreed: required.length > 0 && best.yes >= required.length,
      }
    : null;

  return { required, finished, complete, result, lastVoteAt };
}

/** What the sweep does with an active round. */
export function sweepVerdict(input: {
  now: number;
  created?: number;
  updated?: number;
  decidedAt?: number;
  lastVoteAt: number;
}): "keep" | "closeDecided" | "closeIdle" {
  if (input.decidedAt !== undefined && input.now - input.decidedAt >= DECIDED_KEEP_MS) return "closeDecided";
  const last = Math.max(input.created ?? 0, input.updated ?? 0, input.lastVoteAt);
  if (input.now - last >= IDLE_CLOSE_MS) return "closeIdle";
  return "keep";
}

function sameSet(a: string[] | undefined, b: string[]): boolean {
  const x = a ?? [];
  if (x.length !== b.length) return false;
  const s = new Set(x);
  return b.every((v) => s.has(v));
}

function sameResult(a: RoundResult | undefined, b: RoundResult | null): boolean {
  if (!a || !b) return !a && !b;
  return a.external_id === b.external_id && a.yes === b.yes && a.agreed === b.agreed
    && a.label === b.label && a.thumbnail_url === b.thumbnail_url;
}

/**
 * The patch that brings a poll's stored phase in line with its progress, or
 * null when nothing moved (so a swipe that changes nobody's phase writes
 * nothing to the poll and re-publishes no list).
 *
 * `decided_at` is when the last vote landed by default, not when this ran: a
 * round the sweep finds decided days late is closed at once, not shown as
 * tonight's. See `stamp`.
 */
export function phasePatch(
  stored: { finished_ids?: string[]; decided_at?: number; result?: RoundResult },
  progress: RoundProgress,
  now: number,
  /**
   * What a newly decided round is stamped with: the last vote (a vote
   * decided it, or a round from before phases found decided late), or now
   * (somebody leaving decided it, so it still gets its evening).
   */
  stamp: "lastVote" | "now" = "lastVote",
): { finished_ids: string[]; decided_at: number | undefined; result: RoundResult | undefined } | null {
  const fresh = stamp === "now" || progress.lastVoteAt <= 0 ? now : progress.lastVoteAt;
  const decidedAt = progress.complete ? stored.decided_at ?? fresh : undefined;
  const result = progress.complete ? progress.result ?? undefined : undefined;
  if (
    sameSet(stored.finished_ids, progress.finished)
    && stored.decided_at === decidedAt
    && sameResult(stored.result, result ?? null)
  ) return null;
  return { finished_ids: progress.finished, decided_at: decidedAt, result };
}
