open! Core

val fetch_klines
  :  client:Cohttp_eio.Client.t
  -> symbol:string
  -> ival:string
  -> start_time:int
  -> end_time:int
  -> now_ms:int
  -> Store.kline list Or_error.t

val backfill
  :  client:Cohttp_eio.Client.t
  -> db:Store.t
  -> symbol:string
  -> ival:string
  -> from:int
  -> now_ms:int
  -> int Or_error.t

val parse_ws_kline : Yojson.Basic.t -> ival:string -> Store.kline option
