(** Live Binance kline stream over WebSocket, with REST catch-up on every
    (re)connect so gaps from downtime heal automatically. One combined stream
    multiplexes all requested symbols. *)

open Core

let ws_host = "data-stream.binance.vision"
let ws_service = "443"
let ival = "1m"
let backfill_ms = 3 * 24 * 60 * 60 * 1000
let fallback_after = 5
let rest_poll_s = 10.0
let backoff_cap_s = 60.

let now_ms (clock : float Eio.Time.clock_ty Eio.Std.r) : int =
  Float.to_int (Eio.Time.now clock *. 1000.)
;;

(* [catch_up] fills any gap since the newest stored kline of each symbol (at
   most the last 3 days) over REST; failures are reported but non-fatal. *)
let catch_up
      ~(client : Cohttp_eio.Client.t)
      ~(db : Store.t)
      ~(symbols : string list)
      ~(clock : float Eio.Time.clock_ty Eio.Std.r)
      ()
  =
  let now = now_ms clock in
  List.iter symbols ~f:(fun symbol ->
      match
        Binance.backfill ~client ~db ~symbol ~ival ~from:(now - backfill_ms) ~now_ms:now
      with
      | Error error ->
        eprintf "binance: %s catch-up failed: %s\n%!" symbol (Error.to_string_hum error)
      | Ok _ -> ())
;;

(* [handle_message] upserts the kline carried by one combined-stream message;
   anything else (subscription confirmations, other event types, malformed
   frames) is ignored. The kline's symbol comes from the event itself. *)
let handle_message ~(db : Store.t) ~(clock : float Eio.Time.clock_ty Eio.Std.r) (msg : string) : unit
  =
  match Yojson.Basic.from_string msg with
  | exception _ -> ()
  | json -> (
    match json with
    | `Assoc fields -> (
      match List.Assoc.find fields ~equal:String.equal "data" with
      | Some data -> (
        match Binance.parse_ws_kline data ~ival with
        | Some kline -> (
          match Store.upsert_klines db [ kline ] ~now_ms:(now_ms clock) with
          | Error error ->
            eprintf "binance: kline upsert failed: %s\n%!" (Error.to_string_hum error)
          | Ok () -> ())
        | None -> ())
      | None -> ())
    | _ -> ())
;;

(* [stream_path symbols] is the combined-stream path subscribing to the 1m
   kline stream of every symbol, e.g. ["/stream?streams=a@kline_1m/b@kline_1m"]. *)
let stream_path (symbols : string list) : string =
  sprintf "/stream?streams=%s"
    (String.concat
       (List.map symbols ~f:(fun symbol -> String.lowercase symbol ^ "@kline_1m"))
       ~sep:"/")
;;

let run ~net ~clock ~tls ~client ~db ~(symbols : string list) () : unit =
  match symbols with
  | [] -> ()
  | _ ->
    let path = stream_path symbols in
    catch_up ~client ~db ~symbols ~clock ();
    let rec loop ~failures =
      (try
         Eio.Net.with_tcp_connect ~host:ws_host ~service:ws_service net (fun flow ->
             let flow = Tlsx.wrap_flow tls ~host:ws_host flow in
             let ws = Ws.connect ~flow ~host:ws_host ~path in
             catch_up ~client ~db ~symbols ~clock ();
             let rec recv () =
               handle_message ~db ~clock (Ws.recv_text ws);
               recv ()
             in
             recv ())
       with
       | exn -> eprintf "binance: stream failed: %s\n%!" (Exn.to_string exn));
      let failures = failures + 1 in
      if failures >= fallback_after
      then
        (* Prolonged outage: poll REST while still retrying the stream. *)
        for _ = 1 to 6 do
          Eio.Time.sleep clock rest_poll_s;
          catch_up ~client ~db ~symbols ~clock ()
        done
      else
        Eio.Time.sleep clock (Float.min backoff_cap_s (2. ** Float.of_int (failures - 1)));
      loop ~failures
    in
    loop ~failures:0
;;
