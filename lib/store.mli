(** SQLite-backed storage of fetched quotes. *)

open! Core

(** A handle to an open SQLite database storing quotes. *)
type t

(** [create ~path ()] opens (creating if necessary) the SQLite database at
    [path] and makes sure the [gold_quotes] table exists. *)
val create : path:string -> ?busy_timeout_ms:int -> unit -> t Or_error.t

(** [close t] closes the underlying database handle. *)
val close : t -> unit

(** [insert t quote ~fetched_at ()] appends [quote] to the [gold_quotes]
    table, recording [fetched_at] (milliseconds since the Unix epoch)
    alongside it. *)
val insert : t -> Quote.t -> fetched_at:int -> unit -> unit Or_error.t

(** A stored quote together with the time (milliseconds since the Unix epoch)
    at which it was fetched. *)
type sample =
  { quote : Quote.t
  ; fetched_at : int
  }

(** [recent t ~code ~limit ?since ()] returns up to [limit] most recently
    stored samples for [code] in chronological order. When [since] is
    supplied, only samples fetched at or after [since] (milliseconds since
    the Unix epoch) are returned. *)
val recent : t -> code:string -> limit:int -> ?since:int -> unit -> sample list Or_error.t

(** {1 Binance klines} *)

(** A Binance kline (candlestick). [open_time]/[close_time] are milliseconds
    since the Unix epoch; [closed] is [false] while the candle is still being
    written by the exchange. *)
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

(** [upsert_klines t klines ~now_ms] inserts or refreshes each kline, keyed by
    (symbol, ival, open_time). The still-open candle is rewritten in place. *)
val upsert_klines : t -> kline list -> now_ms:int -> unit Or_error.t

(** [klines t ~symbol ~ival ~limit ?since ()] returns up to [limit] klines in
    chronological order. When [since] is supplied, only klines whose open time
    is at or after [since] (milliseconds since the Unix epoch) are returned. *)
val klines
  :  t
  -> symbol:string
  -> ival:string
  -> limit:int
  -> ?since:int
  -> unit
  -> kline list Or_error.t

(** [latest_kline_open_time t ~symbol ~ival ()] is the newest stored open
    time, if any kline is stored at all. *)
val latest_kline_open_time
  :  t
  -> symbol:string
  -> ival:string
  -> unit
  -> int option Or_error.t

(** [oldest_unclosed_kline_open_time t ~symbol ~ival ()] is the open time of
    the oldest stored kline still flagged open, if any. A kline that missed its
    WebSocket close event stays flagged open; re-fetching from this point
    heals it. *)
val oldest_unclosed_kline_open_time
  :  t
  -> symbol:string
  -> ival:string
  -> unit
  -> int option Or_error.t

(** [latest_kline_close t ~symbol ~ival ()] is the closing price of the newest
    stored kline, if any. *)
val latest_kline_close
  :  t
  -> symbol:string
  -> ival:string
  -> unit
  -> float option Or_error.t

(** {1 Premium snapshots} *)

(** A premium snapshot: [t] is milliseconds since the Unix epoch, [premium] is
    [xaut - spot] and [premium_pct] is [premium / spot * 100]. *)
type premium =
  { t : int
  ; xaut : float
  ; spot : float
  ; premium : float
  ; premium_pct : float
  }

(** [insert_premium t p] stores [p], overwriting any snapshot with the same
    timestamp. *)
val insert_premium : t -> premium -> unit Or_error.t

(** [premiums t ~limit ?since ()] returns up to [limit] premium snapshots in
    chronological order. When [since] is supplied, only snapshots at or after
    [since] (milliseconds since the Unix epoch) are returned. *)
val premiums : t -> limit:int -> ?since:int -> unit -> premium list Or_error.t

(** [latest_spot_price t ()] is the most recent spot price parsed from the
    [gold_quotes] table, if any quote is stored. *)
val latest_spot_price : t -> unit -> float option Or_error.t
