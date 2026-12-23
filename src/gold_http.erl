-module(gold_http).
-moduledoc "Shared httpc helpers and TLS options.".

-export([get/2, get/3, tls_opts/1, cacerts/0]).

-define(TIMEOUT, 15000).
-define(CACERTS_KEY, {?MODULE, cacerts}).

-spec get(iodata(), [{string(), string()}]) ->
    {ok, non_neg_integer(), binary()} | {error, term()}.
get(Url, Headers) ->
    get(Url, Headers, []).

-spec get(iodata(), [{string(), string()}], list()) ->
    {ok, non_neg_integer(), binary()} | {error, term()}.
get(Url, Headers, ExtraOpts) ->
    HttpOptions = [
        {timeout, ?TIMEOUT},
        {autoredirect, true}
        | ExtraOpts
    ],

    case
        httpc:request(get, {Url, Headers}, HttpOptions, [{body_format, binary}])
    of
        {ok, {{_Version, Status, _Phrase}, _Headers, Body}} when
            is_binary(Body)
        ->
            {ok, Status, Body};
        {ok, {{_Version, Status, _Phrase}, _Headers, _Body}} ->
            {error, {http, Status}};
        {error, Reason} ->
            {error, Reason}
    end.

-spec cacerts() -> dynamic().
cacerts() ->
    case persistent_term:get(?CACERTS_KEY, undefined) of
        undefined ->
            Certs = public_key:cacerts_get(),
            persistent_term:put(?CACERTS_KEY, Certs),
            Certs;
        Certs ->
            Certs
    end.

-spec tls_opts(binary() | string()) -> [ssl:tls_client_option()].
tls_opts(Host) ->
    [
        {cacerts, cacerts()},
        {verify, verify_peer},
        {depth, 3},
        {customize_hostname_check, [
            {match_fun, public_key:pkix_verify_hostname_match_fun(https)}
        ]},
        {server_name_indication, hostname(Host)}
    ].

hostname(Host) when is_binary(Host) ->
    binary_to_list(Host);
hostname(Host) ->
    Host.
