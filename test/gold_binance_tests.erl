-module(gold_binance_tests).

-include_lib("eunit/include/eunit.hrl").

-import_record(gold_types, [kline]).

parse_kline_test() ->
    {module, _} = code:ensure_loaded(gold_types),

    Row = [
        <<"1700000000000">>,
        <<"1.5">>,
        <<"2">>,
        <<"0.5">>,
        <<"1.2">>,
        <<"10">>,
        <<"1700000059999">>,
        <<"20">>,
        <<"5">>,
        <<"1">>,
        <<"2">>,
        <<"0">>
    ],

    Kline = gold_binance:parse_kline(
        Row, <<"XAUTUSDT">>, <<"1m">>, 1700000030000
    ),

    ?assertEqual(<<"XAUTUSDT">>, Kline#kline.symbol),
    ?assertEqual(<<"1m">>, Kline#kline.ival),
    ?assertEqual(1700000000000, Kline#kline.open_time),
    ?assertEqual(1700000059999, Kline#kline.close_time),
    ?assertEqual(1.5, Kline#kline.o),
    ?assertEqual(2.0, Kline#kline.h),
    ?assertEqual(0.5, Kline#kline.l),
    ?assertEqual(1.2, Kline#kline.c),
    ?assertEqual(10.0, Kline#kline.base_volume),
    ?assertEqual(20.0, Kline#kline.quote_volume),
    ?assertEqual(5, Kline#kline.trades),
    ?assertEqual(1.0, Kline#kline.taker_buy_base),
    ?assertEqual(2.0, Kline#kline.taker_buy_quote),
    ?assertEqual(false, Kline#kline.closed).

parse_kline_closed_test() ->
    {module, _} = code:ensure_loaded(gold_types),

    Row = [
        <<"1">>,
        <<"1">>,
        <<"1">>,
        <<"1">>,
        <<"1">>,
        <<"1">>,
        <<"2">>,
        <<"1">>,
        <<"1">>,
        <<"1">>,
        <<"1">>,
        <<"0">>
    ],

    Kline = gold_binance:parse_kline(Row, <<"BTCUSDT">>, <<"1m">>, 10),
    ?assertEqual(true, Kline#kline.closed).

parse_ws_kline_test() ->
    {module, _} = code:ensure_loaded(gold_types),

    Data = #{
        <<"e">> => <<"kline">>,
        <<"s">> => <<"XAUTUSDT">>,
        <<"k">> => #{
            <<"i">> => <<"1m">>,
            <<"t">> => 1000,
            <<"T">> => 2000,
            <<"o">> => <<"1">>,
            <<"h">> => <<"2">>,
            <<"l">> => <<"0.5">>,
            <<"c">> => <<"1.5">>,
            <<"v">> => <<"3">>,
            <<"q">> => <<"4">>,
            <<"n">> => 5,
            <<"V">> => <<"1">>,
            <<"Q">> => <<"2">>,
            <<"x">> => true
        }
    },

    Kline = #kline{} = gold_binance:parse_ws_kline(Data, <<"1m">>),

    ?assertEqual(<<"XAUTUSDT">>, Kline#kline.symbol),
    ?assertEqual(1000, Kline#kline.open_time),
    ?assertEqual(2000, Kline#kline.close_time),
    ?assertEqual(1.5, Kline#kline.c),
    ?assertEqual(3.0, Kline#kline.base_volume),
    ?assertEqual(5, Kline#kline.trades),
    ?assertEqual(true, Kline#kline.closed).

parse_ws_kline_wrong_interval_test() ->
    {module, _} = code:ensure_loaded(gold_types),

    Data = #{
        <<"e">> => <<"kline">>,
        <<"s">> => <<"XAUTUSDT">>,
        <<"k">> => #{<<"i">> => <<"5m">>}
    },

    ?assertEqual(undefined, gold_binance:parse_ws_kline(Data, <<"1m">>)).

parse_ws_kline_other_event_test() ->
    {module, _} = code:ensure_loaded(gold_types),

    ?assertEqual(
        undefined,
        gold_binance:parse_ws_kline(#{<<"e">> => <<"ticker">>}, <<"1m">>)
    ).
