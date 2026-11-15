(** Parsing of the upstream quote API's JSONP response into {!t} values. *)

open Core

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

let preview (json : Yojson.Basic.t) : string =
  let s = Yojson.Basic.to_string json in
  String.prefix s 80
;;

(* Accept strings and bare numbers: the upstream API usually returns prices as
   JSON strings, but be tolerant if it ever returns numbers. *)
let string_field ~key (json : Yojson.Basic.t) : string =
  match Yojson.Basic.Util.member key json with
  | `String s -> s
  | `Int n -> Int.to_string n
  | `Float f -> Float.to_string f
  | other ->
    raise (Failure (sprintf "field %s: expected a string, got %s" key (preview other)))
;;

let int_field ~key (json : Yojson.Basic.t) : int =
  match Yojson.Basic.Util.member key json with
  | `Int n -> n
  | `Float f -> Float.to_int f
  | other ->
    raise (Failure (sprintf "field %s: expected an integer, got %s" key (preview other)))
;;

(* The endpoint answers with a JSONP-ish wrapper:
     var quote_json = {"JO_92233":{...},...}
   Strip the wrapper and any trailing semicolon, then decode. *)
let wrapper = "var quote_json = "

let unwrap (body : string) : string =
  let body = String.strip body in
  let body =
    if String.is_prefix body ~prefix:wrapper
    then String.drop_prefix body (String.length wrapper) |> String.strip
    else body
  in
  if String.is_suffix body ~suffix:";"
  then String.drop_suffix body 1 |> String.strip
  else body
;;

let of_json ~code (json : Yojson.Basic.t) : t =
  match Yojson.Basic.Util.member code json with
  | `Null -> raise (Failure (sprintf "no data for code %s" code))
  | inner ->
    { code
    ; show_name = string_field ~key:"showName" inner
    ; unit_ = string_field ~key:"unit" inner
    ; time = int_field ~key:"time" inner
    ; open_today = string_field ~key:"q1" inner
    ; close_yesterday = string_field ~key:"q2" inner
    ; highest_today = string_field ~key:"q3" inner
    ; lowest_today = string_field ~key:"q4" inner
    ; current_price = string_field ~key:"q5" inner
    ; price_delta = string_field ~key:"q70" inner
    ; price_delta_ratio = string_field ~key:"q80" inner
    }
;;

let of_body ~code (body : string) : t Or_error.t =
  Or_error.tag_arg
    (Or_error.try_with (fun () -> of_json ~code (Yojson.Basic.from_string (unwrap body))))
    "Quote.of_body"
    (code, body)
    [%sexp_of: string * string]
;;
