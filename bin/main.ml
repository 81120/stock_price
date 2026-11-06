(** Entry point: poll the upstream gold-quote API on a timer and store each
    quote in SQLite. *)

open Core
open Gold_price

let default_code = "JO_92233"
let default_db = "gold_price.db"
let default_interval = 30.0
let default_port = 8080

(* The last up-to-two stored samples for [code], newest last, as derivation
   input points. Unparsable prices are dropped. *)
let previous_points (db : Store.t) ~(code : string) : Derive.pt list =
  let samples =
    match Store.recent db ~code ~limit:2 () with
    | Ok samples -> samples
    | Error _ -> []
  in
  List.filter_map samples ~f:(fun (s : Store.sample) ->
    Option.map
      ~f:(fun p -> { Derive.t = s.fetched_at; p })
      (Float.of_string_opt s.quote.Quote.current_price))
;;

(* Fetch and store one quote, computing its price velocity and acceleration
    from the previous stored samples. Failures are reported but non-fatal so
    that a polling loop keeps running. *)
let tick ~(client : Cohttp_eio.Client.t) ~(db : Store.t) ~code ~now_ms () : unit =
  match Fetch.fetch ~client ~code ~now_ms with
  | Error error -> eprintf "fetch failed: %s\n%!" (Error.to_string_hum error)
  | Ok quote ->
    let vel, acc =
      match Float.of_string_opt quote.Quote.current_price with
      | None -> None, None
      | Some p ->
        let cur = { Derive.t = now_ms; p } in
        let prev1, prev2 =
          match List.rev (previous_points db ~code) with
          | p1 :: p2 :: _ -> Some p1, Some p2
          | [ p1 ] -> Some p1, None
          | [] -> None, None
        in
        Derive.velocity ~cur prev1, Derive.acceleration ~cur ~prev1 ~prev2
    in
    (match Store.insert db quote ~fetched_at:now_ms ?vel ?acc () with
     | Error error -> eprintf "insert failed: %s\n%!" (Error.to_string_hum error)
     | Ok () -> ())
;;

let run () =
  Eio_main.run
  @@ fun env ->
  match Store.create ~path:default_db () with
  | Error error ->
    eprintf "failed to open database: %s\n%!" (Error.to_string_hum error);
    exit 1
  | Ok db ->
    let client = Cohttp_eio.Client.make ~https:None env#net in
    let tick () =
      let now_ms = Float.to_int (Eio.Time.now env#clock *. 1000.) in
      try tick ~client ~db ~code:default_code ~now_ms () with
      | exn -> eprintf "unexpected error: %s\n%!" (Exn.to_string exn)
    in
    let rec poll_loop () =
      tick ();
      Eio.Time.sleep env#clock default_interval;
      poll_loop ()
    in
    printf "dashboard: http://127.0.0.1:%d\n%!" default_port;
    Eio.Fiber.both
      (fun () -> poll_loop ())
      (fun () -> Web.run ~net:env#net ~db ~code:default_code ~port:default_port ())
;;

let command =
  Command.basic
    ~summary:"Fetch live gold quotes into SQLite and serve a web dashboard"
    ~readme:(fun () ->
      "Fetches live gold quotes from api.jijinhao.com every 30s, prints a summary to the \
       terminal, and appends each quote to gold_price.db. A live dashboard of the stored \
       trend is served on http://127.0.0.1:8080, with time-range selection \
       (3h/8h/24h/7d/30d/all).\n")
    (Command.Param.return run)
;;

let () = Command_unix.run ~version:"0.1.0" command
