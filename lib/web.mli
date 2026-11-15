(** A web dashboard showing the changing trend of stored quotes. *)

open! Core

(** [run ~net ~db ~code ~kline_symbols ~port ()] serves an HTML dashboard and
    a JSON API on [127.0.0.1:port], backed by [db]. Never returns. Endpoints:

    - [GET /] — the dashboard page
    - [GET /api/quotes?limit=N&since=MS] — stored spot quotes for [code]
    - [GET /api/klines?symbol=S&limit=N&since=MS] — stored 1-minute klines of
      symbol [S] (default: the first of [kline_symbols]; unknown symbols are
      rejected with 404)
    - [GET /api/premium?limit=N&since=MS] — stored premium snapshots *)
val run
  :  net:[> [> `Generic ] Eio.Net.ty ] Eio.Net.t
  -> db:Store.t
  -> code:string
  -> kline_symbols:string list
  -> port:int
  -> unit
  -> unit
