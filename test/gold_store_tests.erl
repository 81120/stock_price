-module(gold_store_tests).

-include_lib("eunit/include/eunit.hrl").
-import_record(gold_types, [quote, kline, premium, quote_sample]).

store_test_() ->
    {foreach,
        fun() ->
            {module, _} = code:ensure_loaded(gold_types),
            {ok, Pid} = gold_store:start_link([{db_path, ":memory:"}]),
            Pid
        end,
        fun(Pid) ->
            ?assertMatch(ok, gen_server:stop(Pid))
        end,
        [
            fun quote_roundtrip/0,
            fun kline_upsert_and_query/0,
            fun kline_thinning/0,
            fun premium_roundtrip/0
        ]}.

quote_roundtrip() ->
    Quote = #quote{
        code = <<"JO_92233">>,
        show_name = <<"伦敦金"/utf8>>,
        unit = <<"美元/盎司"/utf8>>,
        time = 1762310400000,
        open_today = <<"2930.12">>,
        close_yesterday = <<"2925.5">>,
        highest_today = <<"2940.0">>,
        lowest_today = <<"2910.0">>,
        current_price = <<"2935.1">>,
        price_delta = <<"9.6">>,
        price_delta_ratio = <<"0.33">>
    },

    ok = gold_store:insert_quote(Quote, 1000),
    ok = gold_store:insert_quote(Quote, 2000),

    {ok, Samples} = gold_store:recent_quotes(<<"JO_92233">>, 10, undefined),
    ?assertEqual(2, length(Samples)),

    [First | _] = Samples,
    ?assertEqual(1000, First#quote_sample.fetched_at),
    ?assertEqual(
        <<"2935.1">>,
        (First#quote_sample.quote)#quote.current_price
    ),

    {ok, Price} = gold_store:latest_spot_price(),
    ?assertEqual(2935.1, Price),

    {ok, Thinned} = gold_store:recent_quotes(<<"JO_92233">>, 1, undefined),
    ?assertEqual(1, length(Thinned)),
    ?assertEqual(2000, (hd(Thinned))#quote_sample.fetched_at).

kline_upsert_and_query() ->
    Kline = #kline{
        symbol = <<"XAUTUSDT">>,
        ival = <<"1m">>,
        open_time = 60000,
        close_time = 119999,
        o = 2900.0,
        h = 2910.0,
        l = 2895.0,
        c = 2905.0,
        base_volume = 12.5,
        quote_volume = 36300.0,
        trades = 100,
        taker_buy_base = 6.0,
        taker_buy_quote = 17400.0,
        closed = true
    },

    ok = gold_store:upsert_klines([Kline], 5000),

    Updated = Kline#kline{c = 2907.5, trades = 120, closed = false},
    ok = gold_store:upsert_klines([Updated], 6000),

    {ok, Klines} = gold_store:klines(<<"XAUTUSDT">>, <<"1m">>, 10, undefined),
    ?assertEqual(1, length(Klines)),

    [K] = Klines,
    ?assertEqual(2907.5, K#kline.c),
    ?assertEqual(120, K#kline.trades),
    ?assertEqual(false, K#kline.closed),

    {ok, OpenTime} = gold_store:latest_kline_open_time(
        <<"XAUTUSDT">>, <<"1m">>
    ),
    ?assertEqual(60000, OpenTime),

    {ok, Unclosed} = gold_store:oldest_unclosed_kline_open_time(
        <<"XAUTUSDT">>, <<"1m">>
    ),
    ?assertEqual(60000, Unclosed),

    {ok, Close} = gold_store:latest_kline_close(<<"XAUTUSDT">>, <<"1m">>),
    ?assertEqual(2907.5, Close).

kline_thinning() ->
    Klines = [
        kline(I)
     || I <- lists:seq(0, 9)
    ],

    ok = gold_store:upsert_klines(Klines, 7000),

    {ok, Thinned} = gold_store:klines(<<"BTCUSDT">>, <<"1m">>, 3, undefined),
    ?assertEqual(3, length(Thinned)),

    ?assertEqual(30, lists:sum([K#kline.trades || K <- Thinned])),

    OpenTimes = [K#kline.open_time || K <- Thinned],
    ?assertEqual(lists:sort(OpenTimes), OpenTimes).

premium_roundtrip() ->
    Premium = #premium{
        t = 1000,
        xaut = 2935.1,
        spot = 2930.0,
        premium = 5.1,
        premium_pct = 0.17
    },

    ok = gold_store:insert_premium(Premium),
    ok = gold_store:insert_premium(Premium#premium{t = 2000, premium_pct = 0.18}),
    ok = gold_store:insert_premium(Premium#premium{t = 3000, premium_pct = 0.19}),

    {ok, Premiums} = gold_store:premiums(10, undefined),
    ?assertEqual(3, length(Premiums)),
    ?assertEqual(1000, (hd(Premiums))#premium.t),
    ?assertEqual(3000, (lists:last(Premiums))#premium.t),
    ?assertEqual(0.19, (lists:last(Premiums))#premium.premium_pct),
    ?assertEqual(0.17, (hd(Premiums))#premium.premium_pct),

    {ok, Thinned} = gold_store:premiums(1, undefined),
    ?assertEqual(1, length(Thinned)),
    ?assertEqual(3000, (hd(Thinned))#premium.t),
    ?assertEqual(0.19, (hd(Thinned))#premium.premium_pct).

kline(I) ->
    #kline{
        symbol = <<"BTCUSDT">>,
        ival = <<"1m">>,
        open_time = I * 60000,
        close_time = I * 60000 + 59999,
        o = I * 1.0,
        h = I * 1.0 + 5.0,
        l = I * 1.0 - 5.0,
        c = I * 1.0 + 1.0,
        base_volume = 1.0,
        quote_volume = 2.0,
        trades = 3,
        taker_buy_base = 0.5,
        taker_buy_quote = 1.0,
        closed = true
    }.
