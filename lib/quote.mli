open! Core

type t =
  { code : string
  ; show_name : string
  ; unit_ : string
  ; time : int
  ; open_today : string
  ; close_yesterday : string
  ; highest_today : string
  ; lowest_today : string
  ; current_price : string
  ; price_delta : string
  ; price_delta_ratio : string
  }
[@@deriving sexp]

val of_body : code:string -> string -> t Or_error.t
