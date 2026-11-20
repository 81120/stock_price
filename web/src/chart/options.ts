import type { EChartsCoreOption } from "echarts/core";
import type { KPt, PPt, Pt } from "../downsample";
import { axisFmt24, fullDateTimeFmt, timeFmt } from "../formatters";

const C = {
  gold: "#f5b544",
  xaut: "#5eead4",
  prem: "#f472b6",
  grid: "#1e293b",
  axis: "#64748b",
  guide: "#475569",
};

/** Line + area-gradient colors for one chart. */
export interface Palette {
  color: string;
  areaTop: string;
  areaBottom: string;
}

export const GOLD: Palette = {
  color: C.gold,
  areaTop: "rgba(245,181,68,0.35)",
  areaBottom: "rgba(245,181,68,0.02)",
};

export const XAUT: Palette = {
  color: C.xaut,
  areaTop: "rgba(94,234,212,0.35)",
  areaBottom: "rgba(94,234,212,0.02)",
};

const PREM: Palette = {
  color: C.prem,
  areaTop: "rgba(244,114,182,0.35)",
  areaBottom: "rgba(244,114,182,0.02)",
};

export const CRYPTO_PALETTES: Record<
  "BTCUSDT" | "ETHUSDT" | "QQQBUSDT" | "SPYBUSDT" | "NVDABUSDT" | "ANTBUSDT",
  Palette
> = {
  BTCUSDT: {
    color: "#f7931a",
    areaTop: "rgba(247,147,26,0.35)",
    areaBottom: "rgba(247,147,26,0.02)",
  },
  ETHUSDT: {
    color: "#627eea",
    areaTop: "rgba(98,126,234,0.35)",
    areaBottom: "rgba(98,126,234,0.02)",
  },
  QQQBUSDT: {
    color: "#38bdf8",
    areaTop: "rgba(56,189,248,0.35)",
    areaBottom: "rgba(56,189,248,0.02)",
  },
  SPYBUSDT: {
    color: "#a78bfa",
    areaTop: "rgba(167,139,250,0.35)",
    areaBottom: "rgba(167,139,250,0.02)",
  },
  NVDABUSDT: {
    color: "#4ade80",
    areaTop: "rgba(74,222,128,0.35)",
    areaBottom: "rgba(74,222,128,0.02)",
  },
  ANTBUSDT: {
    color: "#fb7185",
    areaTop: "rgba(251,113,133,0.35)",
    areaBottom: "rgba(251,113,133,0.02)",
  },
};

const SPAN_24H = 24 * 36e5;

const axisFmtFor = (span: number) => (span > SPAN_24H ? axisFmt24 : timeFmt);

/* Price scale bounds with 8% padding, mirroring the old scales() helper. */
function priceBounds(values: number[]): { minP: number; maxP: number } {
  let minP = Infinity;
  let maxP = -Infinity;
  for (const p of values) {
    if (p < minP) minP = p;
    if (p > maxP) maxP = p;
  }
  if (!Number.isFinite(minP)) [minP, maxP] = [0, 1];
  if (minP === maxP) [minP, maxP] = [minP - 1, maxP + 1];
  const pad = (maxP - minP) * 0.08;
  return { minP: minP - pad, maxP: maxP + pad };
}

/* Like [priceBounds] but the range always contains zero (premium / percent
 * charts), so the zero line stays visible. */
function zeroBounds(values: number[]): { minP: number; maxP: number } {
  let minP = 0;
  let maxP = 0;
  for (const v of values) {
    if (v < minP) minP = v;
    if (v > maxP) maxP = v;
  }
  if (minP === maxP) [minP, maxP] = [minP - 1, maxP + 1];
  const pad = (maxP - minP) * 0.08;
  return { minP: minP - pad, maxP: maxP + pad };
}

const fmtPct = (v: number) => (v >= 0 ? "+" : "") + v.toFixed(2) + "%";

/* A dashed zero guide line for premium / percent charts. */
const zeroMarkLine = {
  symbol: "none",
  label: { show: true, position: "end" as const, formatter: "0", color: C.axis, fontSize: 11 },
  lineStyle: { color: C.guide, type: "dashed" as const, opacity: 0.9 },
  data: [{ yAxis: 0 }],
};

/* Common tooltip / axis chrome for every chart. */
const tooltipBase = {
  trigger: "axis",
  backgroundColor: "#0b1220",
  borderColor: "#334155",
  padding: [8, 10],
  textStyle: { color: "#cbd5e1", fontSize: 12 },
  extraCssText: "line-height:1.7;",
};

const bottomXAxis = (gridIndex: number, axisFmt: Intl.DateTimeFormat) => ({
  type: "time",
  gridIndex,
  axisLine: { show: false },
  axisTick: { show: false },
  splitLine: { show: false },
  axisLabel: {
    show: true,
    color: C.axis,
    fontSize: 11,
    formatter: (val: number) => axisFmt.format(val),
  },
});

function areaGradient(p: Palette) {
  return {
    color: {
      type: "linear",
      x: 0,
      y: 0,
      x2: 0,
      y2: 1,
      colorStops: [
        { offset: 0, color: p.areaTop },
        { offset: 1, color: p.areaBottom },
      ],
    },
  };
}

/* Rows shown for one kline point in a tooltip (shared by XAUT and crypto). */
function klineTooltipRows(d: KPt): string[] {
  return [
    `收盘: <b>${d.p.toFixed(2)}</b>${d.k.closed ? "" : "（未收盘）"}`,
    `开: ${d.k.o.toFixed(2)} · 高: ${d.k.h.toFixed(2)} · 低: ${d.k.l.toFixed(2)}`,
    `量: ${d.k.v.toFixed(4)}`,
  ];
}

interface SinglePanelSpec {
  ts: number[];
  prices: number[];
  palette: Palette;
  bounds: (values: number[]) => { minP: number; maxP: number };
  tooltipRows: (i: number) => string[];
  markLine?: typeof zeroMarkLine;
}

/* Build a single-grid option: one line + area series with 最高/最低 marks and
 * a custom tooltip. */
function buildSinglePanel(spec: SinglePanelSpec): EChartsCoreOption {
  const { ts, prices } = spec;
  const span = ts.length > 1 ? ts[ts.length - 1]! - ts[0]! : 0;
  const axisFmt = axisFmtFor(span);
  const { minP, maxP } = spec.bounds(prices);

  const tooltipFormatter = (params: unknown): string => {
    const arr = Array.isArray(params) ? params : [params];
    const first = arr[0] as { dataIndex?: number } | undefined;
    const i = first && first.dataIndex !== undefined ? first.dataIndex : -1;
    if (i < 0 || i >= ts.length) return "";
    return [fullDateTimeFmt.format(ts[i]!), ...spec.tooltipRows(i)].join("<br>");
  };

  return {
    animation: false,
    tooltip: { ...tooltipBase, formatter: tooltipFormatter },
    grid: [{ left: 16, right: 74, top: 16, bottom: 24 }],
    xAxis: [bottomXAxis(0, axisFmt)],
    yAxis: [
      {
        type: "value",
        min: minP,
        max: maxP,
        splitNumber: 4,
        axisLine: { show: false },
        axisTick: { show: false },
        splitLine: { lineStyle: { color: C.grid } },
        axisLabel: { color: C.axis, fontSize: 11, formatter: (v: number) => v.toFixed(2) },
      },
    ],
    series: [
      {
        name: "价格",
        type: "line",
        data: ts.map((t, i) => [t, prices[i]]),
        symbol: "none",
        lineStyle: { color: spec.palette.color, width: 2 },
        areaStyle: areaGradient(spec.palette),
        markLine: spec.markLine,
      },
    ],
  };
}

/* Spot gold: single-panel price chart from stored quotes. */
export function buildOption(points: Pt[]): EChartsCoreOption {
  return buildSinglePanel({
    ts: points.map((d) => d.t),
    prices: points.map((d) => d.p),
    palette: GOLD,
    bounds: priceBounds,
    tooltipRows: (i) => {
      const d = points[i]!;
      return [`价格: <b>${d.q.price}</b>`, `涨跌: ${d.q.delta}（${d.q.deltaRatio}%）`];
    },
  });
}

/* A single-panel price chart for one kline series (crypto symbols and XAUT). */
export function buildCryptoOption(cpts: KPt[], palette: Palette): EChartsCoreOption {
  return buildSinglePanel({
    ts: cpts.map((d) => d.t),
    prices: cpts.map((d) => d.p),
    palette,
    bounds: priceBounds,
    tooltipRows: (i) => klineTooltipRows(cpts[i]!),
  });
}

/* XAUT (Tether Gold): kline chart in the teal XAUT palette. */
export function buildXautOption(kpts: KPt[]): EChartsCoreOption {
  return buildCryptoOption(kpts, XAUT);
}

/* XAUT premium over spot gold: single panel around a zero line. */
export function buildPremiumOption(ppts: PPt[]): EChartsCoreOption {
  return buildSinglePanel({
    ts: ppts.map((d) => d.t),
    prices: ppts.map((d) => d.p),
    palette: PREM,
    bounds: zeroBounds,
    tooltipRows: (i) => {
      const d = ppts[i]!;
      return [
        `溢价: <b>${d.p >= 0 ? "+" : ""}${d.p.toFixed(2)}</b> 美元/盎司`,
        `比例: ${d.d.premiumPct >= 0 ? "+" : ""}${d.d.premiumPct.toFixed(2)}%`,
        `XAUT: ${d.d.xaut.toFixed(2)} · 现货: ${d.d.spot.toFixed(2)}`,
      ];
    },
    markLine: zeroMarkLine,
  });
}

/* Rebase a [t, price] series to ±% from its first point. */
function rebase(data: [number, number][]): [number, number][] {
  if (data.length === 0) return [];
  const base = data[0][1];
  if (!Number.isFinite(base) || base === 0) return [];
  return data.map(([t, p]) => [t, ((p - base) / base) * 100]);
}

/* Index of the sample whose timestamp is nearest to [t] (binary search over
 * ascending times); -1 for empty data. The compare tooltip needs this because
 * echarts only passes the series nearest to the pointer in axis-trigger
 * params, while the four series have non-aligned timestamps. */
function nearestIndex(data: [number, number][], t: number): number {
  if (data.length === 0) return -1;
  let lo = 0;
  let hi = data.length - 1;
  while (lo < hi) {
    const mid = (lo + hi) >> 1;
    if (data[mid]![0] < t) lo = mid + 1;
    else hi = mid;
  }
  if (lo > 0 && Math.abs(data[lo - 1]![0] - t) < Math.abs(data[lo]![0] - t)) return lo - 1;
  return lo;
}

/* One series of the normalized-compare chart: [name]/[color] for the legend,
 * [pts] the raw drawn points rebased to ±% from the window start. */
export interface CompareSeries {
  name: string;
  color: string;
  pts: { t: number; p: number }[];
}

/* All series rebased to ±% from the start of the window, so relative moves
 * across differently-priced symbols are immediately comparable. */
export function buildCompareOption(series: CompareSeries[]): EChartsCoreOption {
  const rebased = series.map((s) => ({
    ...s,
    data: rebase(s.pts.map((d) => [d.t, d.p] as [number, number])),
  }));
  const all = rebased.flatMap((s) => s.data.map(([, v]) => v));
  const { minP, maxP } = zeroBounds(all);
  const t0 = Math.min(...rebased.flatMap((s) => s.data.map(([t]) => t)));
  const t1 = Math.max(...rebased.flatMap((s) => s.data.map(([t]) => t)));
  const span = Number.isFinite(t0) && Number.isFinite(t1) ? t1 - t0 : 0;
  const axisFmt = axisFmtFor(span);

  const tooltipFormatter = (params: unknown): string => {
    const arr = Array.isArray(params) ? params : [params];
    const first = arr[0] as { axisValue?: number | string; value?: [number, number] } | undefined;
    const tRaw = first?.axisValue;
    const t = typeof tRaw === "number" ? tRaw : first?.value?.[0];
    if (t === undefined) return "";
    const rows: string[] = [];
    for (const s of rebased) {
      const i = nearestIndex(s.data, t);
      if (i < 0) continue;
      const [, v] = s.data[i]!;
      rows.push(
        `<span style="color:${s.color}">●</span> ${s.name}: <b>${fmtPct(v)}</b>（${s.pts[i]!.p.toFixed(2)}）`,
      );
    }
    return [fullDateTimeFmt.format(t), ...rows].join("<br>");
  };

  return {
    animation: false,
    tooltip: { ...tooltipBase, formatter: tooltipFormatter },
    legend: {
      show: true,
      top: 0,
      right: 74,
      itemWidth: 14,
      textStyle: { color: "#cbd5e1", fontSize: 11 },
    },
    grid: [{ left: 16, right: 74, top: 26, bottom: 24 }],
    xAxis: [bottomXAxis(0, axisFmt)],
    yAxis: [
      {
        type: "value",
        min: minP,
        max: maxP,
        splitNumber: 4,
        axisLine: { show: false },
        axisTick: { show: false },
        splitLine: { lineStyle: { color: C.grid } },
        axisLabel: { color: C.axis, fontSize: 11, formatter: (v: number) => fmtPct(v) },
      },
    ],
    series: rebased.map((s, i) => ({
      name: s.name,
      type: "line" as const,
      data: s.data,
      symbol: "none",
      itemStyle: { color: s.color },
      lineStyle: { color: s.color, width: 2 },
      markLine: i === 0 ? zeroMarkLine : undefined,
    })),
  };
}
