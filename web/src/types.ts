export interface Quote {
  showName: string;
  unit: string;
  time: number;
  fetchedAt: number;
  open: string;
  close: string;
  high: string;
  low: string;
  price: string;
  delta: string;
  deltaRatio: string;
}

export interface QuotesResp {
  quotes: Quote[];
}

export interface Kline {
  t: number;
  ct: number;
  o: number;
  h: number;
  l: number;
  c: number;
  v: number;
  closed: boolean;
}

export interface KlinesResp {
  klines: Kline[];
}

export interface Premium {
  t: number;
  xaut: number;
  spot: number;
  premium: number;
  premiumPct: number;
}

export interface PremiumsResp {
  premiums: Premium[];
}
