open! Core

val run
  :  net:[> [> `Generic ] Eio.Net.ty ] Eio.Net.t
  -> clock:float Eio.Time.clock_ty Eio.Std.r
  -> tls:Tls.Config.client
  -> client:Cohttp_eio.Client.t
  -> db:Store.t
  -> symbols:string list
  -> unit
  -> unit
