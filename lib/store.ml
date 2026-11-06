(** SQLite-backed storage of fetched quotes. *)

open Core

type t = { db : Sqlite3.db }

let schema =
  {sql|
CREATE TABLE IF NOT EXISTS gold_quotes (
  id                INTEGER PRIMARY KEY AUTOINCREMENT,
  code              TEXT    NOT NULL,
  show_name         TEXT    NOT NULL,
  unit              TEXT    NOT NULL,
  quote_time        INTEGER NOT NULL,
  fetched_at        INTEGER NOT NULL,
  open_today        TEXT,
  close_yesterday   TEXT,
  highest_today     TEXT,
  lowest_today      TEXT,
  current_price     TEXT,
  price_delta       TEXT,
  price_delta_ratio TEXT,
  vel               REAL,
  acc               REAL
);
CREATE INDEX IF NOT EXISTS idx_gold_quotes_quote_time
  ON gold_quotes (quote_time);
|sql}
;;

let insert_sql =
  {sql|INSERT INTO gold_quotes
  (code, show_name, unit, quote_time, fetched_at,
   open_today, close_yesterday, highest_today, lowest_today,
   current_price, price_delta, price_delta_ratio, vel, acc)
  VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)|sql}
;;

(* [check_rc] raises on any SQLite return code other than [OK] and [DONE],
   keeping the sqlite3-ocaml idiom of exceptions inside a [try_with] boundary. *)
let check_rc (db : Sqlite3.db) (rc : Sqlite3.Rc.t) : unit =
  match rc with
  | Sqlite3.Rc.OK | Sqlite3.Rc.DONE -> ()
  | _ ->
    raise
      (Failure
         (sprintf "SQLite error: %s (%s)" (Sqlite3.Rc.to_string rc) (Sqlite3.errmsg db)))
;;

(* Databases created before the derivative columns existed lack [vel]/[acc];
   add them on open. A prepare that names the column succeeds iff it exists. *)
let ensure_column (db : Sqlite3.db) (col : string) : unit =
  let probe =
    Or_error.try_with (fun () ->
      let stmt = Sqlite3.prepare db (sprintf "SELECT %s FROM gold_quotes LIMIT 0" col) in
      ignore (Sqlite3.finalize stmt))
  in
  match probe with
  | Ok () -> ()
  | Error _ ->
    check_rc
      db
      (Sqlite3.exec db (sprintf "ALTER TABLE gold_quotes ADD COLUMN %s REAL" col))
;;

let create ~(path : string) ?(busy_timeout_ms = 5000) () : t Or_error.t =
  Or_error.tag_arg
    (Or_error.try_with (fun () ->
       let db = Sqlite3.db_open path in
       Sqlite3.busy_timeout db busy_timeout_ms;
       check_rc db (Sqlite3.exec db schema);
       ensure_column db "vel";
       ensure_column db "acc";
       { db }))
    "Store.create"
    path
    String.sexp_of_t
;;

let close (t : t) : unit = ignore (Sqlite3.db_close t.db)

let insert (t : t) (quote : Quote.t) ~fetched_at ?vel ?acc () : unit Or_error.t =
  Or_error.tag_arg
    (Or_error.try_with (fun () ->
       let stmt = Sqlite3.prepare t.db insert_sql in
       let result =
         let bind idx (data : Sqlite3.Data.t) =
           check_rc t.db (Sqlite3.bind stmt idx data)
         in
         let text s = Sqlite3.Data.TEXT s in
         bind 1 (text quote.Quote.code);
         bind 2 (text quote.Quote.show_name);
         bind 3 (text quote.Quote.unit_);
         bind 4 (Sqlite3.Data.INT (Int64.of_int quote.Quote.time));
         bind 5 (Sqlite3.Data.INT (Int64.of_int fetched_at));
         bind 6 (text quote.Quote.open_today);
         bind 7 (text quote.Quote.close_yesterday);
         bind 8 (text quote.Quote.highest_today);
         bind 9 (text quote.Quote.lowest_today);
         bind 10 (text quote.Quote.current_price);
         bind 11 (text quote.Quote.price_delta);
         bind 12 (text quote.Quote.price_delta_ratio);
         bind 13 (Sqlite3.Data.opt_float vel);
         bind 14 (Sqlite3.Data.opt_float acc);
         check_rc t.db (Sqlite3.step stmt)
       in
       ignore (Sqlite3.finalize stmt);
       result))
    "Store.insert"
    (quote, fetched_at)
    [%sexp_of: Quote.t * int]
;;

let recent_sql =
  {sql|SELECT code, show_name, unit, quote_time, fetched_at,
         open_today, close_yesterday, highest_today, lowest_today,
         current_price, price_delta, price_delta_ratio, vel, acc
  FROM gold_quotes WHERE code = ? ORDER BY id DESC LIMIT ?|sql}
;;

let recent_since_sql =
  {sql|SELECT code, show_name, unit, quote_time, fetched_at,
         open_today, close_yesterday, highest_today, lowest_today,
         current_price, price_delta, price_delta_ratio, vel, acc
  FROM gold_quotes WHERE code = ? AND fetched_at >= ? ORDER BY id DESC LIMIT ?|sql}
;;

type sample =
  { quote : Quote.t
  ; fetched_at : int
  ; vel : float option
  ; acc : float option
  }

(* [column_int] reads an INTEGER column; SQLite integers read as 64-bit, and
   our millisecond timestamps always fit in an OCaml int anyway. *)
let column_int (stmt : Sqlite3.stmt) (i : int) : int =
  Option.value (Int64.to_int (Sqlite3.column_int64 stmt i)) ~default:0
;;

(* [column_float_opt] reads a nullable REAL column. *)
let column_float_opt (stmt : Sqlite3.stmt) (i : int) : float option =
  if Sqlite3.column_is_null stmt i then None else Some (Sqlite3.column_double stmt i)
;;

let recent (t : t) ~code ~limit ?since () : sample list Or_error.t =
  Or_error.tag_arg
    (Or_error.try_with (fun () ->
       let sql, limit_idx =
         match since with
         | Some _ -> recent_since_sql, 3
         | None -> recent_sql, 2
       in
       let stmt = Sqlite3.prepare t.db sql in
       let result =
         let rec loop acc =
           match Sqlite3.step stmt with
           | Sqlite3.Rc.ROW ->
             let sample =
               { quote =
                   { Quote.code = Sqlite3.column_text stmt 0
                   ; show_name = Sqlite3.column_text stmt 1
                   ; unit_ = Sqlite3.column_text stmt 2
                   ; time = column_int stmt 3
                   ; open_today = Sqlite3.column_text stmt 5
                   ; close_yesterday = Sqlite3.column_text stmt 6
                   ; highest_today = Sqlite3.column_text stmt 7
                   ; lowest_today = Sqlite3.column_text stmt 8
                   ; current_price = Sqlite3.column_text stmt 9
                   ; price_delta = Sqlite3.column_text stmt 10
                   ; price_delta_ratio = Sqlite3.column_text stmt 11
                   }
               ; fetched_at = column_int stmt 4
               ; vel = column_float_opt stmt 12
               ; acc = column_float_opt stmt 13
               }
             in
             loop (sample :: acc)
           | rc ->
             check_rc t.db rc;
             acc
         in
         check_rc t.db (Sqlite3.bind_text stmt 1 code);
         (match since with
          | Some s -> check_rc t.db (Sqlite3.bind_int64 stmt 2 (Int64.of_int s))
          | None -> ());
         check_rc t.db (Sqlite3.bind_int64 stmt limit_idx (Int64.of_int limit));
         loop []
       in
       ignore (Sqlite3.finalize stmt);
       result))
    "Store.recent"
    code
    String.sexp_of_t
;;
