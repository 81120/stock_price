open! Core

type t

val create : path:string -> ?busy_timeout_ms:int -> unit -> t Or_error.t
val close : t -> unit
val insert : t -> Quote.t -> fetched_at:int -> unit -> unit Or_error.t

type sample =
  { quote : Quote.t
  ; fetched_at : int
  }

val recent
  :  t
  -> code:string
  -> points:int
  -> ?since:int
  -> unit
  -> sample list Or_error.t

type kline =
  { symbol : string
  ; ival : string
  ; open_time : int
  ; close_time : int
  ; o : float
  ; h : float
  ; l : float
  ; c : float
  ; base_volume : float
  ; quote_volume : float
  ; trades : int
  ; taker_buy_base : float
  ; taker_buy_quote : float
  ; closed : bool
  }

val upsert_klines : t -> kline list -> now_ms:int -> unit Or_error.t

val klines
  :  t
  -> symbol:string
  -> ival:string
  -> points:int
  -> ?since:int
  -> unit
  -> kline list Or_error.t

val latest_kline_open_time
  :  t
  -> symbol:string
  -> ival:string
  -> unit
  -> int option Or_error.t

val oldest_unclosed_kline_open_time
  :  t
  -> symbol:string
  -> ival:string
  -> unit
  -> int option Or_error.t

val latest_kline_close
  :  t
  -> symbol:string
  -> ival:string
  -> unit
  -> float option Or_error.t

type premium =
  { t : int
  ; xaut : float
  ; spot : float
  ; premium : float
  ; premium_pct : float
  }

val insert_premium : t -> premium -> unit Or_error.t
val premiums : t -> points:int -> ?since:int -> unit -> premium list Or_error.t
val latest_spot_price : t -> unit -> float option Or_error.t
