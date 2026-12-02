open! Core

val fetch : client:Cohttp_eio.Client.t -> code:string -> now_ms:int -> Quote.t Or_error.t
