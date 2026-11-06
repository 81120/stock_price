(** Parsing of the upstream quote API's JSONP response into {!t} values. *)

open! Core

(** A live quote as reported by the upstream API. Price fields are kept as
    strings exactly as returned by the API. *)
type t =
  { code : string
  ; show_name : string
  ; unit_ : string
  ; time : int (** Quote timestamp, milliseconds since the Unix epoch. *)
  ; open_today : string
  ; close_yesterday : string
  ; highest_today : string
  ; lowest_today : string
  ; current_price : string
  ; price_delta : string
  ; price_delta_ratio : string
  }
[@@deriving sexp]

(** [of_body ~code body] parses the JSONP response [body] into a quote for
    [code].

    Returns [Error] if [body] is not valid JSON, contains no entry for [code],
    or the entry is missing any expected field. *)
val of_body : code:string -> string -> t Or_error.t
