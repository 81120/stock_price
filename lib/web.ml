(** A web dashboard showing the changing trend of stored quotes. *)

open Core
open Eio.Std

let default_limit = 500
let max_limit = 10000

(* Parse the [limit] query parameter, clamped to [1, max_limit]. *)
let parse_limit (query : string) : int =
  let limit =
    List.find_map (String.split query ~on:'&') ~f:(fun kv ->
      match String.lsplit2 kv ~on:'=' with
      | Some ("limit", v) -> Int.of_string_opt v
      | _ -> None)
  in
  match limit with
  | Some n when n > 0 -> Int.min n max_limit
  | _ -> default_limit
;;

(* Parse the [since] query parameter as epoch milliseconds, if present. *)
let parse_since (query : string) : int option =
  List.find_map (String.split query ~on:'&') ~f:(fun kv ->
    match String.lsplit2 kv ~on:'=' with
    | Some ("since", v) -> Int.of_string_opt v
    | _ -> None)
;;

let api_json (samples : Store.sample list) : string =
  let float_json (v : float option) : Yojson.Basic.t =
    match v with
    | None -> `Null
    | Some v -> `Float v
  in
  let sample_json (s : Store.sample) : Yojson.Basic.t =
    let q = s.Store.quote in
    `Assoc
      [ "showName", `String q.Quote.show_name
      ; "unit", `String q.Quote.unit_
      ; "time", `Int q.Quote.time
      ; "fetchedAt", `Int s.Store.fetched_at
      ; "open", `String q.Quote.open_today
      ; "close", `String q.Quote.close_yesterday
      ; "high", `String q.Quote.highest_today
      ; "low", `String q.Quote.lowest_today
      ; "price", `String q.Quote.current_price
      ; "delta", `String q.Quote.price_delta
      ; "deltaRatio", `String q.Quote.price_delta_ratio
      ; "vel", float_json s.Store.vel
      ; "acc", float_json s.Store.acc
      ]
  in
  Yojson.Basic.to_string (`Assoc [ "quotes", `List (List.map samples ~f:sample_json) ])
;;

let respond ~status ~content_type ~body =
  Cohttp_eio.Server.respond_string
    ~headers:(Http.Header.of_list [ "content-type", content_type ])
    ~status
    ~body
    ()
;;

(* Serve the dashboard page and the JSON API backed by the store. *)
let handler ~(db : Store.t) ~code _conn (req : Http.Request.t) _body =
  let resource = Http.Request.resource req in
  let path, query =
    match String.lsplit2 resource ~on:'?' with
    | Some (p, q) -> p, q
    | None -> resource, ""
  in
  match Http.Request.meth req, path with
  | `GET, "/" ->
    respond ~status:`OK ~content_type:"text/html; charset=utf-8" ~body:Dashboard.html
  | `GET, "/api/quotes" ->
    let limit = parse_limit query in
    let since = parse_since query in
    (match Store.recent db ~code ~limit ?since () with
     | Ok samples ->
       respond
         ~status:`OK
         ~content_type:"application/json; charset=utf-8"
         ~body:(api_json samples)
     | Error error ->
       respond
         ~status:`Internal_server_error
         ~content_type:"text/plain; charset=utf-8"
         ~body:(Error.to_string_hum error))
  | _ ->
    respond ~status:`Not_found ~content_type:"text/plain; charset=utf-8" ~body:"not found"
;;

(* [run ~net ~db ~code ~port] serves the dashboard on 127.0.0.1:port. Never
   returns. *)
let run ~net ~db ~code ~port () =
  Switch.run (fun sw ->
    let socket =
      Eio.Net.listen
        ~reuse_addr:true
        ~backlog:64
        ~sw
        net
        (`Tcp (Eio.Net.Ipaddr.V4.loopback, port))
    in
    let server = Cohttp_eio.Server.make ~callback:(handler ~db ~code) () in
    Cohttp_eio.Server.run
      ~on_error:(fun exn -> eprintf "server error: %s\n%!" (Exn.to_string exn))
      socket
      server)
;;
