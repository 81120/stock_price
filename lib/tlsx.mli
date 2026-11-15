(** TLS client glue over [tls] + [tls-eio]: X.509 trust anchors and wrapping
    raw Eio flows into TLS flows. *)

open! Core

(** [client_config ()] loads a certificate-authority bundle and returns a TLS
    client configuration for outgoing HTTPS/WSS connections. The bundle is
    [$GOLD_CA_FILE] when set, else the first of the usual system paths. *)
val client_config : unit -> Tls.Config.client Or_error.t

(** [wrap_flow config ~host flow] performs the client-side TLS handshake over
    the already-connected [flow], authenticating [host]. *)
val wrap_flow
  :  Tls.Config.client
  -> host:string
  -> [> Eio.Flow.two_way_ty | Eio.Resource.close_ty ] Eio.Std.r
  -> Tls_eio.t

(** [https_wrapper config] is a wrapper suitable for
    [Cohttp_eio.Client.make ~https], upgrading https:// connections to TLS. *)
val https_wrapper
  :  Tls.Config.client
  -> Uri.t
  -> [ Eio.Flow.two_way_ty | Eio.Resource.close_ty ] Eio.Std.r
  -> Tls_eio.t
