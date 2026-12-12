-module(gold_sup).
-moduledoc "Supervision tree: store, binance stream, scheduler.".

-behaviour(supervisor).

-export([start_link/0, init/1]).

start_link() ->
    supervisor:start_link({local, ?MODULE}, ?MODULE, []).

init([]) ->
    Children = [
        gold_store:child_spec([]),
        gold_binance_ws:child_spec([]),
        gold_scheduler:child_spec([])
    ],
    {ok, {#{strategy => one_for_one}, Children}}.
