(** Entry point: poll the upstream gold-quote API on a timer, stream XAUT,
    BTC, and ETH klines from Binance over one combined WebSocket, track the
    XAUT/spot premium, and store everything in SQLite. *)

open Core
open Gold_price

let default_code = "JO_92233"
let default_db = "gold_price.db"
let default_interval = 30.0
let default_port = 8080
let default_xaut = "XAUTUSDT"

(* Binance symbols streamed and served by the dashboard; [default_xaut] must
   be first — it is the default [symbol] of /api/klines and the premium
   reference. QQQ/SPY are Binance's tokenized-ETF pairs (B-prefixed). *)
let kline_symbols =
  [ default_xaut
  ; "BTCUSDT"
  ; "ETHUSDT"
  ; "QQQBUSDT"
  ; "SPYBUSDT"
  ; "NVDABUSDT"
  ; "ANTBUSDT"
  ]
;;
let xaut_ival = "1m"

(* Fetch and store one quote. Failures are reported but non-fatal so that a
   polling loop keeps running. *)
let tick ~(client : Cohttp_eio.Client.t) ~(db : Store.t) ~code ~now_ms () : unit =
  match Fetch.fetch ~client ~code ~now_ms with
  | Error error -> eprintf "fetch failed: %s\n%!" (Error.to_string_hum error)
  | Ok quote ->
    (match Store.insert db quote ~fetched_at:now_ms () with
     | Error error -> eprintf "insert failed: %s\n%!" (Error.to_string_hum error)
     | Ok () -> ())
;;

(* Record one premium snapshot (XAUT close vs latest spot price), skipping
   when either price is unavailable. Failures are reported but non-fatal. *)
let premium_tick ~(db : Store.t) ~now_ms () : unit =
  match
    ( Store.latest_kline_close db ~symbol:default_xaut ~ival:xaut_ival ()
    , Store.latest_spot_price db () )
  with
  | Ok (Some xaut), Ok (Some spot) ->
    let premium = xaut -. spot in
    let premium_pct = if Float.equal spot 0. then 0. else premium /. spot *. 100. in
    let snapshot = { Store.t = now_ms; xaut; spot; premium; premium_pct } in
    (match Store.insert_premium db snapshot with
     | Error error -> eprintf "premium insert failed: %s\n%!" (Error.to_string_hum error)
     | Ok () -> ())
  | Error error, _ | _, Error error ->
    eprintf "premium query failed: %s\n%!" (Error.to_string_hum error)
  | _ -> ()
;;

let run () =
  Mirage_crypto_rng_unix.use_default ();
  Eio_main.run
  @@ fun env ->
  match Store.create ~path:default_db () with
  | Error error ->
    eprintf "failed to open database: %s\n%!" (Error.to_string_hum error);
    exit 1
  | Ok db ->
    (match Tlsx.client_config () with
     | Error error ->
       eprintf "failed to configure TLS: %s\n%!" (Error.to_string_hum error);
       exit 1
     | Ok tls ->
       let client =
         Cohttp_eio.Client.make ~https:(Some (Tlsx.https_wrapper tls)) env#net
       in
       let now_ms () = Float.to_int (Eio.Time.now env#clock *. 1000.) in
       let spot_loop () =
         let rec loop () =
           (try tick ~client ~db ~code:default_code ~now_ms:(now_ms ()) () with
            | exn -> eprintf "unexpected error: %s\n%!" (Exn.to_string exn));
           Eio.Time.sleep env#clock default_interval;
           loop ()
         in
         loop ()
       in
       let premium_loop () =
         let rec loop () =
           Eio.Time.sleep env#clock default_interval;
           (try premium_tick ~db ~now_ms:(now_ms ()) () with
            | exn -> eprintf "unexpected error: %s\n%!" (Exn.to_string exn));
           loop ()
         in
         loop ()
       in
       printf "dashboard: http://127.0.0.1:%d\n%!" default_port;
        Eio.Fiber.all
          [ spot_loop
          ; (fun () ->
              Binance_ws.run
                ~net:env#net
                ~clock:env#clock
                ~tls
                ~client
                ~db
                ~symbols:kline_symbols
                ())
          ; premium_loop
          ; (fun () ->
              Web.run
                ~net:env#net
                ~db
                ~code:default_code
                ~kline_symbols
                ~port:default_port
                ())
          ])
;;

let command =
  Command.basic
    ~summary:
      "Track spot gold, XAUT (Tether Gold), BTC, and ETH into SQLite, with a web dashboard"
    ~readme:(fun () ->
      "Fetches live gold quotes from api.jijinhao.com every 30s and streams XAUTUSDT, \
       BTCUSDT, ETHUSDT, QQQBUSDT, SPYBUSDT, NVDABUSDT, and ANTBUSDT 1-minute klines from \
       Binance over one \
       combined WebSocket \
       (REST backfill of the last 3 days), storing all of it in gold_price.db alongside \
       XAUT/spot premium snapshots. A live dashboard of the stored trends is served on \
       http://127.0.0.1:8080, with time-range selection (3h/8h/24h/7d/30d/all).\n")
    (Command.Param.return run)
;;

let () = Command_unix.run ~version:"0.3.0" command
