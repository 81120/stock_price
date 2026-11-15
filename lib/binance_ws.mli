(** Live Binance kline stream over WebSocket, with REST catch-up. *)

open! Core

(** [run ~net ~clock ~tls ~client ~db ~symbols ()] keeps [db] up to date with
    the 1-minute kline streams of all [symbols]: it backfills the last 3 days
    of each symbol over REST, then maintains one combined WebSocket to
    [wss://data-stream.binance.vision/stream?streams=<s1>@kline_1m/...],
    upserting every kline event (each event carries its own symbol). The
    connection is re-established with exponential backoff (and a REST catch-up
    of every symbol on every reconnect); after repeated failures it falls back
    to REST polling every 10 seconds while still retrying. Errors are reported
    on stderr; never returns. With no symbols, returns immediately. *)
val run
  :  net:[> [> `Generic ] Eio.Net.ty ] Eio.Net.t
  -> clock:float Eio.Time.clock_ty Eio.Std.r
  -> tls:Tls.Config.client
  -> client:Cohttp_eio.Client.t
  -> db:Store.t
  -> symbols:string list
  -> unit
  -> unit
