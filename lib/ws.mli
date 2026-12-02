open! Core
open! Eio.Std

type t

exception Closed

val connect : flow:[> Eio.Flow.two_way_ty ] Eio.Std.r -> host:string -> path:string -> t
val recv_text : t -> string
val send_text : t -> string -> unit
val close : t -> unit
val op_text : int
val handshake : host:string -> path:string -> string
val check_handshake : string -> string list -> bool
val parse_header : Eio.Buf_read.t -> int * bool * int * bool
val apply_mask : string -> string -> string
val encode_frame : mask:string -> int -> string -> string
