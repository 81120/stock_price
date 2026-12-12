-module(gold_quote_tests).

-include_lib("eunit/include/eunit.hrl").
-import_record(gold_types, [quote]).

-define(BODY, <<
    "var quote_json = {\"JO_92233\":{\"showName\":\"伦敦金\",\"unit\":\"美元/盎司\","
    "\"time\":1762310400000,\"q1\":\"2930.12\",\"q2\":\"2925.5\",\"q3\":\"2940.0\","
    "\"q4\":\"2910.0\",\"q5\":\"2935.1\",\"q70\":\"9.6\",\"q80\":\"0.33\"}};"
    "\n"/utf8
>>).

unwrap_test() ->
    {module, _} = code:ensure_loaded(gold_types),
    ?assertEqual(
        <<
            "{\"JO_92233\":{\"showName\":\"伦敦金\",\"unit\":\"美元/盎司\","
            "\"time\":1762310400000,\"q1\":\"2930.12\",\"q2\":\"2925.5\",\"q3\":\"2940.0\","
            "\"q4\":\"2910.0\",\"q5\":\"2935.1\",\"q70\":\"9.6\",\"q80\":\"0.33\"}}"/utf8
        >>,
        gold_quote:unwrap(?BODY)
    ).

from_body_test() ->
    {module, _} = code:ensure_loaded(gold_types),
    Quote = gold_quote:from_body(?BODY, <<"JO_92233">>),

    ?assertEqual(<<"JO_92233">>, Quote#quote.code),
    ?assertEqual(<<"伦敦金"/utf8>>, Quote#quote.show_name),
    ?assertEqual(<<"美元/盎司"/utf8>>, Quote#quote.unit),
    ?assertEqual(1762310400000, Quote#quote.time),
    ?assertEqual(<<"2930.12">>, Quote#quote.open_today),
    ?assertEqual(<<"2925.5">>, Quote#quote.close_yesterday),
    ?assertEqual(<<"2935.1">>, Quote#quote.current_price),
    ?assertEqual(<<"9.6">>, Quote#quote.price_delta),
    ?assertEqual(<<"0.33">>, Quote#quote.price_delta_ratio).

from_body_numeric_fields_test() ->
    {module, _} = code:ensure_loaded(gold_types),
    Body =
        <<
            "var quote_json = {\"X\":{\"showName\":\"gold\",\"unit\":\"u\",\"time\":123,"
            "\"q1\":1,\"q2\":2,\"q3\":3,\"q4\":4,\"q5\":5.5,\"q70\":6,\"q80\":7}};"
        >>,

    Quote = gold_quote:from_body(Body, <<"X">>),

    ?assertEqual(123, Quote#quote.time),
    ?assertEqual(<<"1">>, Quote#quote.open_today),
    ?assertEqual(<<"5.5">>, Quote#quote.current_price).

from_body_unknown_code_test() ->
    {module, _} = code:ensure_loaded(gold_types),
    Body = <<"var quote_json = {\"X\":{\"showName\":\"gold\"}};">>,

    ?assertException(
        error,
        {badkey, <<"Y">>},
        gold_quote:from_body(Body, <<"Y">>)
    ).
