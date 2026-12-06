defmodule GoldPrice.BinanceWS do
  @moduledoc """
  Streams combined 1-minute kline events from Binance over a single
  WebSocket, with REST catch-up (3-day backfill) on connect and
  REST fallback polling when the stream keeps failing.
  """

  use WebSockex
  require Logger

  alias GoldPrice.{Binance, Store}

  @fallback_after 5
  @rest_poll_ms 10_000
  @rest_poll_rounds 6
  @backoff_cap_ms 60_000

  def start_link(opts) do
    symbols =
      Keyword.get(opts, :symbols) ||
        Application.fetch_env!(:gold_price, :kline_symbols)

    ival = Application.get_env(:gold_price, :kline_ival, "1m")

    state = %{symbols: symbols, ival: ival, failures: 0}

    WebSockex.start_link(stream_url(symbols), __MODULE__, state,
      async: true,
      handle_initial_conn_failure: true,
      name: __MODULE__
    )
  end

  def child_spec(opts) do
    %{id: __MODULE__, start: {__MODULE__, :start_link, [opts]}}
  end

  def stream_url(symbols) do
    host =
      Application.get_env(
        :gold_price,
        :binance_ws_host,
        "data-stream.binance.vision"
      )

    streams =
      symbols
      |> Enum.map(&String.downcase(&1 <> "@kline_1m"))
      |> Enum.join("/")

    "wss://#{host}/stream?streams=#{streams}"
  end

  @impl true
  def handle_connect(_conn, state) do
    catch_up(state)
    {:ok, %{state | failures: 0}}
  end

  @impl true
  def handle_frame({:text, msg}, state) do
    case Jason.decode(msg) do
      {:ok, %{"data" => data}} ->
        case Binance.parse_ws_kline(data, state.ival) do
          %GoldPrice.Kline{} = kline ->
            Store.upsert_klines(
              [kline],
              System.system_time(:millisecond)
            )

          nil ->
            :ok
        end

      {:ok, _other} ->
        :ok

      {:error, _reason} ->
        Logger.warning("binance: undecodable ws message")
    end

    {:ok, state}
  end

  @impl true
  def handle_disconnect(_conn_map, state) do
    failures = state.failures + 1

    if failures >= @fallback_after do
      Logger.warning(
        "binance: stream failed #{@fallback_after} times, falling back to REST polling"
      )

      Enum.each(1..@rest_poll_rounds//1, fn _ ->
        Process.sleep(@rest_poll_ms)
        catch_up(state)
      end)

      {:reconnect, %{state | failures: 0}}
    else
      backoff = min(@backoff_cap_ms, trunc(:math.pow(2, failures - 1) * 1000))
      Process.sleep(backoff)
      {:reconnect, %{state | failures: failures}}
    end
  end

  defp catch_up(state) do
    now = System.system_time(:millisecond)
    ival = state.ival
    from = now - 3 * 24 * 60 * 60 * 1000

    Enum.each(state.symbols, fn symbol ->
      case Binance.backfill(symbol, ival, from, now) do
        {:ok, _count} ->
          :ok

        {:error, reason} ->
          Logger.warning(
            "binance: #{symbol} catch-up failed: #{inspect(reason)}"
          )
      end
    end)
  end
end
