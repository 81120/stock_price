-module(gold_json).
-moduledoc "JSON payload builders for the HTTP API.".

-import_record(gold_types, [quote, kline, premium]).

-export([quotes/1, klines/1, premiums/1]).

-spec quotes([#{quote := gold_types:quote(), fetched_at := integer()}]) ->
    map().
quotes(Samples) ->
    #{<<"quotes">> => [quote_json(Sample) || Sample <- Samples]}.

-spec klines([gold_types:kline()]) -> map().
klines(Klines) ->
    #{<<"klines">> => [kline_json(Kline) || Kline <- Klines]}.

-spec premiums([gold_types:premium()]) -> map().
premiums(Premiums) ->
    #{<<"premiums">> => [premium_json(Premium) || Premium <- Premiums]}.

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

kline_json(Kline) ->
    #{
        <<"t">> => Kline#kline.open_time,
        <<"ct">> => Kline#kline.close_time,
        <<"o">> => Kline#kline.o,
        <<"h">> => Kline#kline.h,
        <<"l">> => Kline#kline.l,
        <<"c">> => Kline#kline.c,
        <<"v">> => Kline#kline.base_volume,
        <<"closed">> => Kline#kline.closed
    }.

premium_json(Premium) ->
    #{
        <<"t">> => Premium#premium.t,
        <<"xaut">> => Premium#premium.xaut,
        <<"spot">> => Premium#premium.spot,
        <<"premium">> => Premium#premium.premium,
        <<"premiumPct">> => Premium#premium.premium_pct
    }.
