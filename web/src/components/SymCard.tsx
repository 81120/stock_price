import type { EChartsCoreOption } from "echarts/core";
import type { StatItem } from "../stats";
import EChart from "../chart/EChart";
import PriceRow from "./PriceRow";
import StatsRow from "./StatsRow";

/** A compact side-by-side card: symbol header, small price row, stats, chart. */
export default function SymCard({
  title,
  note,
  price,
  delta,
  color,
  stats,
  option,
}: {
  title: string;
  note?: string;
  price: string;
  delta: string;
  color: string;
  stats: StatItem[];
  option: EChartsCoreOption;
}) {
  return (
    <div className="card">
      <div className="sym-head">
        <h3>{title}</h3>
        {note && <span className="k">{note}</span>}
      </div>
      <PriceRow small price={price} delta={delta} color={color} />
      <StatsRow items={stats} />
      <EChart option={option} />
    </div>
  );
}
