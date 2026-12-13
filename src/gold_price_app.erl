-module(gold_price_app).
-moduledoc "Application entry point: supervision tree ownership.".

-behaviour(application).

-export([start/2, stop/1]).

-spec start(atom(), list()) -> {ok, pid()} | {error, term()}.
start(_Type, _Args) ->
    {module, _} = code:ensure_loaded(gold_types),
    _ = gold_http:cacerts(),
    gold_sup:start_link().

-spec stop(term()) -> ok.
stop(_State) ->
    ok.
