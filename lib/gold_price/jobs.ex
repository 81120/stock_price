defmodule GoldPrice.Jobs do
  @moduledoc """
  Scheduled business actions invoked by `GoldPrice.Scheduler`.
  """

  require Logger

  alias GoldPrice.{Fetcher, Premium, Store}

  @xaut_symbol "XAUTUSDT"
  @ival "1m"

  def fetch_spot do
    code = Application.fetch_env!(:gold_price, :spot_code)

    case Fetcher.fetch_quote(code) do
      {:ok, quote} ->
        Store.insert_quote(quote, System.system_time(:millisecond))

      {:error, reason} ->
        Logger.warning("fetch failed: #{inspect(reason)}")
        :ok
    end
  end

  def record_premium do
    with {:ok, xaut} when not is_nil(xaut) <-
           Store.latest_kline_close(@xaut_symbol, @ival),
         {:ok, spot} when not is_nil(spot) <- Store.latest_spot_price() do
      Store.insert_premium(
        build_premium(xaut, spot, System.system_time(:millisecond))
      )
    else
      _ -> :ok
    end
  end

  def build_premium(xaut, spot, t) do
    premium = xaut - spot
    premium_pct = if spot == 0.0, do: 0.0, else: premium / spot * 100.0

    %Premium{
      t: t,
      xaut: xaut,
      spot: spot,
      premium: premium,
      premium_pct: premium_pct
    }
  end
end
