-module(gold_fetcher).
-moduledoc "Fetch spot gold quotes from the upstream quote API used by cngold.org.".

-export([fetch_quote/1]).

-define(REFERER, "https://www.cngold.org/").
-define(HOST, "api.jijinhao.com").
-define(PATH, "/quoteCenter/realTime.htm").

fetch_quote(Code) when is_binary(Code) ->
    Now = os:system_time(millisecond),

    Url = io_lib:format(
        "http://~s~s?codes=~s&isClc=true&_=~b",
        [?HOST, ?PATH, Code, Now]
    ),

    case gold_http:get(Url, [{"referer", ?REFERER}]) of
        {ok, 200, Body} when is_binary(Body) ->
            {ok, gold_quote:from_body(Body, Code)};
        {ok, Status, _Body} ->
            {error, {http, Status}};
        {error, Reason} ->
            {error, Reason}
    end.
