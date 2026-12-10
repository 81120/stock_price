defmodule GoldPrice.StoreTest do
  use ExUnit.Case, async: false

  alias GoldPrice.{Kline, Premium, Quote, Store}

  setup do
    start_supervised!({Store, [db_path: nil]})
    :ok
  end

  test "quote roundtrip" do
    quote = %Quote{
      code: "JO_92233",
      show_name: "伦敦金",
      unit: "美元/盎司",
      time: 1_762_310_400_000,
      open_today: "2930.12",
      close_yesterday: "2925.5",
      highest_today: "2940.0",
      lowest_today: "2910.0",
      current_price: "2935.1",
      price_delta: "9.6",
      price_delta_ratio: "0.33"
    }

    :ok = Store.insert_quote(quote, 1000)
    :ok = Store.insert_quote(quote, 2000)

    {:ok, samples} = Store.recent_quotes("JO_92233", 10)
    assert length(samples) == 2
    assert Enum.at(samples, 0).fetched_at == 1000
    assert Enum.at(samples, 0).quote.current_price == "2935.1"

    {:ok, price} = Store.latest_spot_price()
    assert price == 2935.1

    {:ok, thinned} = Store.recent_quotes("JO_92233", 1)
    assert length(thinned) == 1
    assert hd(thinned).fetched_at == 2000
  end

  test "kline upsert and query" do
    kline = %Kline{
      symbol: "XAUTUSDT",
      ival: "1m",
      open_time: 60_000,
      close_time: 119_999,
      o: 2900.0,
      h: 2910.0,
      l: 2895.0,
      c: 2905.0,
      base_volume: 12.5,
      quote_volume: 36_300.0,
      trades: 100,
      taker_buy_base: 6.0,
      taker_buy_quote: 17_400.0,
      closed: true
    }

    :ok = Store.upsert_klines([kline], 5000)

    updated = %{kline | c: 2907.5, trades: 120, closed: false}
    :ok = Store.upsert_klines([updated], 6000)

    {:ok, klines} = Store.klines("XAUTUSDT", "1m", 10)
    assert length(klines) == 1
    assert hd(klines).c == 2907.5
    assert hd(klines).trades == 120
    assert hd(klines).closed == false

    {:ok, open_time} = Store.latest_kline_open_time("XAUTUSDT", "1m")
    assert open_time == 60_000

    {:ok, unclosed} = Store.oldest_unclosed_kline_open_time("XAUTUSDT", "1m")
    assert unclosed == 60_000

    {:ok, close} = Store.latest_kline_close("XAUTUSDT", "1m")
    assert close == 2907.5
  end

  test "kline thinning" do
    klines =
      for i <- 0..9 do
        %Kline{
          symbol: "BTCUSDT",
          ival: "1m",
          open_time: i * 60_000,
          close_time: i * 60_000 + 59_999,
          o: i * 1.0,
          h: i * 1.0 + 5.0,
          l: i * 1.0 - 5.0,
          c: i * 1.0 + 1.0,
          base_volume: 1.0,
          quote_volume: 2.0,
          trades: 3,
          taker_buy_base: 0.5,
          taker_buy_quote: 1.0,
          closed: true
        }
      end

    :ok = Store.upsert_klines(klines, 7000)

    {:ok, thinned} = Store.klines("BTCUSDT", "1m", 3)
    assert length(thinned) == 3
    total = Enum.sum(Enum.map(thinned, & &1.trades))
    assert total == 30

    assert Enum.map(thinned, & &1.open_time) ==
             Enum.sort(Enum.map(thinned, & &1.open_time))
  end

  test "premium roundtrip" do
    premium = %Premium{
      t: 1000,
      xaut: 2935.1,
      spot: 2930.0,
      premium: 5.1,
      premium_pct: 0.17
    }

    :ok = Store.insert_premium(premium)
    :ok = Store.insert_premium(%{premium | t: 2000, premium_pct: 0.18})
    :ok = Store.insert_premium(%{premium | t: 3000, premium_pct: 0.19})

    {:ok, premiums} = Store.premiums(10)
    assert length(premiums) == 3
    assert hd(premiums).t == 1000
    assert List.last(premiums).t == 3000
    assert List.last(premiums).premium_pct == 0.19
    assert hd(premiums).premium_pct == 0.17

    {:ok, thinned} = Store.premiums(1)
    assert length(thinned) == 1
    assert hd(thinned).t == 3000
    assert hd(thinned).premium_pct == 0.19
  end
end
