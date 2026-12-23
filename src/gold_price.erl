-module(gold_price).
-moduledoc "Track spot gold, XAUT, BTC, and ETH into SQLite, with a live web dashboard.".

-export([env/1, env/2]).

-spec env(atom()) -> dynamic().
env(Key) ->
    case application:get_env(gold_price, Key) of
        {ok, Value} -> Value;
        undefined -> error({missing_config, Key})
    end.

-spec env(atom(), term()) -> dynamic().
env(Key, Default) ->
    case application:get_env(gold_price, Key) of
        {ok, Value} -> Value;
        undefined -> Default
    end.
