-module(gold_quote).
-moduledoc "Parse spot gold quotes from the upstream quote API used by cngold.org.".

-import_record(gold_types, [quote]).

-export([unwrap/1, from_body/2]).

-define(WRAPPER, <<"var quote_json = ">>).

-spec unwrap(binary()) -> binary().
unwrap(Body0) ->
    Body = string:trim(Body0),

    Body1 =
        case binary:longest_common_prefix([Body, ?WRAPPER]) of
            N when N =:= byte_size(?WRAPPER) ->
                binary:part(Body, N, byte_size(Body) - N);
            _ ->
                Body
        end,

    Body2 = string:trim(Body1),

    case byte_size(Body2) > 0 andalso binary:last(Body2) of
        $; ->
            string:trim(binary:part(Body2, 0, byte_size(Body2) - 1));
        _ ->
            Body2
    end.

-spec from_body(binary(), binary()) -> gold_types:quote().
from_body(Body, Code) when is_binary(Body), is_binary(Code) ->
    from_json(json:decode(unwrap(Body)), Code).

from_json(Json, Code) when is_map(Json) ->
    Inner = maps:get(Code, Json),

    #quote{
        code = Code,
        show_name = string_field(Inner, <<"showName">>),
        unit = string_field(Inner, <<"unit">>),
        time = int_field(Inner, <<"time">>),
        open_today = string_field(Inner, <<"q1">>),
        close_yesterday = string_field(Inner, <<"q2">>),
        highest_today = string_field(Inner, <<"q3">>),
        lowest_today = string_field(Inner, <<"q4">>),
        current_price = string_field(Inner, <<"q5">>),
        price_delta = string_field(Inner, <<"q70">>),
        price_delta_ratio = string_field(Inner, <<"q80">>)
    }.

string_field(Inner, Key) ->
    case maps:get(Key, Inner) of
        Value when is_binary(Value) -> Value;
        Value when is_integer(Value) -> integer_to_binary(Value);
        Value when is_float(Value) -> float_to_binary(Value, [short])
    end.

int_field(Inner, Key) ->
    case maps:get(Key, Inner) of
        Value when is_integer(Value) -> Value;
        Value when is_float(Value) -> trunc(Value);
        Value when is_binary(Value) -> binary_to_integer(Value)
    end.
