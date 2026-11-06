(** A web dashboard showing the changing trend of stored quotes. *)

open! Core

(** [run ~net ~db ~code ~port ()] serves an HTML dashboard and a JSON API
    ([GET /api/quotes?limit=N]) on [127.0.0.1:port], backed by [db]. Never
    returns. *)
val run
  :  net:[> [> `Generic ] Eio.Net.ty ] Eio.Net.t
  -> db:Store.t
  -> code:string
  -> port:int
  -> unit
  -> unit
