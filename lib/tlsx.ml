open! Core

let ca_candidates () =
  match Sys.getenv "GOLD_CA_FILE" with
  | Some file -> [ file ]
  | None -> [ "/etc/ssl/cert.pem"; "/etc/ssl/certs/ca-certificates.crt" ]
;;

let load_cas () : X509.Certificate.t list Or_error.t =
  let rec loop = function
    | [] ->
      Or_error.errorf
        "no CA bundle found (tried %s); set GOLD_CA_FILE to a PEM file"
        (String.concat ~sep:", " (ca_candidates ()))
    | file :: rest ->
      (match Or_error.try_with (fun () -> In_channel.read_all file) with
       | Error _ -> loop rest
       | Ok pem ->
         (match X509.Certificate.decode_pem_multiple pem with
          | Ok certs when not (List.is_empty certs) -> Ok certs
          | Ok _ -> loop rest
          | Error (`Msg msg) -> Or_error.errorf "invalid CA bundle %s: %s" file msg))
  in
  loop (ca_candidates ())
;;

let client_config () : Tls.Config.client Or_error.t =
  match load_cas () with
  | Error e -> Error e
  | Ok certs ->
    let authenticator = X509.Authenticator.chain_of_trust ~time:(fun _ -> None) certs in
    (match Tls.Config.client ~authenticator () with
     | Ok config -> Ok config
     | Error (`Msg msg) -> Or_error.errorf "tls: %s" msg)
;;

let wrap_flow config ~host flow =
  match Domain_name.of_string host with
  | Error (`Msg msg) -> raise_s [%message "tlsx: invalid host name" ~host ~msg]
  | Ok raw ->
    (match Domain_name.host raw with
     | Error (`Msg msg) -> raise_s [%message "tlsx: not a host name" ~host ~msg]
     | Ok h -> Tls_eio.client_of_flow config ~host:h flow)
;;

let https_wrapper config uri flow =
  wrap_flow config ~host:(Uri.host_with_default uri) flow
;;
