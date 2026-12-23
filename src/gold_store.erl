-module(gold_store).
-moduledoc "SQLite persistence for quotes, Binance klines, and premium snapshots.".

-behaviour(gen_server).

-import_record(gold_types, [quote, kline, premium, quote_sample]).

-export([
    start_link/0,
    start_link/1,
    child_spec/1,
    insert_quote/2,
    recent_quotes/3,
    upsert_klines/2,
    klines/4,
    latest_kline_open_time/2,
    oldest_unclosed_kline_open_time/2,
    latest_kline_close/2,
    insert_premium/1,
    premiums/2,
    latest_spot_price/0,
    schema_statements/0
]).

-export([init/1, handle_call/3, handle_cast/2]).

-define(NAME, ?MODULE).

-record #state{
    db,
    insert_quote,
    upsert_kline,
    insert_premium
}.

-type state() :: #state{}.

-define(SCHEMA_STATEMENTS, [
    <<
        "CREATE TABLE IF NOT EXISTS gold_quotes ("
        "  id                INTEGER PRIMARY KEY AUTOINCREMENT,"
        "  code              TEXT NOT NULL,"
        "  show_name         TEXT NOT NULL,"
        "  unit              TEXT NOT NULL,"
        "  quote_time        INTEGER NOT NULL,"
        "  fetched_at        INTEGER NOT NULL,"
        "  open_today        TEXT,"
        "  close_yesterday   TEXT,"
        "  highest_today     TEXT,"
        "  lowest_today      TEXT,"
        "  current_price     TEXT,"
        "  price_delta       TEXT,"
        "  price_delta_ratio TEXT"
        ")"
    >>,
    <<
        "CREATE INDEX IF NOT EXISTS idx_gold_quotes_quote_time"
        "  ON gold_quotes (quote_time)"
    >>,
    <<
        "CREATE INDEX IF NOT EXISTS idx_gold_quotes_code_fetched"
        "  ON gold_quotes (code, fetched_at)"
    >>,
    <<
        "CREATE TABLE IF NOT EXISTS binance_klines ("
        "  symbol          TEXT NOT NULL,"
        "  ival            TEXT NOT NULL,"
        "  open_time       INTEGER NOT NULL,"
        "  close_time      INTEGER NOT NULL,"
        "  o               REAL NOT NULL,"
        "  h               REAL NOT NULL,"
        "  l               REAL NOT NULL,"
        "  c               REAL NOT NULL,"
        "  base_volume     REAL NOT NULL,"
        "  quote_volume    REAL NOT NULL,"
        "  trades          INTEGER NOT NULL,"
        "  taker_buy_base  REAL NOT NULL,"
        "  taker_buy_quote REAL NOT NULL,"
        "  closed          INTEGER NOT NULL,"
        "  updated_at      INTEGER NOT NULL,"
        "  PRIMARY KEY (symbol, ival, open_time)"
        ")"
    >>,
    <<
        "CREATE TABLE IF NOT EXISTS premium_snapshots ("
        "  t           INTEGER PRIMARY KEY,"
        "  xaut        REAL NOT NULL,"
        "  spot        REAL NOT NULL,"
        "  premium     REAL NOT NULL,"
        "  premium_pct REAL NOT NULL"
        ")"
    >>
]).

-define(INSERT_QUOTE_SQL, <<
    "INSERT INTO gold_quotes "
    "(code, show_name, unit, quote_time, fetched_at, "
    "open_today, close_yesterday, highest_today, lowest_today, "
    "current_price, price_delta, price_delta_ratio) "
    "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)"
>>).

-define(RECENT_BOUNDS_SQL, <<
    "SELECT COUNT(*), MIN(fetched_at), MAX(fetched_at) "
    "FROM gold_quotes WHERE code = ? AND fetched_at >= ?"
>>).

-define(RECENT_RAW_SQL, <<
    "SELECT code, show_name, unit, quote_time, fetched_at, "
    "open_today, close_yesterday, highest_today, lowest_today, "
    "current_price, price_delta, price_delta_ratio "
    "FROM gold_quotes WHERE code = ? AND fetched_at >= ? "
    "ORDER BY id LIMIT ?"
>>).

-define(RECENT_THINNED_SQL, <<
    "SELECT code, show_name, unit, quote_time, fetched_at, "
    "open_today, close_yesterday, highest_today, lowest_today, "
    "current_price, price_delta, price_delta_ratio "
    "FROM (SELECT *, ROW_NUMBER() OVER ("
    "PARTITION BY (fetched_at - ?) / ? "
    "ORDER BY fetched_at DESC, id DESC) AS rn "
    "FROM gold_quotes WHERE code = ? AND fetched_at >= ?) "
    "WHERE rn = 1 ORDER BY fetched_at"
>>).

-define(UPSERT_KLINE_SQL, <<
    "INSERT INTO binance_klines "
    "(symbol, ival, open_time, close_time, o, h, l, c, "
    "base_volume, quote_volume, trades, taker_buy_base, taker_buy_quote, "
    "closed, updated_at) "
    "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) "
    "ON CONFLICT (symbol, ival, open_time) DO UPDATE SET "
    "close_time = excluded.close_time, "
    "o = excluded.o, h = excluded.h, l = excluded.l, c = excluded.c, "
    "base_volume = excluded.base_volume, quote_volume = excluded.quote_volume, "
    "trades = excluded.trades, "
    "taker_buy_base = excluded.taker_buy_base, "
    "taker_buy_quote = excluded.taker_buy_quote, "
    "closed = excluded.closed, updated_at = excluded.updated_at"
>>).

-define(KLINES_BOUNDS_SQL, <<
    "SELECT COUNT(*), MIN(open_time), MAX(open_time) "
    "FROM binance_klines WHERE symbol = ? AND ival = ? AND open_time >= ?"
>>).

-define(KLINES_RAW_SQL, <<
    "SELECT symbol, ival, open_time, close_time, o, h, l, c, "
    "base_volume, quote_volume, trades, taker_buy_base, taker_buy_quote, "
    "closed "
    "FROM binance_klines WHERE symbol = ? AND ival = ? AND open_time >= ? "
    "ORDER BY open_time LIMIT ?"
>>).

-define(KLINES_THINNED_SQL, <<
    "SELECT symbol, ival, open_time, close_time, o, h, l, c, "
    "base_volume, quote_volume, trades, taker_buy_base, taker_buy_quote, "
    "closed "
    "FROM (SELECT symbol, ival, "
    "FIRST_VALUE(open_time) OVER w AS open_time, "
    "LAST_VALUE(close_time) OVER w AS close_time, "
    "FIRST_VALUE(o) OVER w AS o, "
    "MAX(h) OVER w AS h, "
    "MIN(l) OVER w AS l, "
    "LAST_VALUE(c) OVER w AS c, "
    "SUM(base_volume) OVER w AS base_volume, "
    "SUM(quote_volume) OVER w AS quote_volume, "
    "SUM(trades) OVER w AS trades, "
    "SUM(taker_buy_base) OVER w AS taker_buy_base, "
    "SUM(taker_buy_quote) OVER w AS taker_buy_quote, "
    "LAST_VALUE(closed) OVER w AS closed, "
    "ROW_NUMBER() OVER w AS rn "
    "FROM binance_klines "
    "WHERE symbol = ? AND ival = ? AND open_time >= ? "
    "WINDOW w AS (PARTITION BY (open_time - ?) / ? "
    "ORDER BY open_time ROWS BETWEEN UNBOUNDED PRECEDING "
    "AND UNBOUNDED FOLLOWING)) "
    "WHERE rn = 1 ORDER BY open_time"
>>).

-define(LATEST_KLINE_OPEN_TIME_SQL, <<
    "SELECT MAX(open_time) FROM binance_klines "
    "WHERE symbol = ? AND ival = ?"
>>).

-define(OLDEST_UNCLOSED_SQL, <<
    "SELECT MIN(open_time) FROM binance_klines "
    "WHERE symbol = ? AND ival = ? AND closed = 0"
>>).

-define(LATEST_KLINE_CLOSE_SQL, <<
    "SELECT c FROM binance_klines "
    "WHERE symbol = ? AND ival = ? "
    "ORDER BY open_time DESC LIMIT 1"
>>).

-define(INSERT_PREMIUM_SQL, <<
    "INSERT INTO premium_snapshots (t, xaut, spot, premium, premium_pct) "
    "VALUES (?, ?, ?, ?, ?) "
    "ON CONFLICT (t) DO UPDATE SET "
    "xaut = excluded.xaut, spot = excluded.spot, "
    "premium = excluded.premium, premium_pct = excluded.premium_pct"
>>).

-define(PREMIUMS_BOUNDS_SQL, <<
    "SELECT COUNT(*), MIN(t), MAX(t) FROM premium_snapshots WHERE t >= ?"
>>).

-define(PREMIUMS_RAW_SQL, <<
    "SELECT t, xaut, spot, premium, premium_pct "
    "FROM premium_snapshots WHERE t >= ? "
    "ORDER BY t LIMIT ?"
>>).

-define(PREMIUMS_THINNED_SQL, <<
    "SELECT t, xaut, spot, premium, premium_pct "
    "FROM (SELECT t, xaut, spot, premium, premium_pct, "
    "ROW_NUMBER() OVER (PARTITION BY (t - ?) / ? ORDER BY t DESC) AS rn "
    "FROM premium_snapshots WHERE t >= ?) "
    "WHERE rn = 1 ORDER BY t"
>>).

-define(LATEST_SPOT_PRICE_SQL, <<
    "SELECT current_price FROM gold_quotes ORDER BY id DESC LIMIT 1"
>>).

-spec start_link() -> {ok, pid()} | ignore | {error, term()}.
start_link() ->
    start_link([]).

-spec start_link(list()) -> {ok, pid()} | ignore | {error, term()}.
start_link(Opts) ->
    gen_server:start_link({local, ?NAME}, ?MODULE, Opts, []).

-spec child_spec(list()) -> supervisor:child_spec().
child_spec(Opts) ->
    #{
        id => ?MODULE,
        start => {?MODULE, start_link, [Opts]},
        restart => permanent,
        type => worker
    }.

-spec insert_quote(gold_types:quote(), integer()) -> ok | {error, term()}.
insert_quote(Quote, FetchedAt) ->
    call({insert_quote, Quote, FetchedAt}).

-spec recent_quotes(binary(), pos_integer(), integer() | undefined) ->
    {ok, [gold_types:quote_sample()]} | {error, term()}.
recent_quotes(Code, Points, Since) ->
    call({recent_quotes, Code, Points, Since}).

-spec upsert_klines([gold_types:kline()], integer()) -> ok | {error, term()}.
upsert_klines(Klines, NowMs) ->
    call({upsert_klines, Klines, NowMs}).

-spec klines(binary(), binary(), pos_integer(), integer() | undefined) ->
    {ok, [gold_types:kline()]} | {error, term()}.
klines(Symbol, Ival, Points, Since) ->
    call({klines, Symbol, Ival, Points, Since}).

-spec latest_kline_open_time(binary(), binary()) ->
    {ok, integer() | undefined} | {error, term()}.
latest_kline_open_time(Symbol, Ival) ->
    call({latest_kline_open_time, Symbol, Ival}).

-spec oldest_unclosed_kline_open_time(binary(), binary()) ->
    {ok, integer() | undefined} | {error, term()}.
oldest_unclosed_kline_open_time(Symbol, Ival) ->
    call({oldest_unclosed_kline_open_time, Symbol, Ival}).

-spec latest_kline_close(binary(), binary()) ->
    {ok, float() | undefined} | {error, term()}.
latest_kline_close(Symbol, Ival) ->
    call({latest_kline_close, Symbol, Ival}).

-spec insert_premium(gold_types:premium()) -> ok | {error, term()}.
insert_premium(Premium) ->
    call({insert_premium, Premium}).

-spec premiums(pos_integer(), integer() | undefined) ->
    {ok, [gold_types:premium()]} | {error, term()}.
premiums(Points, Since) ->
    call({premiums, Points, Since}).

-spec latest_spot_price() -> {ok, float() | undefined} | {error, term()}.
latest_spot_price() ->
    call(latest_spot_price).

-spec schema_statements() -> [binary()].
schema_statements() ->
    ?SCHEMA_STATEMENTS.

call(Request) ->
    gen_server:call(?NAME, Request).

-spec init(list()) -> {ok, state()} | {stop, term()}.
init(Opts) ->
    Path = proplists:get_value(
        db_path, Opts, gold_price:env(db_path, "gold_price.sqlite3")
    ),

    case esqlite3:open(Path) of
        {ok, Db} ->
            case setup(Db) of
                ok -> prepare_all(Db);
                {error, Reason} -> {stop, Reason}
            end;
        {error, Reason} ->
            {stop, Reason}
    end.

setup(Db) ->
    case run_pragmas(Db) of
        ok -> run_schema(Db);
        {error, _} = Error -> Error
    end.

-spec handle_call(term(), gen_server:from(), state()) ->
    {reply, term(), state()}.
handle_call({insert_quote, #quote{} = Quote, FetchedAt}, _From, State) ->
    Params = [
        Quote#quote.code,
        Quote#quote.show_name,
        Quote#quote.unit,
        Quote#quote.time,
        FetchedAt,
        Quote#quote.open_today,
        Quote#quote.close_yesterday,
        Quote#quote.highest_today,
        Quote#quote.lowest_today,
        Quote#quote.current_price,
        Quote#quote.price_delta,
        Quote#quote.price_delta_ratio
    ],

    reply(exec_prepared(State#state.insert_quote, Params), State);
handle_call({recent_quotes, Code, Points0, Since0}, _From, State) ->
    Points = max(1, Points0),
    Since = norm_since(Since0),

    Result = query_thinned(
        State,
        {?RECENT_BOUNDS_SQL, [Code, Since]},
        {?RECENT_RAW_SQL, [Code, Since, Points]},
        fun(MinT, Bucket) ->
            {?RECENT_THINNED_SQL, [MinT, Bucket, Code, Since]}
        end,
        Points,
        fun row_to_sample/1
    ),

    reply(Result, State);
handle_call({upsert_klines, Klines, NowMs}, _From, State) ->
    Db = State#state.db,
    Stmt = State#state.upsert_kline,

    Result =
        case exec(Db, <<"BEGIN">>) of
            ok ->
                case upsert_all(Stmt, Klines, NowMs) of
                    ok ->
                        exec(Db, <<"COMMIT">>);
                    {error, Reason} ->
                        _ = exec(Db, <<"ROLLBACK">>),
                        {error, Reason}
                end;
            {error, Reason} ->
                {error, Reason}
        end,

    reply(Result, State);
handle_call({klines, Symbol, Ival, Points0, Since0}, _From, State) ->
    Points = max(1, Points0),
    Since = norm_since(Since0),

    Result = query_thinned(
        State,
        {?KLINES_BOUNDS_SQL, [Symbol, Ival, Since]},
        {?KLINES_RAW_SQL, [Symbol, Ival, Since, Points]},
        fun(MinT, Bucket) ->
            {?KLINES_THINNED_SQL, [Symbol, Ival, Since, MinT, Bucket]}
        end,
        Points,
        fun row_to_kline/1
    ),

    reply(Result, State);
handle_call({latest_kline_open_time, Symbol, Ival}, _From, State) ->
    reply(scalar(State, ?LATEST_KLINE_OPEN_TIME_SQL, [Symbol, Ival]), State);
handle_call({oldest_unclosed_kline_open_time, Symbol, Ival}, _From, State) ->
    reply(scalar(State, ?OLDEST_UNCLOSED_SQL, [Symbol, Ival]), State);
handle_call({latest_kline_close, Symbol, Ival}, _From, State) ->
    Db = State#state.db,

    case q(Db, ?LATEST_KLINE_CLOSE_SQL, [Symbol, Ival]) of
        {ok, [[Close]]} -> reply({ok, Close}, State);
        {ok, []} -> reply({ok, undefined}, State);
        {error, Reason} -> reply({error, Reason}, State)
    end;
handle_call({insert_premium, #premium{} = Premium}, _From, State) ->
    Params = [
        Premium#premium.t,
        Premium#premium.xaut,
        Premium#premium.spot,
        Premium#premium.premium,
        Premium#premium.premium_pct
    ],

    reply(exec_prepared(State#state.insert_premium, Params), State);
handle_call({premiums, Points0, Since0}, _From, State) ->
    Points = max(1, Points0),
    Since = norm_since(Since0),

    Result = query_thinned(
        State,
        {?PREMIUMS_BOUNDS_SQL, [Since]},
        {?PREMIUMS_RAW_SQL, [Since, Points]},
        fun(MinT, Bucket) -> {?PREMIUMS_THINNED_SQL, [MinT, Bucket, Since]} end,
        Points,
        fun row_to_premium/1
    ),

    reply(Result, State);
handle_call(latest_spot_price, _From, State) ->
    Db = State#state.db,

    case q(Db, ?LATEST_SPOT_PRICE_SQL, []) of
        {ok, [[Price]]} ->
            reply(spot_price(Price), State);
        {ok, []} ->
            reply({ok, undefined}, State);
        {error, Reason} ->
            reply({error, Reason}, State)
    end;
handle_call(_Request, _From, State) ->
    {reply, {error, unknown_call}, State}.

-spec handle_cast(term(), state()) -> {noreply, state()}.
handle_cast(_Request, State) ->
    {noreply, State}.

reply(ok, State) ->
    {reply, ok, State};
reply({ok, Value}, State) ->
    {reply, {ok, Value}, State};
reply({error, Reason}, State) ->
    {reply, {error, Reason}, State}.

run_pragmas(Db) ->
    Pragmas = [
        <<"PRAGMA journal_mode = WAL">>,
        <<"PRAGMA synchronous = NORMAL">>,
        <<"PRAGMA busy_timeout = 5000">>
    ],

    lists:foldl(
        fun
            (Sql, ok) -> exec(Db, Sql);
            (_Sql, {error, _} = Error) -> Error
        end,
        ok,
        Pragmas
    ).

run_schema(Db) ->
    lists:foldl(
        fun
            (Sql, ok) -> exec(Db, Sql);
            (_Sql, {error, _} = Error) -> Error
        end,
        ok,
        schema_statements()
    ).

prepare_all(Db) ->
    Preparations = [
        {insert_quote, ?INSERT_QUOTE_SQL},
        {upsert_kline, ?UPSERT_KLINE_SQL},
        {insert_premium, ?INSERT_PREMIUM_SQL}
    ],

    case
        lists:foldl(
            fun
                (_Item, {error, _} = Error) ->
                    Error;
                ({Key, Sql}, Acc) ->
                    case esqlite3:prepare(Db, Sql) of
                        {ok, Stmt} -> Acc#{Key => Stmt};
                        {error, Reason} -> {error, Reason}
                    end
            end,
            #{},
            Preparations
        )
    of
        {error, Reason} ->
            {stop, Reason};
        #{
            insert_quote := InsertQuote,
            upsert_kline := UpsertKline,
            insert_premium := InsertPremium
        } ->
            {ok, #state{
                db = Db,
                insert_quote = InsertQuote,
                upsert_kline = UpsertKline,
                insert_premium = InsertPremium
            }}
    end.

upsert_all(_Stmt, [], _NowMs) ->
    ok;
upsert_all(Stmt, [Kline | Rest], NowMs) ->
    Params = [
        Kline#kline.symbol,
        Kline#kline.ival,
        Kline#kline.open_time,
        Kline#kline.close_time,
        Kline#kline.o,
        Kline#kline.h,
        Kline#kline.l,
        Kline#kline.c,
        Kline#kline.base_volume,
        Kline#kline.quote_volume,
        Kline#kline.trades,
        Kline#kline.taker_buy_base,
        Kline#kline.taker_buy_quote,
        closed_to_int(Kline#kline.closed),
        NowMs
    ],

    case exec_prepared(Stmt, Params) of
        ok -> upsert_all(Stmt, Rest, NowMs);
        {error, Reason} -> {error, Reason}
    end.

exec(Db, Sql) ->
    esqlite3:exec(Db, Sql).

q(Db, Sql, Params) ->
    case esqlite3:q(Db, Sql, Params) of
        {error, Reason} -> {error, Reason};
        Rows -> {ok, Rows}
    end.

exec_prepared(Stmt, Params) ->
    case esqlite3:reset(Stmt) of
        ok ->
            case esqlite3:bind(Stmt, Params) of
                ok ->
                    case esqlite3:fetchall(Stmt) of
                        {error, Reason} -> {error, Reason};
                        _Rows -> ok
                    end;
                {error, Reason} ->
                    {error, Reason}
            end;
        {error, Reason} ->
            {error, Reason}
    end.

scalar(State, Sql, Params) ->
    Db = State#state.db,

    case q(Db, Sql, Params) of
        {ok, [[Value]]} -> {ok, Value};
        {ok, _Other} -> {ok, undefined};
        {error, Reason} -> {error, Reason}
    end.

query_thinned(
    State,
    {BoundsSql, BoundsParams},
    {RawSql, RawParams},
    ThinFun,
    Points,
    RowFun
) ->
    Db = State#state.db,

    case q(Db, BoundsSql, BoundsParams) of
        {ok, [[Count, MinT, MaxT]]} ->
            {Sql, Params} =
                case Count =< Points of
                    true ->
                        {RawSql, RawParams};
                    false ->
                        Bucket = bucket_ms(MinT, MaxT, Points),
                        ThinFun(MinT, Bucket)
                end,

            case q(Db, Sql, Params) of
                {ok, Rows} -> {ok, [RowFun(Row) || Row <- Rows]};
                {error, _} = Error -> Error
            end;
        {ok, _Other} ->
            {ok, []};
        {error, _} = Error ->
            Error
    end.

norm_since(undefined) ->
    0;
norm_since(Since) ->
    Since.

bucket_ms(MinT, MaxT, Points) ->
    Span = max(1, MaxT - MinT + 1),
    max(1, (Span + Points - 1) div Points).

closed_to_int(true) -> 1;
closed_to_int(false) -> 0;
closed_to_int(1) -> 1;
closed_to_int(0) -> 0.

int_to_closed(1) -> true;
int_to_closed(0) -> false.

spot_price(Price) when is_binary(Price) ->
    try
        {ok, binary_to_float(Price)}
    catch
        error:badarg -> {ok, undefined}
    end;
spot_price(Price) when is_integer(Price) ->
    {ok, Price * 1.0};
spot_price(Price) when is_float(Price) ->
    {ok, Price}.

row_to_sample([
    Code,
    ShowName,
    Unit,
    QuoteTime,
    FetchedAt,
    OpenToday,
    CloseYesterday,
    HighestToday,
    LowestToday,
    CurrentPrice,
    PriceDelta,
    PriceDeltaRatio
]) ->
    Quote = #quote{
        code = Code,
        show_name = ShowName,
        unit = Unit,
        time = QuoteTime,
        open_today = OpenToday,
        close_yesterday = CloseYesterday,
        highest_today = HighestToday,
        lowest_today = LowestToday,
        current_price = CurrentPrice,
        price_delta = PriceDelta,
        price_delta_ratio = PriceDeltaRatio
    },

    #quote_sample{quote = Quote, fetched_at = FetchedAt}.

row_to_kline([
    Symbol,
    Ival,
    OpenTime,
    CloseTime,
    O,
    H,
    L,
    C,
    BaseVolume,
    QuoteVolume,
    Trades,
    TakerBuyBase,
    TakerBuyQuote,
    Closed
]) ->
    #kline{
        symbol = Symbol,
        ival = Ival,
        open_time = OpenTime,
        close_time = CloseTime,
        o = O,
        h = H,
        l = L,
        c = C,
        base_volume = BaseVolume,
        quote_volume = QuoteVolume,
        trades = Trades,
        taker_buy_base = TakerBuyBase,
        taker_buy_quote = TakerBuyQuote,
        closed = int_to_closed(Closed)
    }.

row_to_premium([T, Xaut, Spot, Premium, PremiumPct]) ->
    #premium{
        t = T,
        xaut = Xaut,
        spot = Spot,
        premium = Premium,
        premium_pct = PremiumPct
    }.
