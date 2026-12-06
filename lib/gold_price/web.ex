defmodule GoldPrice.Web do
  @moduledoc """
  HTTP dashboard + JSON API served by Bandit.
  """

  use Plug.Router
  alias GoldPrice.Store

  @default_points 600
  @max_points 2000

  plug(:match)
  plug(:dispatch)

  get "/" do
    conn
    |> put_resp_content_type("text/html; charset=utf-8")
    |> send_resp(200, dashboard_html())
  end

  get "/api/quotes" do
    code = Application.get_env(:gold_price, :spot_code)
    points = parse_points(conn)
    since = parse_since(conn)

    case Store.recent_quotes(code, points, since) do
      {:ok, samples} ->
        json(conn, %{quotes: Enum.map(samples, &quote_json/1)})

      {:error, _reason} ->
        send_resp(conn, 500, "store error")
    end
  end

  get "/api/klines" do
    symbols = Application.fetch_env!(:gold_price, :kline_symbols)
    ival = Application.get_env(:gold_price, :kline_ival, "1m")
    points = parse_points(conn)
    since = parse_since(conn)
    default_symbol = List.first(symbols) || ""
    symbol = query_param(conn, "symbol") || default_symbol

    if symbol in symbols do
      case Store.klines(symbol, ival, points, since) do
        {:ok, klines} ->
          json(conn, %{klines: Enum.map(klines, &kline_json/1)})

        {:error, _reason} ->
          send_resp(conn, 500, "store error")
      end
    else
      send_resp(conn, 404, "unknown kline symbol: #{symbol}")
    end
  end

  get "/api/premium" do
    points = parse_points(conn)
    since = parse_since(conn)

    case Store.premiums(points, since) do
      {:ok, premiums} ->
        json(conn, %{premiums: Enum.map(premiums, &premium_json/1)})

      {:error, _reason} ->
        send_resp(conn, 500, "store error")
    end
  end

  match _ do
    send_resp(conn, 404, "not found")
  end

  defp dashboard_html do
    Application.app_dir(:gold_price, "priv/static/index.html")
    |> File.read!()
  end

  defp parse_points(conn) do
    case query_param(conn, "points") do
      nil ->
        @default_points

      value ->
        case Integer.parse(value) do
          {n, ""} when n > 0 -> min(n, @max_points)
          _ -> @default_points
        end
    end
  end

  defp parse_since(conn) do
    case query_param(conn, "since") do
      nil ->
        nil

      value ->
        case Integer.parse(value) do
          {n, ""} -> n
          _ -> nil
        end
    end
  end

  defp query_param(conn, key) do
    conn = Plug.Conn.fetch_query_params(conn)

    case conn.query_params[key] do
      value when is_binary(value) and value != "" -> value
      value when is_binary(value) -> nil
      nil -> nil
    end
  end

  defp quote_json(%{quote: q, fetched_at: fetched_at}) do
    %{
      showName: q.show_name,
      unit: q.unit,
      time: q.time,
      fetchedAt: fetched_at,
      open: q.open_today,
      close: q.close_yesterday,
      high: q.highest_today,
      low: q.lowest_today,
      price: q.current_price,
      delta: q.price_delta,
      deltaRatio: q.price_delta_ratio
    }
  end

  defp kline_json(k) do
    %{
      t: k.open_time,
      ct: k.close_time,
      o: k.o,
      h: k.h,
      l: k.l,
      c: k.c,
      v: k.base_volume,
      closed: k.closed
    }
  end

  defp premium_json(p) do
    %{
      t: p.t,
      xaut: p.xaut,
      spot: p.spot,
      premium: p.premium,
      premiumPct: p.premium_pct
    }
  end

  defp json(conn, data) do
    body = Jason.encode!(data)

    conn
    |> put_resp_content_type("application/json; charset=utf-8")
    |> send_resp(200, body)
  end
end
