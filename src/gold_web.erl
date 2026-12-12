-module(gold_web).
-moduledoc "HTTP dashboard and JSON API served by cowboy.".

-import_record(gold_types, [quote, kline, premium]).

-export([init/2]).

-define(DEFAULT_POINTS, 600).
-define(MAX_POINTS, 2000).

init(Req0, index) ->
    Html = dashboard_html(),

    {ok, reply(200, <<"text/html; charset=utf-8">>, Html, Req0), index};
init(Req0, quotes) ->
    Code = gold_price:env(spot_code),
    Points = parse_points(Req0),
    Since = parse_since(Req0),

    case gold_store:recent_quotes(Code, Points, Since) of
        {ok, Samples} ->
            Data = #{<<"quotes">> => [quote_json(Sample) || Sample <- Samples]},
            {ok, reply_json(Data, Req0), quotes};
        {error, _Reason} ->
            {ok, reply(500, <<"text/plain">>, <<"store error">>, Req0), quotes}
    end;
init(Req0, klines) ->
    Symbols = gold_price:env(kline_symbols),
    Ival = gold_price:env(kline_ival, <<"1m">>),
    Points = parse_points(Req0),
    Since = parse_since(Req0),

    DefaultSymbol =
        case Symbols of
            [First | _] -> First;
            [] -> <<>>
        end,

    Symbol =
        case query_param(Req0, <<"symbol">>) of
            undefined -> DefaultSymbol;
            Value -> Value
        end,

    case lists:member(Symbol, Symbols) of
        true ->
            case gold_store:klines(Symbol, Ival, Points, Since) of
                {ok, Klines} ->
                    Data = #{<<"klines">> => [kline_json(K) || K <- Klines]},
                    {ok, reply_json(Data, Req0), klines};
                {error, _Reason} ->
                    {ok, reply(500, <<"text/plain">>, <<"store error">>, Req0),
                        klines}
            end;
        false ->
            Body = <<"unknown kline symbol: ", Symbol/binary>>,
            {ok, reply(404, <<"text/plain">>, Body, Req0), klines}
    end;
init(Req0, premium) ->
    Points = parse_points(Req0),
    Since = parse_since(Req0),

    case gold_store:premiums(Points, Since) of
        {ok, Premiums} ->
            Data = #{<<"premiums">> => [premium_json(P) || P <- Premiums]},
            {ok, reply_json(Data, Req0), premium};
        {error, _Reason} ->
            {ok, reply(500, <<"text/plain">>, <<"store error">>, Req0), premium}
    end;
init(Req0, not_found) ->
    {ok, reply(404, <<"text/plain">>, <<"not found">>, Req0), not_found};
init(Req0, State) ->
    {ok, reply(404, <<"text/plain">>, <<"not found">>, Req0), State}.

parse_points(Req) ->
    case query_param(Req, <<"points">>) of
        undefined ->
            ?DEFAULT_POINTS;
        Value ->
            case try_binary_to_integer(Value) of
                N when is_integer(N), N > 0 -> min(N, ?MAX_POINTS);
                _ -> ?DEFAULT_POINTS
            end
    end.

parse_since(Req) ->
    case query_param(Req, <<"since">>) of
        undefined ->
            undefined;
        Value ->
            case try_binary_to_integer(Value) of
                N when is_integer(N) -> N;
                _ -> undefined
            end
    end.

try_binary_to_integer(Value) ->
    try
        binary_to_integer(Value)
    catch
        error:badarg -> invalid
    end.

query_param(Req, Key) ->
    Params = cowboy_req:parse_qs(Req),

    case lists:keyfind(Key, 1, Params) of
        {Key, Value} when is_binary(Value), Value =/= <<>> -> Value;
        _ -> undefined
    end.

dashboard_html() ->
    Path = filename:join(code:priv_dir(gold_price), "static/index.html"),
    {ok, Html} = file:read_file(Path),
    Html.

reply(Status, ContentType, Body, Req) ->
    cowboy_req:reply(Status, #{<<"content-type">> => ContentType}, Body, Req).

reply_json(Data, Req) ->
    reply(200, <<"application/json; charset=utf-8">>, json:encode(Data), Req).

quote_json(#{quote := Q, fetched_at := FetchedAt}) ->
    #{
        <<"showName">> => Q#quote.show_name,
        <<"unit">> => Q#quote.unit,
        <<"time">> => Q#quote.time,
        <<"fetchedAt">> => FetchedAt,
        <<"open">> => Q#quote.open_today,
        <<"close">> => Q#quote.close_yesterday,
        <<"high">> => Q#quote.highest_today,
        <<"low">> => Q#quote.lowest_today,
        <<"price">> => Q#quote.current_price,
        <<"delta">> => Q#quote.price_delta,
        <<"deltaRatio">> => Q#quote.price_delta_ratio
    }.

kline_json(K) ->
    #{
        <<"t">> => K#kline.open_time,
        <<"ct">> => K#kline.close_time,
        <<"o">> => K#kline.o,
        <<"h">> => K#kline.h,
        <<"l">> => K#kline.l,
        <<"c">> => K#kline.c,
        <<"v">> => K#kline.base_volume,
        <<"closed">> => K#kline.closed
    }.

premium_json(P) ->
    #{
        <<"t">> => P#premium.t,
        <<"xaut">> => P#premium.xaut,
        <<"spot">> => P#premium.spot,
        <<"premium">> => P#premium.premium,
        <<"premiumPct">> => P#premium.premium_pct
    }.
