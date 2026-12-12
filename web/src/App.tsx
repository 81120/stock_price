import { useCallback, useEffect, useMemo, useState } from "react";
import { fetchKlines, fetchPremium, fetchQuotes } from "./api";
import {
  POINTS,
  RANGE_LABELS,
  REFRESH_MS,
  downsample,
  rangeSinceMs,
  type KPt,
  type PPt,
  type Pt,
  type RangeKey,
} from "./downsample";
import type { Kline } from "./types";
import { usePolling } from "./hooks/usePolling";
import { statsFor } from "./stats";
import { deltaColor } from "./colors";
import PriceRow from "./components/PriceRow";
import RangePicker from "./components/RangePicker";
import ErrorBar from "./components/ErrorBar";
import SubHeader from "./components/SubHeader";
import StatsRow from "./components/StatsRow";
import SymCard from "./components/SymCard";
import EChart from "./chart/EChart";
import {
  CRYPTO_PALETTES,
  GOLD,
  XAUT as XAUT_PAL,
  buildCompareOption,
  buildCryptoOption,
  buildOption,
  buildPremiumOption,
  buildXautOption,
  type CompareSeries,
} from "./chart/options";

const XAUT = "XAUTUSDT";
const BTC = "BTCUSDT";
const ETH = "ETHUSDT";
const QQQ = "QQQBUSDT";
const SPY = "SPYBUSDT";
const NVDA = "NVDABUSDT";
const ANT = "ANTBUSDT";

interface PriceDelta {
  price: string;
  delta: string;
  color: string;
}

const EMPTY_ROW: PriceDelta = { price: "--", delta: "", color: deltaColor(null) };

function toKPt(k: Kline): KPt {
  return { t: k.t, p: k.c, k };
}

function klineRow(kpts: KPt[]): PriceDelta {
  if (kpts.length === 0) return EMPTY_ROW;
  const last = kpts[kpts.length - 1];
  const first = kpts[0].p;
  const d = last.p - first;
  const pct = first !== 0 ? (d / first) * 100 : 0;
  const sign = d > 0 ? "+" : "";
  return {
    price: last.p.toFixed(2),
    delta: `${sign}${d.toFixed(2)}（${sign}${pct.toFixed(2)}%）`,
    color: deltaColor(d),
  };
}

function premiumRow(ppts: PPt[]): PriceDelta {
  if (ppts.length === 0) return EMPTY_ROW;
  const last = ppts[ppts.length - 1];
  const sign = last.p > 0 ? "+" : "";
  return {
    price: `${sign}${last.p.toFixed(2)}`,
    delta: `溢价率 ${sign}${last.d.premiumPct.toFixed(2)}%`,
    color: deltaColor(last.p),
  };
}

const RANGE_KEYS = RANGE_LABELS.map(({ key }) => key);

function rangeFromQuery(): RangeKey {
  const raw = new URLSearchParams(window.location.search).get("range");
  const candidate = raw ?? "";
  return RANGE_KEYS.includes(candidate as RangeKey) ? (candidate as RangeKey) : RANGE_LABELS[0].key;
}

function rangeToQuery(range: RangeKey): void {
  const url = new URL(window.location.href);
  url.searchParams.set("range", range);
  window.history.replaceState(null, "", url.toString());
}

export default function App() {
  const [range, setRange] = useState<RangeKey>(rangeFromQuery);

  useEffect(() => {
    rangeToQuery(range);
  }, [range]);

  const quotesFetcher = useCallback(
    () => fetchQuotes({ points: POINTS, since: rangeSinceMs(range) }),
    [range],
  );
  const xautFetcher = useCallback(
    () => fetchKlines(XAUT, { points: POINTS, since: rangeSinceMs(range) }),
    [range],
  );
  const btcFetcher = useCallback(
    () => fetchKlines(BTC, { points: POINTS, since: rangeSinceMs(range) }),
    [range],
  );
  const ethFetcher = useCallback(
    () => fetchKlines(ETH, { points: POINTS, since: rangeSinceMs(range) }),
    [range],
  );
  const qqqFetcher = useCallback(
    () => fetchKlines(QQQ, { points: POINTS, since: rangeSinceMs(range) }),
    [range],
  );
  const spyFetcher = useCallback(
    () => fetchKlines(SPY, { points: POINTS, since: rangeSinceMs(range) }),
    [range],
  );
  const nvdaFetcher = useCallback(
    () => fetchKlines(NVDA, { points: POINTS, since: rangeSinceMs(range) }),
    [range],
  );
  const antFetcher = useCallback(
    () => fetchKlines(ANT, { points: POINTS, since: rangeSinceMs(range) }),
    [range],
  );
  const premFetcher = useCallback(
    () => fetchPremium({ points: POINTS, since: rangeSinceMs(range) }),
    [range],
  );

  const quotes = usePolling(quotesFetcher, REFRESH_MS);
  const xaut = usePolling(xautFetcher, REFRESH_MS);
  const btc = usePolling(btcFetcher, REFRESH_MS);
  const eth = usePolling(ethFetcher, REFRESH_MS);
  const qqq = usePolling(qqqFetcher, REFRESH_MS);
  const spy = usePolling(spyFetcher, REFRESH_MS);
  const nvda = usePolling(nvdaFetcher, REFRESH_MS);
  const ant = usePolling(antFetcher, REFRESH_MS);
  const prem = usePolling(premFetcher, REFRESH_MS);

  const spotPts = useMemo(
    () =>
      downsample(
        (quotes.data ?? []).map((q): Pt => ({
          t: q.fetchedAt,
          p: Number.parseFloat(q.price),
          q,
        })),
      ),
    [quotes.data],
  );

  const xautPts = useMemo(() => downsample((xaut.data ?? []).map(toKPt)), [xaut.data]);
  const btcPts = useMemo(() => downsample((btc.data ?? []).map(toKPt)), [btc.data]);
  const ethPts = useMemo(() => downsample((eth.data ?? []).map(toKPt)), [eth.data]);
  const qqqPts = useMemo(() => downsample((qqq.data ?? []).map(toKPt)), [qqq.data]);
  const spyPts = useMemo(() => downsample((spy.data ?? []).map(toKPt)), [spy.data]);
  const nvdaPts = useMemo(() => downsample((nvda.data ?? []).map(toKPt)), [nvda.data]);
  const antPts = useMemo(() => downsample((ant.data ?? []).map(toKPt)), [ant.data]);
  const premPts = useMemo(
    () => downsample((prem.data ?? []).map((d): PPt => ({ t: d.t, p: d.premium, d }))),
    [prem.data],
  );

  const spotOption = useMemo(() => buildOption(spotPts), [spotPts]);
  const xautOption = useMemo(() => buildXautOption(xautPts), [xautPts]);
  const premOption = useMemo(() => buildPremiumOption(premPts), [premPts]);
  const btcOption = useMemo(() => buildCryptoOption(btcPts, CRYPTO_PALETTES.BTCUSDT), [btcPts]);
  const ethOption = useMemo(() => buildCryptoOption(ethPts, CRYPTO_PALETTES.ETHUSDT), [ethPts]);
  const qqqOption = useMemo(() => buildCryptoOption(qqqPts, CRYPTO_PALETTES.QQQBUSDT), [qqqPts]);
  const spyOption = useMemo(() => buildCryptoOption(spyPts, CRYPTO_PALETTES.SPYBUSDT), [spyPts]);
  const nvdaOption = useMemo(
    () => buildCryptoOption(nvdaPts, CRYPTO_PALETTES.NVDABUSDT),
    [nvdaPts],
  );
  const antOption = useMemo(() => buildCryptoOption(antPts, CRYPTO_PALETTES.ANTBUSDT), [antPts]);

  const cmpSeries = useMemo<CompareSeries[]>(
    () => [
      { name: "现货黄金", color: GOLD.color, pts: spotPts },
      { name: "XAUT", color: XAUT_PAL.color, pts: xautPts },
      { name: "BTC", color: CRYPTO_PALETTES.BTCUSDT.color, pts: btcPts },
      { name: "ETH", color: CRYPTO_PALETTES.ETHUSDT.color, pts: ethPts },
      { name: "QQQ", color: CRYPTO_PALETTES.QQQBUSDT.color, pts: qqqPts },
      { name: "SPY", color: CRYPTO_PALETTES.SPYBUSDT.color, pts: spyPts },
      { name: "NVDA", color: CRYPTO_PALETTES.NVDABUSDT.color, pts: nvdaPts },
      { name: "ANTB", color: CRYPTO_PALETTES.ANTBUSDT.color, pts: antPts },
    ],
    [spotPts, xautPts, btcPts, ethPts, qqqPts, spyPts, nvdaPts, antPts],
  );
  const cmpOption = useMemo(() => buildCompareOption(cmpSeries), [cmpSeries]);

  const spotStats = useMemo(() => statsFor(spotPts), [spotPts]);
  const xautStats = useMemo(() => statsFor(xautPts), [xautPts]);
  const premStats = useMemo(() => statsFor(premPts), [premPts]);
  const btcStats = useMemo(() => statsFor(btcPts), [btcPts]);
  const ethStats = useMemo(() => statsFor(ethPts), [ethPts]);
  const qqqStats = useMemo(() => statsFor(qqqPts), [qqqPts]);
  const spyStats = useMemo(() => statsFor(spyPts), [spyPts]);
  const nvdaStats = useMemo(() => statsFor(nvdaPts), [nvdaPts]);
  const antStats = useMemo(() => statsFor(antPts), [antPts]);

  const error = (
    [
      ["现货", quotes.error],
      ["XAUT", xaut.error],
      ["BTC", btc.error],
      ["ETH", eth.error],
      ["QQQ", qqq.error],
      ["SPY", spy.error],
      ["NVDA", nvda.error],
      ["ANTB", ant.error],
      ["溢价", prem.error],
    ] as [string, string | null][]
  )
    .filter(([, e]) => e !== null)
    .map(([label, e]) => `${label}: ${e}`)
    .join(" · ");

  const q = spotPts.length > 0 ? spotPts[spotPts.length - 1].q : null;
  const delta = q ? Number.parseFloat(q.delta) : null;
  const color = deltaColor(delta);
  const sign = delta !== null && delta > 0 ? "+" : "";

  const xautRow = klineRow(xautPts);
  const premRow = premiumRow(premPts);
  const btcRow = klineRow(btcPts);
  const ethRow = klineRow(ethPts);
  const qqqRow = klineRow(qqqPts);
  const spyRow = klineRow(spyPts);
  const nvdaRow = klineRow(nvdaPts);
  const antRow = klineRow(antPts);

  return (
    <main className="wrap">
      <RangePicker value={range} onChange={setRange} />

      <SubHeader title="黄金" note="现货轮询 · 币安 XAUT 1 分钟 K 线" />
      <div className="grid-2">
        <SymCard
          title="现货黄金"
          price={q ? q.price : "--"}
          delta={q ? `${sign}${q.delta}（${sign}${q.deltaRatio}%）` : ""}
          color={color}
          stats={spotStats}
          option={spotOption}
        />
        <SymCard
          title="XAUT（Tether Gold）"
          price={xautRow.price}
          delta={xautRow.delta}
          color={xautRow.color}
          stats={xautStats}
          option={xautOption}
        />
      </div>

      <SubHeader title="XAUT 溢价" note="每 30 秒快照 · XAUT − 现货（美元/盎司）" />
      <PriceRow small price={premRow.price} delta={premRow.delta} color={premRow.color} />
      <div className="card">
        <StatsRow items={premStats} />
        <EChart option={premOption} />
      </div>

      <SubHeader title="涨跌幅对比" note="窗口起点归一化涨跌幅 %" />
      <div className="card">
        <StatsRow items={spotStats} label="现货" labelColor={GOLD.color} />
        <StatsRow items={xautStats} label="XAUT" labelColor={XAUT_PAL.color} />
        <StatsRow items={btcStats} label="BTC" labelColor={CRYPTO_PALETTES.BTCUSDT.color} />
        <StatsRow items={ethStats} label="ETH" labelColor={CRYPTO_PALETTES.ETHUSDT.color} />
        <StatsRow items={qqqStats} label="QQQ" labelColor={CRYPTO_PALETTES.QQQBUSDT.color} />
        <StatsRow items={spyStats} label="SPY" labelColor={CRYPTO_PALETTES.SPYBUSDT.color} />
        <StatsRow items={nvdaStats} label="NVDA" labelColor={CRYPTO_PALETTES.NVDABUSDT.color} />
        <StatsRow items={antStats} label="ANTB" labelColor={CRYPTO_PALETTES.ANTBUSDT.color} />
        <EChart option={cmpOption} />
      </div>

      <SubHeader title="加密货币" note="币安 1 分钟 K 线" />
      <div className="grid-2">
        <SymCard
          title="BTC / USDT"
          price={btcRow.price}
          delta={btcRow.delta}
          color={btcRow.color}
          stats={btcStats}
          option={btcOption}
        />
        <SymCard
          title="ETH / USDT"
          price={ethRow.price}
          delta={ethRow.delta}
          color={ethRow.color}
          stats={ethStats}
          option={ethOption}
        />
      </div>

      <SubHeader
        title="US Stock"
        note="币安 1 分钟 K 线 · 代币化 ETF / 股票（QQQ / SPY / NVDA / ANTB）"
      />
      <div className="grid-2">
        <SymCard
          title="QQQ / USDT"
          price={qqqRow.price}
          delta={qqqRow.delta}
          color={qqqRow.color}
          stats={qqqStats}
          option={qqqOption}
        />
        <SymCard
          title="SPY / USDT"
          price={spyRow.price}
          delta={spyRow.delta}
          color={spyRow.color}
          stats={spyStats}
          option={spyOption}
        />
        <SymCard
          title="NVDA / USDT"
          price={nvdaRow.price}
          delta={nvdaRow.delta}
          color={nvdaRow.color}
          stats={nvdaStats}
          option={nvdaOption}
        />
        <SymCard
          title="ANTB / USDT"
          price={antRow.price}
          delta={antRow.delta}
          color={antRow.color}
          stats={antStats}
          option={antOption}
        />
      </div>

      <ErrorBar error={error === "" ? null : error} />
      <footer>
        每 5 秒自动刷新 · 悬停统计指标查看计算方法 · 数据来自本地采集记录（币安 / 行情轮询）
      </footer>
    </main>
  );
}
