-module(gold_types).
-moduledoc "Shared domain records for quotes, klines, and premium snapshots.".

-export([ensure_loaded/0]).

-export_type([quote/0, kline/0, premium/0]).

-export_record([quote, kline, premium]).

-record #quote{
    code,
    show_name,
    unit,
    time,
    open_today,
    close_yesterday,
    highest_today,
    lowest_today,
    current_price,
    price_delta,
    price_delta_ratio
}.

-record #kline{
    symbol,
    ival,
    open_time,
    close_time,
    o,
    h,
    l,
    c,
    base_volume,
    quote_volume,
    trades,
    taker_buy_base,
    taker_buy_quote,
    closed
}.

-record #premium{
    t,
    xaut,
    spot,
    premium,
    premium_pct
}.

-type quote() :: #quote{}.
-type kline() :: #kline{}.
-type premium() :: #premium{}.

-spec ensure_loaded() -> ok.
ensure_loaded() ->
    ok.
