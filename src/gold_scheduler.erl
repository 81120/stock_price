-module(gold_scheduler).
-moduledoc "Interval scheduler that triggers configured MFAs in gold_jobs.".

-behaviour(gen_server).

-export([start_link/1, child_spec/1]).

-export([init/1, handle_info/2, handle_call/3, handle_cast/2]).

-define(NAME, ?MODULE).

start_link(Jobs) ->
    gen_server:start_link({local, ?NAME}, ?MODULE, Jobs, []).

child_spec(_Opts) ->
    #{
        id => ?MODULE,
        start => {?MODULE, start_link, [jobs()]},
        restart => permanent,
        type => worker
    }.

jobs() ->
    gold_price:env(scheduler_jobs, []).

init(Jobs) ->
    Indexed = lists:zip(lists:seq(1, length(Jobs)), Jobs),
    {ok, start_timers(Indexed)}.

handle_info({tick, Index}, State) ->
    case maps:find(Index, State) of
        {ok, {Interval, Job, _OldTRef}} ->
            run(Job),
            {noreply, State#{
                Index => {Interval, Job, next_tick(Index, Interval)}
            }};
        error ->
            {noreply, State}
    end;
handle_info(_Info, State) ->
    {noreply, State}.

handle_call(_Request, _From, State) ->
    {reply, {error, unknown_call}, State}.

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

run({M, F, A}) ->
    spawn(fun() -> run_job(M, F, A) end).

run_job(M, F, A) ->
    try erlang:apply(M, F, A) of
        ok ->
            ok;
        {ok, _} ->
            ok;
        Result ->
            log_warning(M, F, A, Result)
    catch
        C:R:_S ->
            log_crash(M, F, A, C, R)
    end.

log_warning(M, F, A, Result) ->
    logger:warning("job ~p:~p/~p returned ~p", [M, F, length(A), Result]).

log_crash(M, F, A, C, R) ->
    logger:warning("job ~p:~p/~p crashed: ~p:~p", [M, F, length(A), C, R]).
