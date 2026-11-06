(** Fetching live quotes over HTTP from the upstream gold-quote API. *)

open Core
open Eio.Std

let referer = "https://www.cngold.org/"

let url ~code ~now_ms : string =
  Uri.make
    ~scheme:"http"
    ~host:"api.jijinhao.com"
    ~path:"/quoteCenter/realTime.htm"
    ~query:[ "codes", [ code ]; "isClc", [ "true" ]; "_", [ Int.to_string now_ms ] ]
    ()
  |> Uri.to_string
;;

(* [fetch ~client ~code ~now_ms] fetches and parses the live quote for [code].
   Each call runs on its own switch, so the underlying TCP connection is
   closed as soon as the response has been consumed. *)
let fetch ~(client : Cohttp_eio.Client.t) ~code ~now_ms : Quote.t Or_error.t =
  Or_error.tag_arg
    (Switch.run (fun sw ->
       match
         Cohttp_eio.Client.get
           ~sw
           client
           ~headers:(Http.Header.of_list [ "Referer", referer ])
           (Uri.of_string (url ~code ~now_ms))
       with
       | exception exn -> Or_error.of_exn exn
       | resp, body ->
         (match resp |> Http.Response.status |> Http.Status.to_int with
          | 200 ->
            (match
               Eio.Buf_read.parse_exn ~max_size:Int.max_value Eio.Buf_read.take_all body
             with
             | exception exn -> Or_error.of_exn exn
             | body -> Quote.of_body ~code body)
          | status ->
            Or_error.errorf "unexpected HTTP status %d from %s" status (url ~code ~now_ms))))
    "Fetch.fetch"
    code
    String.sexp_of_t
;;
