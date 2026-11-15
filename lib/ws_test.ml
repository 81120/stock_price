(** Unit tests for the pure parts of the {!Ws} frame codec and handshake. *)

open Core

let%test_unit "frame codec round-trips" =
  let mask = "\x01\x02\x03\x04" in
  let frame = Ws.encode_frame ~mask Ws.op_text "hello" in
  let parse (r : Eio.Buf_read.t) =
    let opcode, fin, len, masked = Ws.parse_header r in
    let m = if masked then Eio.Buf_read.take 4 r else "" in
    let payload = Eio.Buf_read.take len r in
    opcode, fin, Ws.apply_mask m payload
  in
  match Eio.Buf_read.parse_string parse frame with
  | Error (`Msg msg) -> failwith msg
  | Ok (opcode, fin, payload) ->
    [%test_result: int] ~expect:Ws.op_text opcode;
    [%test_result: bool] ~expect:true fin;
    [%test_result: string] ~expect:"hello" payload
;;

let%test_unit "extended (126) length" =
  let payload =
    String.init 300 ~f:(fun i -> Char.of_int_exn (Char.to_int 'a' + (i mod 26)))
  in
  let frame = Ws.encode_frame ~mask:"abcd" Ws.op_text payload in
  let parse (r : Eio.Buf_read.t) =
    let _, _, len, masked = Ws.parse_header r in
    if masked then ignore (Eio.Buf_read.take 4 r);
    let body = Eio.Buf_read.take len r in
    len, body
  in
  match Eio.Buf_read.parse_string parse frame with
  | Error (`Msg msg) -> failwith msg
  | Ok (len, body) ->
    [%test_result: int] ~expect:300 len;
    [%test_result: string] ~expect:payload (Ws.apply_mask "abcd" body)
;;

let%test_unit "jumbo (127) length" =
  let payload = String.make 70_000 'x' in
  let frame = Ws.encode_frame ~mask:"abcd" Ws.op_text payload in
  let parse (r : Eio.Buf_read.t) =
    let _, _, len, masked = Ws.parse_header r in
    if masked then ignore (Eio.Buf_read.take 4 r);
    let body = Eio.Buf_read.take len r in
    len, body
  in
  match Eio.Buf_read.parse_string parse frame with
  | Error (`Msg msg) -> failwith msg
  | Ok (len, body) ->
    [%test_result: int] ~expect:70_000 len;
    [%test_result: string] ~expect:payload (Ws.apply_mask "abcd" body)
;;

let%test_unit "mask applies and unapplies" =
  let mask = "\x0f\x00\xff\x10" in
  let s = "The quick brown fox" in
  [%test_result: string] ~expect:s (Ws.apply_mask mask (Ws.apply_mask mask s))
;;

let%test_unit "handshake request mentions required headers" =
  Mirage_crypto_rng_unix.use_default ();
  let req = Ws.handshake ~host:"example.com" ~path:"/stream?streams=x" in
  [%test_result: bool]
    ~expect:true
    (String.is_prefix req ~prefix:"GET /stream?streams=x HTTP/1.1\r\n");
  let has h = String.is_substring req ~substring:h in
  [%test_result: bool] ~expect:true (has "Host: example.com");
  [%test_result: bool] ~expect:true (has "Sec-WebSocket-Key:");
  [%test_result: bool] ~expect:true (has "Sec-WebSocket-Version: 13")
;;

let%test_unit "check_handshake accepts 101 upgrade" =
  [%test_result: bool]
    ~expect:true
    (Ws.check_handshake
       "HTTP/1.1 101 Switching Protocols"
       [ "Upgrade: websocket"; "Connection: Upgrade" ]);
  [%test_result: bool] ~expect:false (Ws.check_handshake "HTTP/1.1 404 Not Found" [])
;;
