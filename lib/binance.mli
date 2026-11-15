(** Binance public market-data REST API (HTTPS). *)

open! Core

(** [fetch_klines ~client ~symbol ~ival ~start_time ~end_time ~now_ms] returns
    one page of klines from the Binance public REST API, in chronological
    order. [start_time]/[end_time] are millisecond timestamps; [start_time]
    must fall on an [ival] boundary. Raises on network, HTTP, or parse
    errors; returns [Ok] with fewer rows than the page limit at the end of
    the available history. *)
val fetch_klines
  :  client:Cohttp_eio.Client.t
  -> symbol:string
  -> ival:string
  -> start_time:int
  -> end_time:int
  -> now_ms:int
  -> Store.kline list Or_error.t

(** [backfill ~client ~db ~symbol ~ival ~from ~now_ms] fetches missing klines
    (from [from] up to now, one page at a time) and stores them, returning
    the number of stored klines. Only the most recent 3 days are fetched,
    regardless of [from]. Any [Store] failure aborts the backfill and
    returns the error. *)
val backfill
  :  client:Cohttp_eio.Client.t
  -> db:Store.t
  -> symbol:string
  -> ival:string
  -> from:int
  -> now_ms:int
  -> int Or_error.t

(** [parse_ws_kline data ~ival] converts the payload of a Binance [kline]
    WebSocket event into a kline, or [None] if [data] is not a kline event of
    interval [ival]. The symbol ([s]) and interval ([i]) come from the event
    itself, so a combined stream carrying several symbols can be parsed with
    one call. *)
val parse_ws_kline : Yojson.Basic.t -> ival:string -> Store.kline option
