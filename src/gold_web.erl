-module(gold_web).
-moduledoc "HTTP dashboard and JSON API served by cowboy.".

-export([init/2, dispatch/0]).

-define(DEFAULT_POINTS, 600).
-define(MAX_POINTS, 2000).

-spec dispatch() -> term().
dispatch() ->
    cowboy_router:compile([
        {'_', [
            {"/", gold_web, index},
            {"/api/quotes", gold_web, quotes},
            {"/api/klines", gold_web, klines},
            {"/api/premium", gold_web, premium},
            {'_', gold_web, not_found}
        ]}
    ]).

-spec init(cowboy_req:req(), term()) -> {ok, cowboy_req:req(), term()}.
init(Req0, index) ->
    case dashboard_html() of
        {ok, Html} ->
            {ok, reply(200, <<"text/html; charset=utf-8">>, Html, Req0), index};
        {error, Reason} ->
            logger:error("dashboard bundle unavailable: ~p", [Reason]),
            Body = <<"dashboard unavailable">>,
            {ok, reply(500, <<"text/plain">>, Body, Req0), index}
    end;
init(Req0, quotes) ->
    Params = cowboy_req:parse_qs(Req0),
    Code = gold_price:env(spot_code),
    Points = parse_points(Params),
    Since = parse_since(Params),

    case gold_store:recent_quotes(Code, Points, Since) of
        {ok, Samples} ->
            {ok, reply_json(gold_json:quotes(Samples), Req0), quotes};
        {error, Reason} ->
            store_error(quotes, Reason, Req0)
    end;
init(Req0, klines) ->
    Params = cowboy_req:parse_qs(Req0),
    Symbols = gold_price:env(kline_symbols),
    Ival = gold_price:env(kline_ival, <<"1m">>),
    Points = parse_points(Params),
    Since = parse_since(Params),
    Symbol = parse_symbol(Params, Symbols),

    case lists:member(Symbol, Symbols) of
        true ->
            case gold_store:klines(Symbol, Ival, Points, Since) of
                {ok, Klines} ->
                    {ok, reply_json(gold_json:klines(Klines), Req0), klines};
                {error, Reason} ->
                    store_error(klines, Reason, Req0)
            end;
        false ->
            Body = <<"unknown kline symbol: ", Symbol/binary>>,
            {ok, reply(404, <<"text/plain">>, Body, Req0), klines}
    end;
init(Req0, premium) ->
    Params = cowboy_req:parse_qs(Req0),
    Points = parse_points(Params),
    Since = parse_since(Params),

    case gold_store:premiums(Points, Since) of
        {ok, Premiums} ->
            {ok, reply_json(gold_json:premiums(Premiums), Req0), premium};
        {error, Reason} ->
            store_error(premium, Reason, Req0)
    end;
init(Req0, not_found) ->
    {ok, reply(404, <<"text/plain">>, <<"not found">>, Req0), not_found};
init(Req0, State) ->
    {ok, reply(404, <<"text/plain">>, <<"not found">>, Req0), State}.

store_error(State, Reason, Req) ->
    logger:error("store error serving ~p: ~p", [State, Reason]),
    {ok, reply(500, <<"text/plain">>, <<"store error">>, Req), State}.

parse_symbol(Params, Symbols) ->
    case proplists:get_value(<<"symbol">>, Params) of
        undefined -> default_symbol(Symbols);
        <<>> -> default_symbol(Symbols);
        Value -> Value
    end.

default_symbol([First | _]) -> First;
default_symbol([]) -> <<>>.

parse_points(Params) ->
    case try_binary_to_integer(proplists:get_value(<<"points">>, Params)) of
        N when is_integer(N, 1, ?MAX_POINTS) -> N;
        N when is_integer(N) andalso N > ?MAX_POINTS -> ?MAX_POINTS;
        _ -> ?DEFAULT_POINTS
    end.

parse_since(Params) ->
    case try_binary_to_integer(proplists:get_value(<<"since">>, Params)) of
        N when is_integer(N) -> N;
        _ -> undefined
    end.

try_binary_to_integer(undefined) ->
    invalid;
try_binary_to_integer(Value) ->
    try
        binary_to_integer(Value)
    catch
        error:badarg -> invalid
    end.

dashboard_html() ->
    Path = filename:join(code:priv_dir(gold_price), "static/index.html"),
    file:read_file(Path).

reply(Status, ContentType, Body, Req) ->
    cowboy_req:reply(Status, #{<<"content-type">> => ContentType}, Body, Req).

reply_json(Data, Req) ->
    reply(200, <<"application/json; charset=utf-8">>, json:encode(Data), Req).
