-module(gold_types).
-moduledoc "Shared domain records for quotes, klines, and premium snapshots.".

-export([ensure_loaded/0]).

-export_type([quote/0, kline/0, premium/0, quote_sample/0]).

-export_record([quote, kline, premium, quote_sample]).

-record #quote{
    code :: binary(),
    show_name :: binary(),
    unit :: binary(),
    time :: integer(),
    open_today :: binary(),
    close_yesterday :: binary(),
    highest_today :: binary(),
    lowest_today :: binary(),
    current_price :: binary(),
    price_delta :: binary(),
    price_delta_ratio :: binary()
}.

-record #kline{
    symbol :: binary(),
    ival :: binary(),
    open_time :: integer(),
    close_time :: integer(),
    o :: number(),
    h :: number(),
    l :: number(),
    c :: number(),
    base_volume :: number(),
    quote_volume :: number(),
    trades :: integer(),
    taker_buy_base :: number(),
    taker_buy_quote :: number(),
    closed :: boolean()
}.

-record #premium{
    t :: integer(),
    xaut :: number(),
    spot :: number(),
    premium :: number(),
    premium_pct :: number()
}.

-record #quote_sample{
    quote :: quote(),
    fetched_at :: integer()
}.

-type quote() :: #quote{}.
-type kline() :: #kline{}.
-type premium() :: #premium{}.
-type quote_sample() :: #quote_sample{}.

-spec ensure_loaded() -> ok.
ensure_loaded() ->
    ok.
