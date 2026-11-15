import { useEffect, useRef } from "react";
import * as echarts from "echarts/core";
import { LineChart } from "echarts/charts";
import {
  GridComponent,
  LegendComponent,
  MarkLineComponent,
  TooltipComponent,
} from "echarts/components";
import { CanvasRenderer } from "echarts/renderers";
import type { EChartsCoreOption } from "echarts/core";

echarts.use([
  LineChart,
  GridComponent,
  TooltipComponent,
  MarkLineComponent,
  LegendComponent,
  CanvasRenderer,
]);

/** A generic ECharts canvas bound to [option], resizing with its container.
 * Options are re-applied with notMerge on every update, which would reset
 * internal state, so legend toggle selections are captured and re-applied. */
export default function EChart({ option }: { option: EChartsCoreOption }) {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const chartRef = useRef<ReturnType<typeof echarts.init> | null>(null);
  const legendSelRef = useRef<Record<string, boolean> | undefined>(undefined);

  useEffect(() => {
    const el = containerRef.current;
    if (!el) return;
    const chart = echarts.init(el);
    chartRef.current = chart;
    chart.on("legendselectchanged", (params: unknown) => {
      const sel = (params as { selected?: Record<string, boolean> }).selected;
      if (sel !== undefined) legendSelRef.current = sel;
    });
    const ro = new ResizeObserver(() => chart.resize());
    ro.observe(el);
    return () => {
      ro.disconnect();
      chart.dispose();
      chartRef.current = null;
    };
  }, []);

  useEffect(() => {
    const chart = chartRef.current;
    if (!chart) return;
    const sel = legendSelRef.current;
    const merged: EChartsCoreOption =
      sel === undefined
        ? option
        : { ...option, legend: { ...(option.legend as object | undefined), selected: sel } };
    chart.setOption(merged, { notMerge: true });
  }, [option]);

  return <div ref={containerRef} className="chart" />;
}
