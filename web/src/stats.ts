import { deltaColor } from "./colors";

/** Detailed statistics for one chart window, computed over its drawn points. */
export interface SeriesStats {
  min: number;
  max: number;
  stdDev: number;
  changePct: number | null;
  slopePerHour: number | null;
}

/** One metric chip shown under a chart. [title] carries the calculation
 * method and is displayed on hover. */
export interface StatItem {
  label: string;
  value: string;
  color?: string;
  title: string;
}

/** Compute window statistics from parallel time (epoch ms) and value arrays.
 * Returns null for an empty window. Formulas:
 * - stdDev (σ)     = √(Σ(xᵢ−μ)² / N)
 * - changePct      = (x_N − x_1) / |x_1| × 100
 * - slopePerHour   = least-squares slope of x against t, scaled to per hour */
export function seriesStats(ts: number[], values: number[]): SeriesStats | null {
  const n = values.length;
  if (n === 0 || ts.length !== n) return null;
  let min = Infinity;
  let max = -Infinity;
  let sum = 0;
  for (const v of values) {
    if (v < min) min = v;
    if (v > max) max = v;
    sum += v;
  }
  const avg = sum / n;
  let sqSum = 0;
  for (const v of values) sqSum += (v - avg) * (v - avg);
  const first = values[0]!;
  const last = values[n - 1]!;
  const changePct = first !== 0 ? ((last - first) / Math.abs(first)) * 100 : null;
  let tSum = 0;
  for (const t of ts) tSum += t;
  const tMean = tSum / n;
  let num = 0;
  let den = 0;
  for (let i = 0; i < n; i++) {
    const dt = ts[i]! - tMean;
    num += dt * (values[i]! - avg);
    den += dt * dt;
  }
  const slopePerHour = den > 0 ? (num / den) * 36e5 : null;
  return {
    min,
    max,
    stdDev: Math.sqrt(sqSum / n),
    changePct,
    slopePerHour,
  };
}

/** Build the standard metric chips for one chart window; [digits] is the
 * decimal precision of price-like values. */
export function statsFor(pts: { t: number; p: number }[], digits = 2): StatItem[] {
  const s = seriesStats(
    pts.map((d) => d.t),
    pts.map((d) => d.p),
  );
  if (s === null) return [];
  const f = (v: number) => v.toFixed(digits);
  const pct = (v: number | null) => (v === null ? "--" : `${v >= 0 ? "+" : ""}${v.toFixed(2)}%`);
  const perHour = (v: number | null) =>
    v === null ? "--" : `${v >= 0 ? "+" : ""}${v.toFixed(digits)}/时`;
  return [
    { label: "最高", value: f(s.max), title: "max(xᵢ)：窗口内最大值" },
    { label: "最低", value: f(s.min), title: "min(xᵢ)：窗口内最小值" },
    { label: "波动σ", value: f(s.stdDev), title: "总体标准差 σ = √(Σ(xᵢ−μ)² / N)" },
    {
      label: "涨跌",
      value: pct(s.changePct),
      color: deltaColor(s.changePct),
      title: "(末值 − 首值) / |首值| × 100%",
    },
    {
      label: "趋势",
      value: perHour(s.slopePerHour),
      color: deltaColor(s.slopePerHour),
      title: "最小二乘线性回归斜率：Σ(tᵢ−t̄)(xᵢ−x̄) / Σ(tᵢ−t̄)²，按每小时计",
    },
  ];
}
