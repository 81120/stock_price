-module(gold_task).
-moduledoc "Runs one {M, F, A} task and logs failures.".

-behaviour(gen_server).

-export([start_link/3]).

-export([init/1, handle_continue/2, handle_call/3, handle_cast/2]).

-spec start_link(module(), atom(), [term()]) ->
    {ok, pid()} | ignore | {error, term()}.
start_link(M, F, A) ->
    gen_server:start_link(?MODULE, {M, F, A}, []).

-spec init({module(), atom(), [term()]}) ->
    {ok, {module(), atom(), [term()]}, {continue, run}}.
init(Job) ->
    {ok, Job, {continue, run}}.

-spec handle_continue(run, {module(), atom(), [term()]}) ->
    {stop, normal, {module(), atom(), [term()]}}.
handle_continue(run, {M, F, A} = State) ->
    run(M, F, A),
    {stop, normal, State}.

-spec handle_call(term(), gen_server:from(), term()) ->
    {reply, {error, unknown_call}, term()}.
handle_call(_Request, _From, State) ->
    {reply, {error, unknown_call}, State}.

-spec handle_cast(term(), term()) -> {noreply, term()}.
handle_cast(_Request, State) ->
    {noreply, State}.

run(M, F, A) ->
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
    logger:warning("task ~p:~p/~p returned ~p", [M, F, length(A), Result]).

log_crash(M, F, A, C, R) ->
    logger:warning("task ~p:~p/~p crashed: ~p:~p", [M, F, length(A), C, R]).
