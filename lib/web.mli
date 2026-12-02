open! Core

val run
  :  net:[> [> `Generic ] Eio.Net.ty ] Eio.Net.t
  -> db:Store.t
  -> code:string
  -> kline_symbols:string list
  -> port:int
  -> unit
  -> unit
