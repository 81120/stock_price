(** SQLite-backed storage of fetched quotes. *)

open! Core

(** A handle to an open SQLite database storing quotes. *)
type t

(** [create ~path ()] opens (creating if necessary) the SQLite database at
    [path] and makes sure the [gold_quotes] table exists. *)
val create : path:string -> ?busy_timeout_ms:int -> unit -> t Or_error.t

(** [close t] closes the underlying database handle. *)
val close : t -> unit

(** [insert t quote ~fetched_at ?vel ?acc ()] appends [quote] to the
    [gold_quotes] table, recording [fetched_at] (milliseconds since the Unix
    epoch) alongside it, and optionally the precomputed first/second
    derivatives of the price ([vel], [acc]). *)
val insert
  :  t
  -> Quote.t
  -> fetched_at:int
  -> ?vel:float
  -> ?acc:float
  -> unit
  -> unit Or_error.t

(** A stored quote together with the time (milliseconds since the Unix epoch)
    at which it was fetched, and the optional precomputed first ([vel]) and
    second ([acc]) derivatives of the price. *)
type sample =
  { quote : Quote.t
  ; fetched_at : int
  ; vel : float option
  ; acc : float option
  }

(** [recent t ~code ~limit ?since ()] returns up to [limit] most recently
    stored samples for [code] in chronological order. When [since] is
    supplied, only samples fetched at or after [since] (milliseconds since
    the Unix epoch) are returned. *)
val recent : t -> code:string -> limit:int -> ?since:int -> unit -> sample list Or_error.t
