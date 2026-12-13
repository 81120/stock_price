-module(gold_jobs).
-moduledoc "Scheduled business actions invoked by gold_scheduler.".

-import_record(gold_types, [premium]).

-export([fetch_spot/0, record_premium/0, build_premium/3]).

-define(XAUT_SYMBOL, <<"XAUTUSDT">>).
-define(IVAL, <<"1m">>).

-spec fetch_spot() -> ok | {error, term()}.
fetch_spot() ->
    Code = gold_price:env(spot_code),

    case gold_fetcher:fetch_quote(Code) of
        {ok, Quote} ->
            gold_store:insert_quote(Quote, os:system_time(millisecond));
        {error, Reason} ->
            logger:warning("fetch failed: ~p", [Reason]),
            ok
    end.

-spec record_premium() -> ok | {error, term()}.
record_premium() ->
    case gold_store:latest_kline_close(?XAUT_SYMBOL, ?IVAL) of
        {ok, Xaut} when is_number(Xaut) ->
            case gold_store:latest_spot_price() of
                {ok, Spot} when is_number(Spot) ->
                    gold_store:insert_premium(
                        build_premium(Xaut, Spot, os:system_time(millisecond))
                    );
                _ ->
                    ok
            end;
        _ ->
            ok
    end.

-spec build_premium(float(), float(), integer()) -> gold_types:premium().
build_premium(Xaut, Spot, T) ->
    Premium = Xaut - Spot,

    #premium{
        t = T,
        xaut = Xaut,
        spot = Spot,
        premium = Premium,
        premium_pct = premium_pct(Premium, Spot)
    }.

premium_pct(_Premium, Spot) when Spot == 0.0 -> 0.0;
premium_pct(Premium, Spot) -> Premium / Spot * 100.0.
