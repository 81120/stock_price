-module(gold_scheduler).
-moduledoc "Interval scheduler that triggers configured MFAs in gold_jobs.".

-behaviour(gen_server).

-export([start_link/1, child_spec/1]).

-export([init/1, handle_info/2, handle_call/3, handle_cast/2]).

-define(NAME, ?MODULE).

-spec start_link(list()) -> {ok, pid()} | {error, term()}.
start_link(Opts) ->
    gen_server:start_link({local, ?NAME}, ?MODULE, Opts, []).

-spec child_spec(list()) -> supervisor:child_spec().
child_spec(Opts) ->
    #{
        id => ?MODULE,
        start => {?MODULE, start_link, [Opts]},
        restart => permanent,
        type => worker
    }.

-spec init(list()) -> {ok, map()}.
init(Opts) ->
    Jobs = proplists:get_value(
        jobs, Opts, gold_price:env(scheduler_jobs, [])
    ),
    Indexed = lists:zip(lists:seq(1, length(Jobs)), Jobs),
    {ok, start_timers(Indexed)}.

-spec handle_info(term(), map()) -> {noreply, map()}.
handle_info({tick, Index}, State) ->
    case maps:find(Index, State) of
        {ok, {Interval, {M, F, A}, _OldTRef}} ->
            {ok, _Pid} = gold_task_sup:run(M, F, A),
            Job = {M, F, A},
            {noreply, State#{
                Index => {Interval, Job, next_tick(Index, Interval)}
            }};
        error ->
            {noreply, State}
    end;
handle_info(_Info, State) ->
    {noreply, State}.

-spec handle_call(term(), gen_server:from(), map()) ->
    {reply, {error, unknown_call}, map()}.
handle_call(_Request, _From, State) ->
    {reply, {error, unknown_call}, State}.

-spec handle_cast(term(), map()) -> {noreply, map()}.
handle_cast(_Request, State) ->
    {noreply, State}.

start_timers(Indexed) ->
    maps:from_list([
        {Index,
            {Interval, Job, erlang:send_after(Interval, self(), {tick, Index})}}
     || {Index, {Interval, Job}} <- Indexed
    ]).

next_tick(Index, Interval) ->
    erlang:send_after(Interval, self(), {tick, Index}).
