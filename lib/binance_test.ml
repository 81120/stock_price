(** Unit tests for {!Binance} WebSocket-event parsing. *)

open Core

(* A sample combined-stream kline event, as pushed by
   wss://data-stream.binance.vision/stream?streams=xautusdt@kline_1m. *)
let%test_module "parse_ws_kline" =
  (module struct
    let event =
      {| {"e":"kline","E":1793682180123,"s":"XAUTUSDT","k":{"t":1793682120000,"T":1793682179999,
        "s":"XAUTUSDT","i":"1m","f":100,"L":200,"o":"3915.15","c":"3915.21","h":"3915.42",
        "l":"3915.01","v":"1.1207","n":7,"x":false,"q":"4388.09","V":"0.56","Q":"2194.04",
        "B":"0"} } |}
    ;;

    let%test_unit "parses symbol and interval from the event" =
      let json = Yojson.Basic.from_string event in
      match Binance.parse_ws_kline json ~ival:"1m" with
      | Some k ->
        [%test_result: string] k.Store.symbol ~expect:"XAUTUSDT";
        [%test_result: string] k.Store.ival ~expect:"1m";
        [%test_result: int] k.Store.open_time ~expect:1793682120000;
        [%test_result: int] k.Store.close_time ~expect:1793682179999;
        [%test_result: float] k.Store.c ~expect:3915.21;
        [%test_result: float] k.Store.base_volume ~expect:1.1207;
        [%test_result: int] k.Store.trades ~expect:7;
        [%test_result: bool] k.Store.closed ~expect:false
      | None -> failwith "expected Some kline"
    ;;

    let%test_unit "rejects a different interval" =
      let json = Yojson.Basic.from_string event in
      match Binance.parse_ws_kline json ~ival:"5m" with
      | Some _ -> failwith "expected None for interval mismatch"
      | None -> ()
    ;;

    let%test_unit "rejects a non-kline event" =
      let json = Yojson.Basic.from_string {| {"e":"other","s":"XAUTUSDT"} |} in
      match Binance.parse_ws_kline json ~ival:"1m" with
      | Some _ -> failwith "expected None for non-kline event"
      | None -> ()
    ;;
  end)
;;
