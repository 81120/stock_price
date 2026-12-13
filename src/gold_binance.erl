-module(gold_binance).
-moduledoc "Binance REST klines: fetching, parsing, and 3-day backfill.".

-import_record(gold_types, [kline]).

-export([
    fetch_klines/5,
    parse_kline/4,
    parse_ws_kline/2,
    backfill/4
]).

-define(PAGE_LIMIT, 1000).
-define(BACKFILL_MS, 3 * 24 * 60 * 60 * 1000).

-spec fetch_klines(binary(), binary(), integer(), integer(), integer()) ->
    {ok, [gold_types:kline()]} | {error, term()}.
fetch_klines(Symbol, Ival, StartTime, EndTime, NowMs) ->
    Host = gold_price:env(binance_rest_host, <<"data-api.binance.vision">>),

    Url = io_lib:format(
        "https://~s/api/v3/klines?symbol=~s&interval=~s&startTime=~b&endTime=~b&limit=~b",
        [Host, Symbol, Ival, StartTime, EndTime, ?PAGE_LIMIT]
    ),

    case gold_http:get(Url, [], [{ssl, gold_http:tls_opts(Host)}]) of
        {ok, 200, Body} ->
            {ok, [
                parse_kline(Row, Symbol, Ival, NowMs)
             || Row <- json:decode(Body)
            ]};
        {ok, Status, _Body} ->
            {error, {http, Status, Symbol}};
        {error, Reason} ->
            {error, Reason}
    end.

-spec parse_kline(list(), binary(), binary(), integer()) ->
    gold_types:kline().
parse_kline(
    [
        OpenTime,
        O,
        H,
        L,
        C,
        BaseVolume,
        CloseTime,
        QuoteVolume,
        Trades,
        TakerBuyBase,
        TakerBuyQuote,
        _Ignore
    ],
    Symbol,
    Ival,
    NowMs
) ->
    #kline{
        symbol = Symbol,
        ival = Ival,
        open_time = int_of_num(OpenTime),
        close_time = int_of_num(CloseTime),
        o = num(O),
        h = num(H),
        l = num(L),
        c = num(C),
        base_volume = num(BaseVolume),
        quote_volume = num(QuoteVolume),
        trades = int_of_num(Trades),
        taker_buy_base = num(TakerBuyBase),
        taker_buy_quote = num(TakerBuyQuote),
        closed = int_of_num(CloseTime) < NowMs
    }.

-spec parse_ws_kline(map(), binary()) -> gold_types:kline() | undefined.
parse_ws_kline(Data, Ival) when is_map(Data) ->
    K = maps:get(<<"k">>, Data, undefined),

    case maps:get(<<"e">>, Data, undefined) of
        <<"kline">> when is_map(K) ->
            case maps:get(<<"i">>, K, undefined) =:= Ival of
                true ->
                    #kline{
                        symbol = maps:get(<<"s">>, Data),
                        ival = Ival,
                        open_time = int_of_num(maps:get(<<"t">>, K)),
                        close_time = int_of_num(maps:get(<<"T">>, K)),
                        o = num(maps:get(<<"o">>, K)),
                        h = num(maps:get(<<"h">>, K)),
                        l = num(maps:get(<<"l">>, K)),
                        c = num(maps:get(<<"c">>, K)),
                        base_volume = num(maps:get(<<"v">>, K)),
                        quote_volume = num(maps:get(<<"q">>, K)),
                        trades = int_of_num(maps:get(<<"n">>, K)),
                        taker_buy_base = num(maps:get(<<"V">>, K)),
                        taker_buy_quote = num(maps:get(<<"Q">>, K)),
                        closed = maps:get(<<"x">>, K)
                    };
                false ->
                    undefined
            end;
        _ ->
            undefined
    end.

-spec backfill(binary(), binary(), integer(), integer()) ->
    {ok, non_neg_integer()} | {error, term()}.
backfill(Symbol, Ival, From, NowMs) ->
    loop(Symbol, Ival, max(From, NowMs - ?BACKFILL_MS), NowMs, 0).

loop(Symbol, Ival, Start0, NowMs, Acc) ->
    Start = start_point(Symbol, Ival, Start0),

    case Start > NowMs of
        true -> {ok, Acc};
        false -> fetch_page(Symbol, Ival, Start, NowMs, Acc)
    end.

start_point(Symbol, Ival, Start0) ->
    case gold_store:oldest_unclosed_kline_open_time(Symbol, Ival) of
        {ok, Oldest} when is_integer(Oldest) ->
            max(Start0, Oldest);
        _ ->
            latest_point(Symbol, Ival, Start0)
    end.

latest_point(Symbol, Ival, Start0) ->
    case gold_store:latest_kline_open_time(Symbol, Ival) of
        {ok, Latest} when is_integer(Latest) -> max(Start0, Latest);
        _ -> Start0
    end.

fetch_page(Symbol, Ival, Start, NowMs, Acc) ->
    case fetch_klines(Symbol, Ival, Start, NowMs, NowMs) of
        {ok, []} ->
            {ok, Acc};
        {ok, Page0} ->
            upsert_page(Symbol, Ival, Start, NowMs, Acc, Page0);
        {error, Reason} ->
            {error, Reason}
    end.

upsert_page(Symbol, Ival, Start, NowMs, Acc, Page0) ->
    case [K || K <- Page0, K#kline.open_time >= Start] of
        [] -> {ok, Acc};
        Klines -> upsert_and_continue(Symbol, Ival, NowMs, Acc, Klines)
    end.

upsert_and_continue(Symbol, Ival, NowMs, Acc, Klines) ->
    Last = lists:last(Klines),
    Count = length(Klines),
    ok = gold_store:upsert_klines(Klines, NowMs),

    case Count < ?PAGE_LIMIT of
        true ->
            {ok, Acc + Count};
        false ->
            loop(
                Symbol,
                Ival,
                Last#kline.open_time + 60000,
                NowMs,
                Acc + Count
            )
    end.

num(Value) when is_integer(Value) -> Value * 1.0;
num(Value) when is_float(Value) -> Value;
num(Value) when is_binary(Value) ->
    try
        binary_to_float(Value)
    catch
        error:badarg -> binary_to_integer(Value) * 1.0
    end.

int_of_num(Value) when is_integer(Value) -> Value;
int_of_num(Value) when is_float(Value) -> trunc(Value);
int_of_num(Value) when is_binary(Value) -> binary_to_integer(Value).
