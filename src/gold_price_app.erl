-module(gold_price_app).
-moduledoc "Application entry point: cowboy listener plus supervision tree.".

-behaviour(application).

-export([start/2, stop/1]).

start(_Type, _Args) ->
    {module, _} = code:ensure_loaded(gold_types),
    Dispatch = cowboy_router:compile([
        {'_', [
            {"/", gold_web, index},
            {"/api/quotes", gold_web, quotes},
            {"/api/klines", gold_web, klines},
            {"/api/premium", gold_web, premium},
            {'_', gold_web, not_found}
        ]}
    ]),
    {ok, _} = cowboy:start_clear(
        gold_http,
        [{ip, {127, 0, 0, 1}}, {port, gold_price:env(port, 8080)}],
        #{env => #{dispatch => Dispatch}}
    ),
    gold_sup:start_link().

stop(_State) ->
    ok = cowboy:stop_listener(gold_http).
