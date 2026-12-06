defmodule GoldPrice.Store do
  @moduledoc """
  DuckDB persistence for quotes, Binance klines, and premium snapshots.

  All queries run through a single GenServer that owns the DuckDB
  database and connection.
  """

  use GenServer

  alias GoldPrice.{Kline, Premium, Quote}

  @name __MODULE__

  @schema_statements [
    """
    CREATE SEQUENCE IF NOT EXISTS gold_quotes_id_seq
    """,
    """
    CREATE TABLE IF NOT EXISTS gold_quotes (
      id                BIGINT  PRIMARY KEY DEFAULT nextval('gold_quotes_id_seq'),
      code              VARCHAR NOT NULL,
      show_name         VARCHAR NOT NULL,
      unit              VARCHAR NOT NULL,
      quote_time        BIGINT  NOT NULL,
      fetched_at        BIGINT  NOT NULL,
      open_today        VARCHAR,
      close_yesterday   VARCHAR,
      highest_today     VARCHAR,
      lowest_today      VARCHAR,
      current_price     VARCHAR,
      price_delta       VARCHAR,
      price_delta_ratio VARCHAR
    )
    """,
    """
    CREATE INDEX IF NOT EXISTS idx_gold_quotes_quote_time
      ON gold_quotes (quote_time)
    """,
    """
    CREATE INDEX IF NOT EXISTS idx_gold_quotes_code_fetched
      ON gold_quotes (code, fetched_at)
    """,
    """
    CREATE TABLE IF NOT EXISTS binance_klines (
      symbol          VARCHAR NOT NULL,
      ival            VARCHAR NOT NULL,
      open_time       BIGINT  NOT NULL,
      close_time      BIGINT  NOT NULL,
      o               DOUBLE  NOT NULL,
      h               DOUBLE  NOT NULL,
      l               DOUBLE  NOT NULL,
      c               DOUBLE  NOT NULL,
      base_volume     DOUBLE  NOT NULL,
      quote_volume    DOUBLE  NOT NULL,
      trades          BIGINT  NOT NULL,
      taker_buy_base  DOUBLE  NOT NULL,
      taker_buy_quote DOUBLE  NOT NULL,
      closed          BOOLEAN NOT NULL,
      updated_at      BIGINT  NOT NULL,
      PRIMARY KEY (symbol, ival, open_time)
    )
    """,
    """
    CREATE TABLE IF NOT EXISTS premium_snapshots (
      t           BIGINT PRIMARY KEY,
      xaut        DOUBLE NOT NULL,
      spot        DOUBLE NOT NULL,
      premium     DOUBLE NOT NULL,
      premium_pct DOUBLE NOT NULL
    )
    """
  ]

  @insert_quote_sql """
  INSERT INTO gold_quotes
    (code, show_name, unit, quote_time, fetched_at,
     open_today, close_yesterday, highest_today, lowest_today,
     current_price, price_delta, price_delta_ratio)
  VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
  """

  @recent_bounds_sql """
  SELECT COUNT(*), MIN(fetched_at), MAX(fetched_at)
  FROM gold_quotes WHERE code = $1 AND fetched_at >= $2
  """

  @recent_raw_sql """
  SELECT code, show_name, unit, quote_time, fetched_at,
         open_today, close_yesterday, highest_today, lowest_today,
         current_price, price_delta, price_delta_ratio
  FROM gold_quotes WHERE code = $1 AND fetched_at >= $2
  ORDER BY id DESC LIMIT $3
  """

  @recent_thinned_sql """
  SELECT code, show_name, unit, quote_time, fetched_at,
         open_today, close_yesterday, highest_today, lowest_today,
         current_price, price_delta, price_delta_ratio
  FROM gold_quotes WHERE code = $1 AND fetched_at >= $2
  QUALIFY fetched_at = MAX(fetched_at)
    OVER (PARTITION BY (fetched_at - CAST($3 AS BIGINT)) // CAST($4 AS BIGINT))
  ORDER BY fetched_at DESC
  """

  @upsert_kline_sql """
  INSERT INTO binance_klines
    (symbol, ival, open_time, close_time, o, h, l, c,
     base_volume, quote_volume, trades, taker_buy_base, taker_buy_quote,
     closed, updated_at)
  VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15)
  ON CONFLICT (symbol, ival, open_time) DO UPDATE SET
    close_time = excluded.close_time,
    o = excluded.o, h = excluded.h, l = excluded.l, c = excluded.c,
    base_volume = excluded.base_volume, quote_volume = excluded.quote_volume,
    trades = excluded.trades,
    taker_buy_base = excluded.taker_buy_base,
    taker_buy_quote = excluded.taker_buy_quote,
    closed = excluded.closed, updated_at = excluded.updated_at
  """

  @klines_bounds_sql """
  SELECT COUNT(*), MIN(open_time), MAX(open_time)
  FROM binance_klines WHERE symbol = $1 AND ival = $2 AND open_time >= $3
  """

  @klines_raw_sql """
  SELECT symbol, ival, open_time, close_time, o, h, l, c,
         base_volume, quote_volume, trades, taker_buy_base, taker_buy_quote,
         closed
  FROM binance_klines WHERE symbol = $1 AND ival = $2 AND open_time >= $3
  ORDER BY open_time LIMIT $4
  """

  @klines_thinned_sql """
  SELECT $1 AS symbol, $2 AS ival,
         arg_min(open_time, open_time) AS open_time,
         arg_max(close_time, open_time) AS close_time,
         arg_min(o, open_time) AS o,
         MAX(h) AS h,
         MIN(l) AS l,
         arg_max(c, open_time) AS c,
         SUM(base_volume) AS base_volume,
         SUM(quote_volume) AS quote_volume,
         CAST(SUM(trades) AS BIGINT) AS trades,
         SUM(taker_buy_base) AS taker_buy_base,
         SUM(taker_buy_quote) AS taker_buy_quote,
         arg_max(closed, open_time) AS closed
  FROM binance_klines
  WHERE symbol = $1 AND ival = $2 AND open_time >= $3
  GROUP BY (open_time - CAST($4 AS BIGINT)) // CAST($5 AS BIGINT)
  ORDER BY open_time
  """

  @latest_kline_open_time_sql """
  SELECT MAX(open_time) FROM binance_klines WHERE symbol = $1 AND ival = $2
  """

  @oldest_unclosed_sql """
  SELECT MIN(open_time) FROM binance_klines
  WHERE symbol = $1 AND ival = $2 AND closed = FALSE
  """

  @latest_kline_close_sql """
  SELECT c FROM binance_klines
  WHERE symbol = $1 AND ival = $2
  ORDER BY open_time DESC LIMIT 1
  """

  @insert_premium_sql """
  INSERT INTO premium_snapshots (t, xaut, spot, premium, premium_pct)
  VALUES ($1, $2, $3, $4, $5)
  ON CONFLICT (t) DO UPDATE SET
    xaut = excluded.xaut, spot = excluded.spot,
    premium = excluded.premium, premium_pct = excluded.premium_pct
  """

  @premiums_bounds_sql """
  SELECT COUNT(*), MIN(t), MAX(t) FROM premium_snapshots WHERE t >= $1
  """

  @premiums_raw_sql """
  SELECT t, xaut, spot, premium, premium_pct
  FROM premium_snapshots WHERE t >= $1
  ORDER BY t DESC LIMIT $2
  """

  @premiums_thinned_sql """
  SELECT t, xaut, spot, premium, premium_pct
  FROM premium_snapshots WHERE t >= $1
  QUALIFY t = MAX(t) OVER (PARTITION BY (t - CAST($2 AS BIGINT)) // CAST($3 AS BIGINT))
  ORDER BY t DESC
  """

  @latest_spot_price_sql """
  SELECT current_price FROM gold_quotes ORDER BY id DESC LIMIT 1
  """

  # Client API

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts,
      name: Keyword.get(opts, :name, @name)
    )
  end

  def insert_quote(%Quote{} = quote, fetched_at) do
    GenServer.call(@name, {:insert_quote, quote, fetched_at})
  end

  def recent_quotes(code, points, since \\ nil) do
    GenServer.call(@name, {:recent_quotes, code, points, since})
  end

  def upsert_klines(klines, now_ms) do
    GenServer.call(@name, {:upsert_klines, klines, now_ms}, :infinity)
  end

  def klines(symbol, ival, points, since \\ nil) do
    GenServer.call(@name, {:klines, symbol, ival, points, since})
  end

  def latest_kline_open_time(symbol, ival) do
    GenServer.call(@name, {:latest_kline_open_time, symbol, ival})
  end

  def oldest_unclosed_kline_open_time(symbol, ival) do
    GenServer.call(@name, {:oldest_unclosed_kline_open_time, symbol, ival})
  end

  def latest_kline_close(symbol, ival) do
    GenServer.call(@name, {:latest_kline_close, symbol, ival})
  end

  def insert_premium(%Premium{} = premium) do
    GenServer.call(@name, {:insert_premium, premium})
  end

  def premiums(points, since \\ nil) do
    GenServer.call(@name, {:premiums, points, since})
  end

  def latest_spot_price do
    GenServer.call(@name, :latest_spot_price)
  end

  # Server

  @impl true
  def init(opts) do
    path = Keyword.get(opts, :db_path)

    with {:ok, db} <- open_db(path),
         {:ok, conn} <- Duckdbex.connection(db),
         :ok <- run_schema(conn),
         {:ok, insert_quote} <-
           Duckdbex.prepare_statement(conn, @insert_quote_sql),
         {:ok, upsert_kline} <-
           Duckdbex.prepare_statement(conn, @upsert_kline_sql),
         {:ok, insert_premium} <-
           Duckdbex.prepare_statement(conn, @insert_premium_sql) do
      state = %{
        db: db,
        conn: conn,
        insert_quote: insert_quote,
        upsert_kline: upsert_kline,
        insert_premium: insert_premium
      }

      {:ok, state}
    else
      {:error, reason} -> {:stop, reason}
    end
  end

  defp open_db(nil), do: Duckdbex.open()
  defp open_db(path), do: Duckdbex.open(path)

  defp run_schema(conn) do
    Enum.reduce_while(@schema_statements, :ok, fn sql, :ok ->
      case Duckdbex.query(conn, sql) do
        {:ok, _result} -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  @impl true
  def handle_call({:insert_quote, %Quote{} = quote, fetched_at}, _from, state) do
    params = [
      quote.code,
      quote.show_name,
      quote.unit,
      quote.time,
      fetched_at,
      quote.open_today,
      quote.close_yesterday,
      quote.highest_today,
      quote.lowest_today,
      quote.current_price,
      quote.price_delta,
      quote.price_delta_ratio
    ]

    reply(exec_prepared(state.insert_quote, params), state)
  end

  def handle_call({:recent_quotes, code, points, since}, _from, state) do
    points = max(1, points)
    since = since || 0

    with {:ok, [[count, min_t, max_t]]} <-
           query(state.conn, @recent_bounds_sql, [code, since]) do
      {sql, params} =
        if count <= points do
          {@recent_raw_sql, [code, since, points]}
        else
          bucket = bucket_ms(min_t, max_t, points)
          {@recent_thinned_sql, [code, since, min_t, bucket]}
        end

      case query(state.conn, sql, params) do
        {:ok, rows} -> {:reply, {:ok, Enum.map(rows, &row_to_sample/1)}, state}
        {:error, reason} -> {:reply, {:error, reason}, state}
      end
    else
      {:error, reason} -> {:reply, {:error, reason}, state}
    end
  end

  def handle_call({:upsert_klines, klines, now_ms}, _from, state) do
    result =
      with :ok <- exec(state.conn, "BEGIN") do
        Enum.reduce_while(klines, :ok, fn kline, :ok ->
          params = [
            kline.symbol,
            kline.ival,
            kline.open_time,
            kline.close_time,
            kline.o,
            kline.h,
            kline.l,
            kline.c,
            kline.base_volume,
            kline.quote_volume,
            kline.trades,
            kline.taker_buy_base,
            kline.taker_buy_quote,
            kline.closed,
            now_ms
          ]

          case exec_prepared(state.upsert_kline, params) do
            :ok -> {:cont, :ok}
            {:error, reason} -> {:halt, {:error, reason}}
          end
        end)
        |> case do
          :ok ->
            exec(state.conn, "COMMIT")

          {:error, reason} ->
            exec(state.conn, "ROLLBACK")
            {:error, reason}
        end
      end

    reply(result, state)
  end

  def handle_call({:klines, symbol, ival, points, since}, _from, state) do
    points = max(1, points)
    since = since || 0

    with {:ok, [[count, min_t, max_t]]} <-
           query(state.conn, @klines_bounds_sql, [symbol, ival, since]) do
      {sql, params} =
        if count <= points do
          {@klines_raw_sql, [symbol, ival, since, points]}
        else
          bucket = bucket_ms(min_t, max_t, points)
          {@klines_thinned_sql, [symbol, ival, since, min_t, bucket]}
        end

      case query(state.conn, sql, params) do
        {:ok, rows} -> {:reply, {:ok, Enum.map(rows, &row_to_kline/1)}, state}
        {:error, reason} -> {:reply, {:error, reason}, state}
      end
    else
      {:error, reason} -> {:reply, {:error, reason}, state}
    end
  end

  def handle_call({:latest_kline_open_time, symbol, ival}, _from, state) do
    reply(scalar(state, @latest_kline_open_time_sql, [symbol, ival]), state)
  end

  def handle_call(
        {:oldest_unclosed_kline_open_time, symbol, ival},
        _from,
        state
      ) do
    reply(scalar(state, @oldest_unclosed_sql, [symbol, ival]), state)
  end

  def handle_call({:latest_kline_close, symbol, ival}, _from, state) do
    case query(state.conn, @latest_kline_close_sql, [symbol, ival]) do
      {:ok, [[close]]} -> {:reply, {:ok, close}, state}
      {:ok, []} -> {:reply, {:ok, nil}, state}
      {:error, reason} -> {:reply, {:error, reason}, state}
    end
  end

  def handle_call({:insert_premium, %Premium{} = p}, _from, state) do
    reply(
      exec_prepared(state.insert_premium, [
        p.t,
        p.xaut,
        p.spot,
        p.premium,
        p.premium_pct
      ]),
      state
    )
  end

  def handle_call({:premiums, points, since}, _from, state) do
    points = max(1, points)
    since = since || 0

    with {:ok, [[count, min_t, max_t]]} <-
           query(state.conn, @premiums_bounds_sql, [since]) do
      {sql, params} =
        if count <= points do
          {@premiums_raw_sql, [since, points]}
        else
          bucket = bucket_ms(min_t, max_t, points)
          {@premiums_thinned_sql, [since, min_t, bucket]}
        end

      case query(state.conn, sql, params) do
        {:ok, rows} -> {:reply, {:ok, Enum.map(rows, &row_to_premium/1)}, state}
        {:error, reason} -> {:reply, {:error, reason}, state}
      end
    else
      {:error, reason} -> {:reply, {:error, reason}, state}
    end
  end

  def handle_call(:latest_spot_price, _from, state) do
    case query(state.conn, @latest_spot_price_sql, []) do
      {:ok, [[price]]} when is_binary(price) ->
        case Float.parse(price) do
          {value, _rest} -> {:reply, {:ok, value}, state}
          :error -> {:reply, {:ok, nil}, state}
        end

      {:ok, [[price]]} when is_integer(price) or is_float(price) ->
        {:reply, {:ok, price * 1.0}, state}

      {:ok, []} ->
        {:reply, {:ok, nil}, state}

      {:error, reason} ->
        {:reply, {:error, reason}, state}
    end
  end

  # Helpers

  defp query(conn, sql, params) do
    case Duckdbex.query(conn, sql, params) do
      {:ok, result} -> {:ok, Duckdbex.fetch_all(result)}
      {:error, reason} -> {:error, reason}
    end
  end

  defp exec(conn, sql) do
    case Duckdbex.query(conn, sql) do
      {:ok, _result} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp exec_prepared(statement, params) do
    case Duckdbex.execute_statement(statement, params) do
      {:ok, result} ->
        Duckdbex.fetch_all(result)
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp scalar(state, sql, params) do
    case query(state.conn, sql, params) do
      {:ok, [[value]]} -> {:ok, value}
      {:ok, []} -> {:ok, nil}
      {:ok, _} -> {:ok, nil}
      {:error, reason} -> {:error, reason}
    end
  end

  defp reply(:ok, state), do: {:reply, :ok, state}
  defp reply({:ok, value}, state), do: {:reply, {:ok, value}, state}
  defp reply({:error, reason}, state), do: {:reply, {:error, reason}, state}

  defp bucket_ms(min_t, max_t, points) do
    span = max(1, max_t - min_t + 1)
    max(1, div(span + points - 1, points))
  end

  defp row_to_sample([
         code,
         show_name,
         unit,
         quote_time,
         fetched_at,
         open_today,
         close_yesterday,
         highest_today,
         lowest_today,
         current_price,
         price_delta,
         price_delta_ratio
       ]) do
    quote = %Quote{
      code: code,
      show_name: show_name,
      unit: unit,
      time: quote_time,
      open_today: open_today,
      close_yesterday: close_yesterday,
      highest_today: highest_today,
      lowest_today: lowest_today,
      current_price: current_price,
      price_delta: price_delta,
      price_delta_ratio: price_delta_ratio
    }

    %{quote: quote, fetched_at: fetched_at}
  end

  defp row_to_kline([
         symbol,
         ival,
         open_time,
         close_time,
         o,
         h,
         l,
         c,
         base_volume,
         quote_volume,
         trades,
         taker_buy_base,
         taker_buy_quote,
         closed
       ]) do
    %Kline{
      symbol: symbol,
      ival: ival,
      open_time: open_time,
      close_time: close_time,
      o: o,
      h: h,
      l: l,
      c: c,
      base_volume: base_volume,
      quote_volume: quote_volume,
      trades: trades,
      taker_buy_base: taker_buy_base,
      taker_buy_quote: taker_buy_quote,
      closed: closed
    }
  end

  defp row_to_premium([t, xaut, spot, premium, premium_pct]) do
    %Premium{
      t: t,
      xaut: xaut,
      spot: spot,
      premium: premium,
      premium_pct: premium_pct
    }
  end
end
