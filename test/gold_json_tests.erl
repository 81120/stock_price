-module(gold_json_tests).

-include_lib("eunit/include/eunit.hrl").

-import_record(gold_types, [quote, kline, premium, quote_sample]).

quotes_payload_test() ->
    {module, _} = code:ensure_loaded(gold_types),

    Quote = #quote{
        code = <<"JO_92233">>,
        show_name = <<"伦敦金"/utf8>>,
        unit = <<"美元/盎司"/utf8>>,
        time = 1762310400000,
        open_today = <<"1">>,
        close_yesterday = <<"2">>,
        highest_today = <<"3">>,
        lowest_today = <<"4">>,
        current_price = <<"5">>,
        price_delta = <<"6">>,
        price_delta_ratio = <<"7">>
    },

    Payload = gold_json:quotes([
        #quote_sample{quote = Quote, fetched_at = 99}
    ]),
    [Item] = maps:get(<<"quotes">>, Payload),

    ?assertEqual(
        [
            <<"close">>,
            <<"delta">>,
            <<"deltaRatio">>,
            <<"fetchedAt">>,
            <<"high">>,
            <<"low">>,
            <<"open">>,
            <<"price">>,
            <<"showName">>,
            <<"time">>,
            <<"unit">>
        ],
        lists:sort(maps:keys(Item))
    ),
    ?assertEqual(<<"伦敦金"/utf8>>, maps:get(<<"showName">>, Item)),
    ?assertEqual(<<"美元/盎司"/utf8>>, maps:get(<<"unit">>, Item)),
    ?assertEqual(1762310400000, maps:get(<<"time">>, Item)),
    ?assertEqual(99, maps:get(<<"fetchedAt">>, Item)),
    ?assertEqual(<<"5">>, maps:get(<<"price">>, Item)).

klines_payload_test() ->
    {module, _} = code:ensure_loaded(gold_types),

    Kline = #kline{
        symbol = <<"XAUTUSDT">>,
        ival = <<"1m">>,
        open_time = 60000,
        close_time = 119999,
        o = 1.0,
        h = 2.0,
        l = 0.5,
        c = 1.5,
        base_volume = 3.0,
        quote_volume = 4.0,
        trades = 5,
        taker_buy_base = 1.0,
        taker_buy_quote = 2.0,
        closed = true
    },

    Payload = gold_json:klines([Kline]),
    [Item] = maps:get(<<"klines">>, Payload),

    ?assertEqual(
        [
            <<"c">>,
            <<"closed">>,
            <<"ct">>,
            <<"h">>,
            <<"l">>,
            <<"o">>,
            <<"t">>,
            <<"v">>
        ],
        lists:sort(maps:keys(Item))
    ),
    ?assertEqual(60000, maps:get(<<"t">>, Item)),
    ?assertEqual(119999, maps:get(<<"ct">>, Item)),
    ?assertEqual(1.5, maps:get(<<"c">>, Item)),
    ?assertEqual(3.0, maps:get(<<"v">>, Item)),
    ?assertEqual(true, maps:get(<<"closed">>, Item)).

premiums_payload_test() ->
    {module, _} = code:ensure_loaded(gold_types),

    Premium = #premium{
        t = 1000,
        xaut = 1.0,
        spot = 2.0,
        premium = -1.0,
        premium_pct = -50.0
    },

    Payload = gold_json:premiums([Premium]),
    [Item] = maps:get(<<"premiums">>, Payload),

    ?assertEqual(
        [<<"premium">>, <<"premiumPct">>, <<"spot">>, <<"t">>, <<"xaut">>],
        lists:sort(maps:keys(Item))
    ),
    ?assertEqual(1000, maps:get(<<"t">>, Item)),
    ?assertEqual(-1.0, maps:get(<<"premium">>, Item)),
    ?assertEqual(-50.0, maps:get(<<"premiumPct">>, Item)).
