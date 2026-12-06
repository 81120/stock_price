export const UP = "#ef4444";
export const DOWN = "#22c55e";
export const FLAT = "#94a3b8";

export function deltaColor(v: number | null): string {
  if (v === null || !Number.isFinite(v) || v === 0) return FLAT;
  return v > 0 ? UP : DOWN;
}
