open! Core

val client_config : unit -> Tls.Config.client Or_error.t

val wrap_flow
  :  Tls.Config.client
  -> host:string
  -> [> Eio.Flow.two_way_ty | Eio.Resource.close_ty ] Eio.Std.r
  -> Tls_eio.t

val https_wrapper
  :  Tls.Config.client
  -> Uri.t
  -> [ Eio.Flow.two_way_ty | Eio.Resource.close_ty ] Eio.Std.r
  -> Tls_eio.t
