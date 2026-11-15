(** Minimal RFC 6455 WebSocket client over an Eio flow: enough to connect,
    send/receive text messages, answer pings, and close. The frame codec is
    pure and unit-tested; the effectful layer only moves bytes. *)

open Core

exception Closed

(* Opcodes from RFC 6455 section 5.2. *)
let op_cont = 0x0
let op_text = 0x1
let op_close = 0x8
let op_ping = 0x9
let op_pong = 0xa

type t =
  { send : string -> unit
  ; r : Eio.Buf_read.t
  }

let write_string flow s = Eio.Flow.copy_string s flow

(* ---- Handshake ----------------------------------------------------------- *)

let handshake ~host ~path : string =
  let key = Mirage_crypto_rng.generate 16 |> Base64.encode_string in
  sprintf
    "GET %s HTTP/1.1\r\n\
     Host: %s\r\n\
     Upgrade: websocket\r\n\
     Connection: Upgrade\r\n\
     Sec-WebSocket-Key: %s\r\n\
     Sec-WebSocket-Version: 13\r\n\
     \r\n"
    path
    host
    key
;;

(* A server handshake response: the status line (["HTTP/1.1 101 ..."]) and
   the headers up to the blank line. We check the status and the presence of
   an [upgrade: websocket] header, ignoring the [Sec-WebSocket-Accept]
   checksum. *)
let check_handshake (status_line : string) (headers : string list) : bool =
  match String.split ~on:' ' status_line with
  | proto :: status :: _ ->
    (match String.prefix proto 5 with
     | "HTTP/" ->
       (match Int.of_string_opt status with
        | Some 101 ->
          List.exists headers ~f:(fun h ->
            match String.lsplit2 ~on:':' h with
            | Some (name, value) ->
              String.equal (String.strip name) "Upgrade"
              && String.equal (String.strip value) "websocket"
            | None -> false)
        | _ -> false)
     | _ -> false)
  | _ -> false
;;

(* [read_handshake r] consumes the status line and headers up to the blank
   line, returning them. *)
let read_handshake (r : Eio.Buf_read.t) : string * string list =
  let strip_cr s =
    if String.is_suffix s ~suffix:"\r" then String.drop_suffix s 1 else s
  in
  let status = strip_cr (Eio.Buf_read.line r) in
  let rec headers acc =
    let h = strip_cr (Eio.Buf_read.line r) in
    if String.is_empty h then List.rev acc else headers (h :: acc)
  in
  status, headers []
;;

(* ---- Frame codec --------------------------------------------------------- *)

(* [parse_header r] reads the fixed two header bytes plus any extended
   length bytes. Returns (opcode, fin, length, is_masked). *)
let parse_header (r : Eio.Buf_read.t) : int * bool * int * bool =
  let b0 = Eio.Buf_read.uint8 r in
  let b1 = Eio.Buf_read.uint8 r in
  let fin = b0 land 0x80 <> 0 in
  let opcode = b0 land 0x0f in
  let masked = b1 land 0x80 <> 0 in
  let len7 = b1 land 0x7f in
  let len =
    if len7 = 126
    then Eio.Buf_read.BE.uint16 r
    else if len7 = 127
    then Option.value_exn (Int64.to_int (Eio.Buf_read.BE.uint64 r))
    else len7
  in
  opcode, fin, len, masked
;;

(* [apply_mask] XORs [payload] with the 4-byte [mask], the client-side
   transformation from RFC 6455 section 5.3. *)
let apply_mask (mask : string) (payload : string) : string =
  String.init (String.length payload) ~f:(fun i ->
    Char.of_int_exn (Char.to_int payload.[i] lxor Char.to_int mask.[i land 3]))
;;

(* [encode_frame] builds a complete (masked) client frame for [opcode] and
   [payload]. *)
let encode_frame ~(mask : string) (opcode : int) (payload : string) : string =
  let len = String.length payload in
  let hdr0 =
    0x80 lor opcode
    (* FIN always set *)
  in
  let hdr1, ext =
    if len < 126
    then 0x80 lor len, ""
    else if len < 65536
    then
      ( 0x80 lor 126
      , String.init 2 ~f:(fun i ->
          Char.of_int_exn Int.(to_int ((of_int len lsr (8 * (1 - i))) land 0xff))) )
    else
      ( 0x80 lor 127
      , String.init 8 ~f:(fun i ->
          Char.of_int_exn Int.(to_int ((of_int len lsr (8 * (7 - i))) land 0xff))) )
  in
  let buf = Buffer.create (2 + String.length ext + 4 + len) in
  Buffer.add_char buf (Char.of_int_exn hdr0);
  Buffer.add_char buf (Char.of_int_exn hdr1);
  Buffer.add_string buf ext;
  Buffer.add_string buf mask;
  Buffer.add_string buf (apply_mask mask payload);
  Buffer.contents buf
;;

(* ---- Connection layer ---------------------------------------------------- *)

let send_control (t : t) opcode payload =
  t.send (encode_frame ~mask:(Mirage_crypto_rng.generate 4) opcode payload)
;;

let close (t : t) = send_control t op_close ""

let send_text (t : t) (s : string) =
  t.send (encode_frame ~mask:(Mirage_crypto_rng.generate 4) op_text s)
;;

(* [recv_one] reads one frame and returns its (unmasked) payload. *)
let recv_one (t : t) : int * bool * string =
  let opcode, fin, len, masked = parse_header t.r in
  let mask = if masked then Eio.Buf_read.take 4 t.r else "" in
  let payload = Eio.Buf_read.take len t.r in
  let payload = if masked then apply_mask mask payload else payload in
  opcode, fin, payload
;;

(* [recv_text] reads until a complete text message has been reassembled,
   answering pings and raising [Closed] on a close frame. *)
let recv_text (t : t) : string =
  let rec loop ~acc =
    match recv_one t with
    | opcode, _, payload when Int.equal opcode op_ping ->
      send_control t op_pong payload;
      loop ~acc
    | opcode, _, _ when Int.equal opcode op_pong -> loop ~acc
    | opcode, fin, payload when Int.equal opcode op_text ->
      if fin then String.concat (List.rev (payload :: acc)) else loop ~acc:(payload :: acc)
    | opcode, fin, payload when Int.equal opcode op_cont ->
      if fin then String.concat (List.rev (payload :: acc)) else loop ~acc:(payload :: acc)
    | opcode, _, payload when Int.equal opcode op_close ->
      (try send_control t op_close payload with
       | _ -> ());
      raise Closed
    | _ -> loop ~acc
  in
  loop ~acc:[]
;;

let connect ~(flow : [> Eio.Flow.two_way_ty ] Eio.Std.r) ~host ~path : t =
  write_string flow (handshake ~host ~path);
  let r = Eio.Buf_read.of_flow ~max_size:(16 * 1024 * 1024) flow in
  let status, headers = read_handshake r in
  if not (check_handshake status headers)
  then raise_s [%message "ws: server refused upgrade" status (headers : string list)];
  { send = write_string flow; r }
;;
