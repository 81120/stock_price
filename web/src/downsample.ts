import type { Kline, Premium, Quote } from "./types";

export const REFRESH_MS = 5000;
export const LIMIT = 10000;
export const MAX_DRAW = 600;

export type RangeKey =
  | "12h"
  | "1d"
  | "2d"
  | "3d"
  | "1w"
  | "2w"
  | "3w"
  | "1mo"
  | "2mo"
  | "3mo"
  | "all";

export const RANGE_LABELS: { key: RangeKey; label: string }[] = [
  { key: "12h", label: "近12小时" },
  { key: "1d", label: "近1天" },
  { key: "2d", label: "近2天" },
  { key: "3d", label: "近3天" },
  { key: "1w", label: "近1周" },
  { key: "2w", label: "近2周" },
  { key: "3w", label: "近3周" },
  { key: "1mo", label: "近1月" },
  { key: "2mo", label: "近2月" },
  { key: "3mo", label: "近3月" },
  { key: "all", label: "全部" },
];

const RANGE_MS: Record<Exclude<RangeKey, "all">, number> = {
  "12h": 12 * 36e5,
  "1d": 864e5,
  "2d": 2 * 864e5,
  "3d": 3 * 864e5,
  "1w": 7 * 864e5,
  "2w": 14 * 864e5,
  "3w": 21 * 864e5,
  "1mo": 30 * 864e5,
  "2mo": 60 * 864e5,
  "3mo": 90 * 864e5,
};

/** A drawn point: [t] is fetched-at (ms), [p] the parsed price, [q] the raw quote. */
export interface Pt {
  t: number;
  p: number;
  q: Quote;
}

/** A drawn kline point: [t] is open time (ms), [p] the close price, [k] the raw kline. */
export interface KPt {
  t: number;
  p: number;
  k: Kline;
}

/** A drawn premium point: [t] is snapshot time (ms), [p] the premium, [d] the raw snapshot. */
export interface PPt {
  t: number;
  p: number;
  d: Premium;
}

/** The `since` epoch-ms filter for a range, or undefined for "all". */
export function rangeSinceMs(range: RangeKey): number | undefined {
  return range === "all" ? undefined : Date.now() - RANGE_MS[range];
}

/** Keep at most [max] points, always keeping the newest one. */
export function downsample<T>(raw: T[], max = MAX_DRAW): T[] {
  if (raw.length <= max) return raw;
  const step = Math.ceil(raw.length / max);
  return raw.filter((_, i) => i % step === 0 || i === raw.length - 1);
}
