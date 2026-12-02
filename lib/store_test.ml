open Core

let%test_module "Store" =
  (module struct
    let ok_or_fail (result : 'a Or_error.t) : 'a =
      match result with
      | Ok v -> v
      | Error e -> failwith (Error.to_string_hum e)
    ;;

    let with_db (f : Store.t -> unit) : unit =
      let db = ok_or_fail (Store.create ~path:":memory:" ()) in
      f db;
      Store.close db
    ;;

    let quote ~(fetched_at : int) ~(price : float) () : Quote.t =
      let price_str = sprintf "%f" price in
      { code = "JO_92233"
      ; show_name = "spot gold"
      ; unit_ = "yuan/g"
      ; time = fetched_at
      ; open_today = price_str
      ; close_yesterday = price_str
      ; highest_today = price_str
      ; lowest_today = price_str
      ; current_price = price_str
      ; price_delta = "0"
      ; price_delta_ratio = "0"
      }
    ;;

    let insert_quote (db : Store.t) ~(fetched_at : int) ~(price : float) () : unit =
      ignore (ok_or_fail (Store.insert db (quote ~fetched_at ~price ()) ~fetched_at ()))
    ;;

    let recent_or_fail (db : Store.t) ~points ?since () : Store.sample list =
      ok_or_fail (Store.recent db ~code:"JO_92233" ~points ?since ())
    ;;

    let%test_unit "recent returns raw quotes when they fit in points" =
      with_db (fun db ->
        for i = 0 to 99 do
          insert_quote db ~fetched_at:(i * 1000) ~price:(1000. +. Float.of_int i) ()
        done;
        let samples = recent_or_fail db ~points:200 () in
        [%test_result: int] (List.length samples) ~expect:100;
        [%test_result: int list]
          (List.map samples ~f:(fun s -> s.Store.fetched_at))
          ~expect:(List.init 100 ~f:(fun i -> i * 1000)))
    ;;

    let%test_unit "recent honors since" =
      with_db (fun db ->
        for i = 0 to 99 do
          insert_quote db ~fetched_at:(i * 1000) ~price:(1000. +. Float.of_int i) ()
        done;
        let samples = recent_or_fail db ~points:200 ~since:50_000 () in
        [%test_result: int] (List.length samples) ~expect:50;
        [%test_result: int] (List.hd_exn samples).Store.fetched_at ~expect:50_000;
        [%test_result: int] (List.last_exn samples).Store.fetched_at ~expect:99_000)
    ;;

    let%test_unit "recent thins to the newest quote of each bucket" =
      with_db (fun db ->
        for i = 0 to 99 do
          insert_quote db ~fetched_at:(i * 1000) ~price:(1000. +. Float.of_int i) ()
        done;
        let samples = recent_or_fail db ~points:10 () in
        [%test_result: int] (List.length samples) ~expect:10;
        [%test_result: int list]
          (List.map samples ~f:(fun s -> s.Store.fetched_at))
          ~expect:(List.init 10 ~f:(fun g -> ((10 * g) + 9) * 1000));
        let last = List.last_exn samples in
        [%test_result: string] last.Store.quote.Quote.current_price ~expect:"1099.000000")
    ;;

    let kline ~(open_time : int) ~(price : float) ~(closed : bool) () : Store.kline =
      { symbol = "XAUTUSDT"
      ; ival = "1m"
      ; open_time
      ; close_time = open_time + 59_999
      ; o = price
      ; h = price +. 0.5
      ; l = price -. 0.5
      ; c = price +. 0.25
      ; base_volume = 1.
      ; quote_volume = 1.
      ; trades = 1
      ; taker_buy_base = 0.5
      ; taker_buy_quote = 0.5
      ; closed
      }
    ;;

    let upsert_or_fail (db : Store.t) (bars : Store.kline list) : unit =
      ignore (ok_or_fail (Store.upsert_klines db bars ~now_ms:0))
    ;;

    let klines_or_fail (db : Store.t) ~symbol ~points ?since () : Store.kline list =
      ok_or_fail (Store.klines db ~symbol ~ival:"1m" ~points ?since ())
    ;;

    let%test_unit "klines return raw bars when they fit in points" =
      with_db (fun db ->
        let bars =
          List.init 20 ~f:(fun i ->
            kline ~open_time:(i * 60_000) ~price:(100. +. Float.of_int i) ~closed:true ())
        in
        upsert_or_fail db bars;
        let ks = klines_or_fail db ~symbol:"XAUTUSDT" ~points:20 () in
        [%test_result: int] (List.length ks) ~expect:20;
        [%test_result: int] (List.hd_exn ks).Store.open_time ~expect:0;
        [%test_result: int] (List.last_exn ks).Store.open_time ~expect:(19 * 60_000))
    ;;

    let%test_unit "klines honor since" =
      with_db (fun db ->
        let bars =
          List.init 20 ~f:(fun i ->
            kline ~open_time:(i * 60_000) ~price:(100. +. Float.of_int i) ~closed:true ())
        in
        upsert_or_fail db bars;
        let ks =
          klines_or_fail db ~symbol:"XAUTUSDT" ~points:20 ~since:(10 * 60_000) ()
        in
        [%test_result: int] (List.length ks) ~expect:10;
        [%test_result: int] (List.hd_exn ks).Store.open_time ~expect:(10 * 60_000))
    ;;

    let%test_unit "klines merge bars into one per bucket" =
      with_db (fun db ->
        let bars =
          List.init 20 ~f:(fun i ->
            kline
              ~open_time:(i * 60_000)
              ~price:(100. +. Float.of_int i)
              ~closed:(i < 19)
              ())
        in
        upsert_or_fail db bars;
        let merged = klines_or_fail db ~symbol:"XAUTUSDT" ~points:5 () in
        [%test_result: int] (List.length merged) ~expect:5;
        let first = List.hd_exn merged in
        let last = List.last_exn merged in
        [%test_result: int] first.Store.open_time ~expect:0;
        [%test_result: float] first.Store.o ~expect:100.;
        [%test_result: float] first.Store.c ~expect:103.25;
        [%test_result: int] last.Store.open_time ~expect:(16 * 60_000);
        [%test_result: float] last.Store.c ~expect:119.25;
        [%test_result: float] last.Store.h ~expect:119.5;
        [%test_result: bool] last.Store.closed ~expect:false;
        let total_volume =
          List.fold merged ~init:0. ~f:(fun acc k -> acc +. k.Store.base_volume)
        in
        [%test_result: float] total_volume ~expect:20.)
    ;;

    let%test_unit "premiums thin to the newest snapshot of each bucket" =
      with_db (fun db ->
        for i = 0 to 29 do
          let p =
            { Store.t = i * 1000
            ; xaut = 4000.
            ; spot = 4000.
            ; premium = Float.of_int i
            ; premium_pct = 0.
            }
          in
          ignore (ok_or_fail (Store.insert_premium db p))
        done;
        let ps = ok_or_fail (Store.premiums db ~points:10 ()) in
        [%test_result: int] (List.length ps) ~expect:10;
        [%test_result: int list]
          (List.map ps ~f:(fun p -> p.Store.t))
          ~expect:(List.init 10 ~f:(fun g -> 2000 + (3000 * g)));
        [%test_result: float] (List.last_exn ps).Store.premium ~expect:29.)
    ;;

    let%test_unit "premiums return raw snapshots when they fit in points" =
      with_db (fun db ->
        for i = 0 to 29 do
          let p =
            { Store.t = i * 1000
            ; xaut = 4000.
            ; spot = 4000.
            ; premium = Float.of_int i
            ; premium_pct = 0.
            }
          in
          ignore (ok_or_fail (Store.insert_premium db p))
        done;
        let ps = ok_or_fail (Store.premiums db ~points:50 ()) in
        [%test_result: int] (List.length ps) ~expect:30;
        [%test_result: int] (List.hd_exn ps).Store.t ~expect:0;
        [%test_result: int] (List.last_exn ps).Store.t ~expect:29_000)
    ;;
  end)
;;
