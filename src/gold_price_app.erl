-module(gold_price_app).
-moduledoc "Application entry point: supervision tree ownership.".

-behaviour(application).

-export([start/2, stop/1]).

-spec start(atom(), list()) -> {ok, pid()} | {error, term()}.
start(_Type, _Args) ->
    {module, _} = code:ensure_loaded(gold_types),
    _ = gold_http:cacerts(),
    case gold_sup:start_link() of
        ignore -> {error, ignore};
        Result -> Result
    end.

-spec stop(term()) -> ok.
stop(_State) ->
    ok.
