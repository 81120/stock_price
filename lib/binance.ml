(** Binance public market-data REST API (HTTPS, market data only — no API
    key required). *)

open Core
open Eio.Std

(* Binance market-data-only host; mirrors [api.binance.com] for public
   endpoints without requiring API key access. *)
let base_host = "data-api.binance.vision"
let page_limit = 1000

let url ~symbol ~ival ~start_time ~end_time : string =
  Uri.make
    ~scheme:"https"
    ~host:base_host
    ~path:"/api/v3/klines"
    ~query:
      [ "symbol", [ symbol ]
      ; "interval", [ ival ]
      ; "startTime", [ Int.to_string start_time ]
      ; "endTime", [ Int.to_string end_time ]
      ; "limit", [ Int.to_string page_limit ]
      ]
    ()
  |> Uri.to_string
;;

(* Binance encodes numbers inconsistently across fields (integers as JSON
   numbers, prices as strings), so accept any of the three spellings.
   Timestamps fit comfortably in an OCaml int. *)
let num (json : Yojson.Basic.t) : float =
  match json with
  | `Int i -> Float.of_int i
  | `Float f -> f
  | `String s ->
    (match Float.of_string_opt s with
     | Some f -> f
     | None ->
       raise_s [%message "binance: not a number" ~json:(Yojson.Basic.to_string json)])
  | _ -> raise_s [%message "binance: not a number" ~json:(Yojson.Basic.to_string json)]
;;

let int_of_num (json : Yojson.Basic.t) : int =
  Option.value ~default:0 (Int64.to_int (Int64.of_float (num json)))
;;

let parse_kline
      (json : Yojson.Basic.t)
      ~(symbol : string)
      ~(ival : string)
      ~(now_ms : int)
  : Store.kline
  =
  match json with
  | `List
      [ open_time
      ; o
      ; h
      ; l
      ; c
      ; base_volume
      ; close_time
      ; quote_volume
      ; trades
      ; taker_buy_base
      ; taker_buy_quote
      ; _ign
      ] ->
    let open_time = int_of_num open_time in
    let close_time = int_of_num close_time in
    { Store.symbol
    ; ival
    ; open_time
    ; close_time
    ; o = num o
    ; h = num h
    ; l = num l
    ; c = num c
    ; base_volume = num base_volume
    ; quote_volume = num quote_volume
    ; trades = int_of_num trades
    ; taker_buy_base = num taker_buy_base
    ; taker_buy_quote = num taker_buy_quote
    ; closed = close_time < now_ms
    }
  | _ -> raise_s [%message "binance: malformed kline" ~json:(Yojson.Basic.to_string json)]
;;

(* [assoc json name] extracts a field from a JSON object, if [json] is an
   object containing [name]. *)
let assoc (json : Yojson.Basic.t) (name : string) : Yojson.Basic.t option =
  match json with
  | `Assoc fields -> List.Assoc.find fields ~equal:String.equal name
  | _ -> None
;;

(* [parse_ws_kline data ~ival] converts the payload of a Binance [kline]
   WebSocket event into a kline, or [None] if [data] is not a kline event of
   interval [ival]. The symbol ([s]) and interval ([i]) come from the event
   itself: a combined stream multiplexes several symbols through one
   connection, so the caller cannot know them. The event's [x] flag decides
   whether the candle has closed. *)
let parse_ws_kline (data : Yojson.Basic.t) ~(ival : string) : Store.kline option =
  match assoc data "e", assoc data "s", assoc data "k" with
  | Some (`String "kline"), Some (`String symbol), Some k ->
    (match
       ( assoc k "i"
       , assoc k "t"
       , assoc k "T"
       , assoc k "o"
       , assoc k "h"
       , assoc k "l"
       , assoc k "c"
       , assoc k "v"
       , assoc k "q"
       , assoc k "n"
       , assoc k "V"
       , assoc k "Q"
       , assoc k "x" )
     with
     | ( Some (`String event_ival)
       , Some (`Int open_time)
       , Some (`Int close_time)
       , Some o
       , Some h
       , Some l
       , Some c
       , Some v
       , Some q
       , Some (`Int trades)
       , Some vb
       , Some vq
       , Some (`Bool closed) )
       when String.equal event_ival ival ->
       Some
         { Store.symbol
         ; ival
         ; open_time
         ; close_time
         ; o = num o
         ; h = num h
         ; l = num l
         ; c = num c
         ; base_volume = num v
         ; quote_volume = num q
         ; trades
         ; taker_buy_base = num vb
         ; taker_buy_quote = num vq
         ; closed
         }
     | _ -> None)
  | _ -> None
;;

(* Each call runs on its own switch, so the underlying TLS connection is
   closed as soon as the response has been consumed. *)
let fetch_klines
      ~(client : Cohttp_eio.Client.t)
      ~symbol
      ~ival
      ~start_time
      ~end_time
      ~now_ms
  : Store.kline list Or_error.t
  =
  Or_error.tag_arg
    (Switch.run (fun sw ->
       match
         Cohttp_eio.Client.get
           ~sw
           client
           (Uri.of_string (url ~symbol ~ival ~start_time ~end_time))
       with
       | exception exn -> Or_error.of_exn exn
       | resp, body ->
         (match resp |> Http.Response.status |> Http.Status.to_int with
          | 200 ->
            (match
               Eio.Buf_read.parse_exn ~max_size:Int.max_value Eio.Buf_read.take_all body
             with
             | exception exn -> Or_error.of_exn exn
             | body ->
               (match Yojson.Basic.from_string body with
                | exception exn -> Or_error.of_exn exn
                | `List rows ->
                  (try
                     Ok
                       (List.map rows ~f:(fun row ->
                          parse_kline row ~symbol ~ival ~now_ms))
                   with
                   | exn -> Or_error.of_exn exn)
                | _ -> Or_error.errorf "binance: expected kline array"))
          | status ->
            Or_error.errorf
              "unexpected HTTP status %d from %s"
              status
              (url ~symbol ~ival ~start_time ~end_time))))
    "Binance.fetch_klines"
    (symbol, ival, start_time, end_time)
    [%sexp_of: string * string * int * int]
;;

(* [backfill] pulls history page by page. Each page starts at [from] (or one
   interval past the newest stored kline) and advances by the returned rows;
   a short page means the request reached the present. *)
let backfill ~(client : Cohttp_eio.Client.t) ~(db : Store.t) ~symbol ~ival ~from ~now_ms
  : int Or_error.t
  =
  let rec loop ~start ~acc =
    (* Resume from the oldest kline still flagged open: a candle whose close
       event was lost (stream died mid-candle) keeps stale OHLCV and [closed =
       0], so it must be re-fetched. The upsert is idempotent, and re-fetching
       the newest candle is harmless. *)
    let start =
      match Store.oldest_unclosed_kline_open_time db ~symbol ~ival () with
      | Error e -> raise (Error.to_exn e)
      | Ok (Some oldest_unclosed) -> Int.max start oldest_unclosed
      | Ok None ->
        (match Store.latest_kline_open_time db ~symbol ~ival () with
         | Error e -> raise (Error.to_exn e)
         | Ok (Some latest) -> Int.max start latest
         | Ok None -> start)
    in
    if start > now_ms
    then Ok acc
    else (
      match
        fetch_klines ~client ~symbol ~ival ~start_time:start ~end_time:now_ms ~now_ms
      with
      | Error e -> Error e
      | Ok [] -> Ok acc
      | Ok page ->
        let page = List.filter page ~f:(fun k -> k.Store.open_time >= start) in
        (match page with
         | [] -> Ok acc
         | klines ->
           let last = List.last_exn klines in
           (match Store.upsert_klines db klines ~now_ms with
            | Error e -> Error e
            | Ok () ->
              if List.length klines < page_limit
              then Ok (acc + List.length klines)
              else
                loop ~start:(last.Store.open_time + 60_000) ~acc:(acc + List.length klines))))
  in
  let from = Int.max from (now_ms - (3 * 24 * 60 * 60 * 1000)) in
  Or_error.tag_arg
    (loop ~start:from ~acc:0)
    "Binance.backfill"
    (symbol, ival, from)
    [%sexp_of: string * string * int]
;;
