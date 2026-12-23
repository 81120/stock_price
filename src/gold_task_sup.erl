-module(gold_task_sup).
-moduledoc "Dynamic supervisor for short-lived background tasks.".

-behaviour(supervisor).

-export([start_link/0, init/1, run/3]).

-define(NAME, ?MODULE).

-spec start_link() -> {ok, pid()} | ignore | {error, term()}.
start_link() ->
    supervisor:start_link({local, ?NAME}, ?MODULE, []).

-spec init([]) ->
    {ok, {supervisor:sup_flags(), [supervisor:child_spec()]}}.
init([]) ->
    Flags = #{strategy => simple_one_for_one, intensity => 20, period => 10},
    Child = #{
        id => gold_task,
        start => {gold_task, start_link, []},
        restart => temporary,
        type => worker
    },
    {ok, {Flags, [Child]}}.

-spec run(module(), atom(), [term()]) -> supervisor:startchild_ret().
run(M, F, A) ->
    supervisor:start_child(?NAME, [M, F, A]).
