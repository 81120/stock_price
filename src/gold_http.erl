-module(gold_http).
-moduledoc "Shared httpc helpers and TLS options.".

-export([get/2, get/3, tls_opts/1]).

-define(TIMEOUT, 15000).

get(Url, Headers) ->
    get(Url, Headers, []).

get(Url, Headers, ExtraOpts) ->
    HttpOptions = [
        {timeout, ?TIMEOUT},
        {autoredirect, true}
        | ExtraOpts
    ],

    case
        httpc:request(get, {Url, Headers}, HttpOptions, [{body_format, binary}])
    of
        {ok, {{_Version, Status, _Phrase}, _Headers, Body}} ->
            {ok, Status, Body};
        {error, Reason} ->
            {error, Reason}
    end.

tls_opts(Host) ->
    [
        {cacerts, public_key:cacerts_get()},
        {verify, verify_peer},
        {depth, 3},
        {customize_hostname_check, [
            {match_fun, public_key:pkix_verify_hostname_match_fun(https)}
        ]},
        {server_name_indication, Host}
    ].
