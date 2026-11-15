import type { StatItem } from "../stats";

/** A row of metric chips summarizing one chart window; hovering a chip shows
 * its calculation method. */
export default function StatsRow({
  items,
  label,
  labelColor,
}: {
  items: StatItem[];
  label?: string;
  labelColor?: string;
}) {
  if (items.length === 0) return null;
  return (
    <div className="stats-row">
      {label && (
        <span className="stats-row-label" style={labelColor ? { color: labelColor } : undefined}>
          {label}
        </span>
      )}
      {items.map((it) => (
        <div className="schip" key={it.label} title={it.title}>
          <span className="schip-k">{it.label}</span>
          <span className="schip-v" style={it.color ? { color: it.color } : undefined}>
            {it.value}
          </span>
        </div>
      ))}
    </div>
  );
}
