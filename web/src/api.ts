import type { Kline, KlinesResp, Premium, PremiumsResp, Quote, QuotesResp } from "./types";

export interface FetchOpts {
  limit: number;
  since?: number;
}

async function getJson<T>(url: string): Promise<T> {
  const r = await fetch(url, { cache: "no-store" });
  if (!r.ok) throw new Error(`HTTP ${r.status}`);
  return (await r.json()) as T;
}

function withQuery(endpoint: string, { limit, since }: FetchOpts): string {
  const params = new URLSearchParams({ limit: String(limit) });
  if (since !== undefined) params.set("since", String(since));
  const sep = endpoint.includes("?") ? "&" : "?";
  return `${endpoint}${sep}${params.toString()}`;
}

/** Stored spot quotes for the tracked code. */
export function fetchQuotes(opts: FetchOpts): Promise<Quote[]> {
  return getJson<QuotesResp>(withQuery("/api/quotes", opts)).then((r) => r.quotes);
}

/** Stored 1-minute klines of [symbol]. */
export function fetchKlines(symbol: string, opts: FetchOpts): Promise<Kline[]> {
  return getJson<KlinesResp>(withQuery(`/api/klines?symbol=${symbol}`, opts)).then((r) => r.klines);
}

/** Stored premium snapshots (XAUT vs spot). */
export function fetchPremium(opts: FetchOpts): Promise<Premium[]> {
  return getJson<PremiumsResp>(withQuery("/api/premium", opts)).then((r) => r.premiums);
}
