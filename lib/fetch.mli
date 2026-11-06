(** Fetching live quotes over HTTP from the upstream gold-quote API. *)

open! Core

(** [fetch ~client ~code ~now_ms] fetches and parses the live quote for
    [code].

    Each call runs on its own switch, so the underlying TCP connection is
    closed as soon as the response has been consumed. Returns [Error] on
    network failures, unexpected HTTP statuses, or unparsable responses. *)
val fetch : client:Cohttp_eio.Client.t -> code:string -> now_ms:int -> Quote.t Or_error.t
