defmodule GoldPrice.Binance do
  @moduledoc """
  Binance REST klines: fetching, parsing, and 3-day backfill.
  """

  alias GoldPrice.{Kline, Store}

  @page_limit 1000
  @backfill_ms 3 * 24 * 60 * 60 * 1000

  def fetch_klines(symbol, ival, start_time, end_time, now_ms) do
    host =
      Application.get_env(
        :gold_price,
        :binance_rest_host,
        "data-api.binance.vision"
      )

    case Req.get("https://#{host}/api/v3/klines",
           params: [
             symbol: symbol,
             interval: ival,
             startTime: start_time,
             endTime: end_time,
             limit: @page_limit
           ]
         ) do
      {:ok, %Req.Response{status: 200, body: rows}} when is_list(rows) ->
        {:ok, Enum.map(rows, &parse_kline(&1, symbol, ival, now_ms))}

      {:ok, %Req.Response{status: status}} ->
        {:error, {:http, status, symbol}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  def parse_kline(
        [
          open_time,
          o,
          h,
          l,
          c,
          base_volume,
          close_time,
          quote_volume,
          trades,
          taker_buy_base,
          taker_buy_quote,
          _ignore
        ],
        symbol,
        ival,
        now_ms
      ) do
    %Kline{
      symbol: symbol,
      ival: ival,
      open_time: int_of_num(open_time),
      close_time: int_of_num(close_time),
      o: num(o),
      h: num(h),
      l: num(l),
      c: num(c),
      base_volume: num(base_volume),
      quote_volume: num(quote_volume),
      trades: int_of_num(trades),
      taker_buy_base: num(taker_buy_base),
      taker_buy_quote: num(taker_buy_quote),
      closed: int_of_num(close_time) < now_ms
    }
  end

  def parse_ws_kline(data, ival) when is_map(data) do
    with "kline" <- data["e"],
         k when is_map(k) <- data["k"],
         ^ival <- k["i"] do
      symbol = data["s"]

      %Kline{
        symbol: symbol,
        ival: ival,
        open_time: int_of_num(k["t"]),
        close_time: int_of_num(k["T"]),
        o: num(k["o"]),
        h: num(k["h"]),
        l: num(k["l"]),
        c: num(k["c"]),
        base_volume: num(k["v"]),
        quote_volume: num(k["q"]),
        trades: int_of_num(k["n"]),
        taker_buy_base: num(k["V"]),
        taker_buy_quote: num(k["Q"]),
        closed: k["x"] == true
      }
    else
      _ -> nil
    end
  end

  def backfill(symbol, ival, from, now_ms) do
    from = max(from, now_ms - @backfill_ms)
    loop(symbol, ival, from, now_ms, 0)
  end

  defp loop(symbol, ival, start, now_ms, acc) do
    start =
      case Store.oldest_unclosed_kline_open_time(symbol, ival) do
        {:ok, oldest} when not is_nil(oldest) ->
          max(start, oldest)

        _ ->
          case Store.latest_kline_open_time(symbol, ival) do
            {:ok, latest} when not is_nil(latest) -> max(start, latest)
            _ -> start
          end
      end

    if start > now_ms do
      {:ok, acc}
    else
      case fetch_klines(symbol, ival, start, now_ms, now_ms) do
        {:ok, []} ->
          {:ok, acc}

        {:ok, page} ->
          page = Enum.filter(page, &(&1.open_time >= start))

          case page do
            [] ->
              {:ok, acc}

            klines ->
              last = List.last(klines)
              :ok = Store.upsert_klines(klines, now_ms)

              if length(klines) < @page_limit do
                {:ok, acc + length(klines)}
              else
                loop(
                  symbol,
                  ival,
                  last.open_time + 60_000,
                  now_ms,
                  acc + length(klines)
                )
              end
          end

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  defp num(value) when is_integer(value), do: value * 1.0
  defp num(value) when is_float(value), do: value

  defp num(value) when is_binary(value) do
    case Float.parse(value) do
      {f, _rest} -> f
      :error -> raise ArgumentError, "binance: not a number: #{inspect(value)}"
    end
  end

  defp int_of_num(value) when is_integer(value), do: value
  defp int_of_num(value) when is_float(value), do: trunc(value)

  defp int_of_num(value) when is_binary(value) do
    case Integer.parse(value) do
      {i, _rest} -> i
      :error -> raise ArgumentError, "binance: not a number: #{inspect(value)}"
    end
  end
end
