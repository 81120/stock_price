-module(gold_sup).
-moduledoc "Root supervision tree: tasks, store, binance stream, scheduler, listener.".

-behaviour(supervisor).

-export([start_link/0, init/1]).

-spec start_link() -> {ok, pid()} | ignore | {error, term()}.
start_link() ->
    supervisor:start_link({local, ?MODULE}, ?MODULE, []).

-spec init([]) -> {ok, {supervisor:sup_flags(), [supervisor:child_spec()]}}.
init([]) ->
    Flags = #{strategy => one_for_one, intensity => 5, period => 10},
    Children = [
        task_sup_spec(),
        gold_store:child_spec([]),
        gold_binance_ws:child_spec([]),
        gold_scheduler:child_spec([]),
        listener_spec()
    ],
    {ok, {Flags, Children}}.

task_sup_spec() ->
    #{
        id => gold_task_sup,
        start => {gold_task_sup, start_link, []},
        restart => permanent,
        type => supervisor
    }.

listener_spec() ->
    Port = gold_price:env(port, 8080),

    TransOpts = #{socket_opts => [{ip, {127, 0, 0, 1}}, {port, Port}]},
    ProtoOpts = #{env => #{dispatch => gold_web:dispatch()}},

    ranch:child_spec(gold_http, ranch_tcp, TransOpts, cowboy_clear, ProtoOpts).
