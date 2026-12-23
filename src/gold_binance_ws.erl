-module(gold_binance_ws).
-moduledoc "Stream Binance 1-minute klines with REST catch-up and fallback polling.".

-behaviour(gen_server).

-import_record(gold_types, [kline]).

-export([start_link/1, child_spec/1, stream_path/1, catch_up/1, rest_fallback/1]).

-export([init/1, handle_info/2, handle_call/3, handle_cast/2]).

-define(NAME, ?MODULE).

-define(FALLBACK_AFTER, 5).
-define(REST_POLL_MS, 10000).
-define(REST_POLL_ROUNDS, 6).
-define(BACKOFF_CAP_MS, 60000).
-define(BACKFILL_MS, 3 * 24 * 60 * 60 * 1000).

-record #state{
    symbols :: [binary()],
    ival :: binary(),
    failures = 0 :: non_neg_integer(),
    conn = undefined :: pid() | undefined
}.

-type state() :: #state{}.

-spec start_link(list()) -> {ok, pid()} | ignore | {error, term()}.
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

-spec stream_path([binary()]) -> binary().
stream_path(Symbols) ->
    Streams = lists:join(
        <<"/">>,
        [<<(string:lowercase(S))/binary, "@kline_1m">> || S <- Symbols]
    ),

    iolist_to_binary(["/stream?streams=", Streams]).

-spec init(list()) -> {ok, state()}.
init(Opts) ->
    Symbols = proplists:get_value(
        symbols, Opts, gold_price:env(kline_symbols)
    ),
    Ival = proplists:get_value(
        ival, Opts, gold_price:env(kline_ival, <<"1m">>)
    ),

    self() ! connect,

    {ok, #state{symbols = Symbols, ival = Ival}}.

-spec handle_info(term(), state()) -> {noreply, state()}.
handle_info(connect, State) ->
    {noreply, open_conn(State)};
handle_info({gun_up, Conn, _Protocol}, #state{conn = Conn} = State) when
    is_pid(Conn)
->
    Path = stream_path(State#state.symbols),
    _ = gun:ws_upgrade(Conn, Path),
    {noreply, State};
handle_info(
    {gun_upgrade, Conn, _StreamRef, _Protocols, _Headers},
    #state{conn = Conn} = State
) ->
    start_catch_up(State),
    {noreply, State#state{failures = 0}};
handle_info(
    {gun_response, Conn, _StreamRef, _Status, _Headers},
    #state{conn = Conn} = State
) ->
    {noreply, handle_failure(State)};
handle_info(
    {gun_error, Conn, _StreamRef, _Reason}, #state{conn = Conn} = State
) ->
    {noreply, handle_failure(State)};
handle_info(
    {gun_ws, Conn, _StreamRef, {text, Msg}}, #state{conn = Conn} = State
) ->
    handle_text(Msg, State#state.ival),
    {noreply, State};
handle_info({gun_ws, _Conn, _StreamRef, _Frame}, State) ->
    {noreply, State};
handle_info(
    {gun_down, Conn, _Protocol, _Reason, _Killed, _Unprocessed},
    #state{conn = Conn} = State
) ->
    {noreply, handle_failure(State)};
handle_info(_Info, State) ->
    {noreply, State}.

-spec handle_call(term(), gen_server:from(), state()) ->
    {reply, {error, unknown_call}, state()}.
handle_call(_Request, _From, State) ->
    {reply, {error, unknown_call}, State}.

-spec handle_cast(term(), state()) -> {noreply, state()}.
handle_cast(_Request, State) ->
    {noreply, State}.

handle_text(Msg, Ival) ->
    try
        maybe
            #{<<"data">> := Data} ?= json:decode(Msg),
            true ?= is_map(Data),
            #kline{} = Kline ?= gold_binance:parse_ws_kline(Data, Ival),
            _ = gold_store:upsert_klines(
                [Kline],
                os:system_time(millisecond)
            ),
            ok
        else
            _ -> ok
        end
    catch
        _C:_R:_S ->
            logger:warning("binance: undecodable ws message")
    end.

open_conn(State) ->
    Host = gold_price:env(binance_ws_host, <<"data-stream.binance.vision">>),

    Opts = #{
        transport => ssl,
        tls_opts => gold_http:tls_opts(Host),
        protocols => [http],
        retry => 0
    },

    case gun:open(binary_to_list(Host), 443, Opts) of
        {ok, Conn} ->
            State#state{conn = Conn};
        {error, Reason} ->
            logger:warning("binance: ws connect failed: ~p", [Reason]),
            handle_failure(State#state{conn = undefined})
    end.

start_catch_up(State) ->
    {ok, _Pid} = gold_task_sup:run(?MODULE, catch_up, [
        State#state.symbols
    ]),
    ok.

handle_failure(State0) ->
    close_conn(State0#state.conn),
    Failures = State0#state.failures + 1,

    case Failures >= ?FALLBACK_AFTER of
        true ->
            logger:warning(
                "binance: stream failed ~b times, falling back to REST polling",
                [?FALLBACK_AFTER]
            ),

            {ok, _Pid} = gold_task_sup:run(?MODULE, rest_fallback, [self()]),

            State0#state{conn = undefined, failures = 0};
        false ->
            Backoff = min(
                ?BACKOFF_CAP_MS, 1000 * (1 bsl (Failures - 1))
            ),
            erlang:send_after(Backoff, self(), connect),

            State0#state{conn = undefined, failures = Failures}
    end.

close_conn(undefined) ->
    ok;
close_conn(Conn) ->
    try
        gun:close(Conn),
        gun:flush(Conn)
    catch
        _C:_R:_S -> ok
    end.

-spec rest_fallback(pid()) -> ok.
rest_fallback(WsPid) ->
    rest_fallback_rounds(WsPid, ?REST_POLL_ROUNDS).

rest_fallback_rounds(WsPid, 0) ->
    WsPid ! connect,
    ok;
rest_fallback_rounds(WsPid, Rounds) ->
    timer:sleep(?REST_POLL_MS),
    catch_up(symbols_env()),
    rest_fallback_rounds(WsPid, Rounds - 1).

-spec catch_up([binary()]) -> ok.
catch_up(Symbols) ->
    Now = os:system_time(millisecond),
    From = Now - ?BACKFILL_MS,

    lists:foreach(
        fun(Symbol) ->
            catch_up_symbol(Symbol, Now, From)
        end,
        Symbols
    ).

catch_up_symbol(Symbol, Now, From) ->
    Ival = gold_price:env(kline_ival, <<"1m">>),

    try
        case gold_binance:backfill(Symbol, Ival, From, Now) of
            {ok, _Count} ->
                ok;
            {error, Reason} ->
                logger:warning("binance: ~s catch-up failed: ~p", [
                    Symbol, Reason
                ])
        end
    catch
        C:R:_S ->
            logger:warning("binance: ~s catch-up crashed: ~p:~p", [Symbol, C, R]),
            ok
    end.

symbols_env() ->
    gold_price:env(kline_symbols).
