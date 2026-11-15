(** Minimal RFC 6455 WebSocket client over an Eio flow. *)

open! Core
open! Eio.Std

(** A WebSocket connection over an already-established (e.g. TLS) flow. *)
type t

(** Raised by [recv_text] when the server closes the connection. *)
exception Closed

(** [connect ~flow ~host ~path] performs the client-side opening handshake
    over [flow] and returns the established connection. [flow] is not closed
    on handshake failure. Raises on any handshake error. *)
val connect : flow:[> Eio.Flow.two_way_ty ] Eio.Std.r -> host:string -> path:string -> t

(** [recv_text t] blocks until the next complete text message, transparently
    answering pings and reassembling fragmented messages. Raises [Closed]
    when the server closes the connection. *)
val recv_text : t -> string

(** [send_text t s] sends [s] as a single masked text frame. *)
val send_text : t -> string -> unit

(** [close t] sends a close frame; the underlying flow is left for its
    switch to reap. *)
val close : t -> unit

(** The [text] opcode from RFC 6455 section 5.2. Exposed for tests. *)
val op_text : int

(** [handshake ~host ~path] builds the client opening-handshake request line
    and headers. Exposed for tests. *)
val handshake : host:string -> path:string -> string

(** [check_handshake status_line headers] is [true] when the server response
    status is [101] and it carries an [Upgrade: websocket] header. Exposed
    for tests. *)
val check_handshake : string -> string list -> bool

(** [parse_header r] reads the fixed two header bytes plus any extended
    length bytes, returning [(opcode, fin, payload_length, is_masked)].
    Exposed for tests. *)
val parse_header : Eio.Buf_read.t -> int * bool * int * bool

(** [apply_mask mask payload] XORs [payload] with the 4-byte [mask] (RFC 6455
    section 5.3). Exposed for tests. *)
val apply_mask : string -> string -> string

(** [encode_frame ~mask opcode payload] builds a complete masked client
    frame. Exposed for tests. *)
val encode_frame : mask:string -> int -> string -> string
