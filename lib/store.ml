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
  price_delta_ratio TEXT
);
CREATE INDEX IF NOT EXISTS idx_gold_quotes_quote_time
  ON gold_quotes (quote_time);
CREATE INDEX IF NOT EXISTS idx_gold_quotes_code_fetched
  ON gold_quotes (code, fetched_at);
CREATE TABLE IF NOT EXISTS binance_klines (
  symbol          TEXT    NOT NULL,
  ival            TEXT    NOT NULL,
  open_time       INTEGER NOT NULL,
  close_time      INTEGER NOT NULL,
  o               REAL    NOT NULL,
  h               REAL    NOT NULL,
  l               REAL    NOT NULL,
  c               REAL    NOT NULL,
  base_volume     REAL    NOT NULL,
  quote_volume    REAL    NOT NULL,
  trades          INTEGER NOT NULL,
  taker_buy_base  REAL    NOT NULL,
  taker_buy_quote REAL    NOT NULL,
  closed          INTEGER NOT NULL,
  updated_at      INTEGER NOT NULL,
  PRIMARY KEY (symbol, ival, open_time)
);
CREATE TABLE IF NOT EXISTS premium_snapshots (
  t           INTEGER PRIMARY KEY,
  xaut        REAL NOT NULL,
  spot        REAL NOT NULL,
  premium     REAL NOT NULL,
  premium_pct REAL NOT NULL
);
|sql}
;;

let insert_sql =
  {sql|INSERT INTO gold_quotes
  (code, show_name, unit, quote_time, fetched_at,
   open_today, close_yesterday, highest_today, lowest_today,
   current_price, price_delta, price_delta_ratio)
  VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)|sql}
;;

let check_rc (db : Sqlite3.db) (rc : Sqlite3.Rc.t) : unit =
  match rc with
  | Sqlite3.Rc.OK | Sqlite3.Rc.DONE -> ()
  | _ ->
    raise
      (Failure
         (sprintf "SQLite error: %s (%s)" (Sqlite3.Rc.to_string rc) (Sqlite3.errmsg db)))
;;

let create ~(path : string) ?(busy_timeout_ms = 5000) () : t Or_error.t =
  Or_error.tag_arg
    (Or_error.try_with (fun () ->
       let db = Sqlite3.db_open path in
       Sqlite3.busy_timeout db busy_timeout_ms;
       check_rc db (Sqlite3.exec db schema);
       { db }))
    "Store.create"
    path
    String.sexp_of_t
;;

let close (t : t) : unit = ignore (Sqlite3.db_close t.db)

let insert (t : t) (quote : Quote.t) ~fetched_at () : unit Or_error.t =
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
         check_rc t.db (Sqlite3.step stmt)
       in
       ignore (Sqlite3.finalize stmt);
       result))
    "Store.insert"
    (quote, fetched_at)
    [%sexp_of: Quote.t * int]
;;

let recent_bounds_sql =
  {sql|SELECT COUNT(*), MIN(fetched_at), MAX(fetched_at)
  FROM gold_quotes WHERE code = ? AND fetched_at >= ?|sql}
;;

let recent_raw_sql =
  {sql|SELECT code, show_name, unit, quote_time, fetched_at,
         open_today, close_yesterday, highest_today, lowest_today,
         current_price, price_delta, price_delta_ratio
  FROM gold_quotes WHERE code = ? AND fetched_at >= ? ORDER BY id DESC LIMIT ?|sql}
;;

let recent_thinned_sql =
  {sql|SELECT code, show_name, unit, quote_time, MAX(fetched_at),
         open_today, close_yesterday, highest_today, lowest_today,
         current_price, price_delta, price_delta_ratio
  FROM gold_quotes WHERE code = ? AND fetched_at >= ?
  GROUP BY (fetched_at - ?) / ? ORDER BY 5 DESC|sql}
;;

type sample =
  { quote : Quote.t
  ; fetched_at : int
  }

let column_int (stmt : Sqlite3.stmt) (i : int) : int =
  Option.value (Int64.to_int (Sqlite3.column_int64 stmt i)) ~default:0
;;

let scalar3 (t : t) (sql : string) ~(params : (int * Sqlite3.Data.t) list) ()
  : int * int * int
  =
  let stmt = Sqlite3.prepare t.db sql in
  let result =
    List.iter params ~f:(fun (idx, data) -> check_rc t.db (Sqlite3.bind stmt idx data));
    match Sqlite3.step stmt with
    | Sqlite3.Rc.ROW -> column_int stmt 0, column_int stmt 1, column_int stmt 2
    | rc ->
      check_rc t.db rc;
      0, 0, 0
  in
  ignore (Sqlite3.finalize stmt);
  result
;;

let bucket_ms ~(min_t : int) ~(max_t : int) ~(points : int) : int =
  let span = Int.max 1 (max_t - min_t + 1) in
  Int.max 1 ((span + points - 1) / points)
;;

let bind_all (t : t) (stmt : Sqlite3.stmt) (params : (int * Sqlite3.Data.t) list) : unit =
  List.iter params ~f:(fun (idx, data) -> check_rc t.db (Sqlite3.bind stmt idx data))
;;

let recent (t : t) ~code ~points ?since () : sample list Or_error.t =
  let points = Int.max 1 points in
  let since_ms = Option.value since ~default:0 in
  Or_error.tag_arg
    (Or_error.try_with (fun () ->
       let count, min_t, max_t =
         scalar3
           t
           recent_bounds_sql
           ~params:
             [ 1, Sqlite3.Data.TEXT code; 2, Sqlite3.Data.INT (Int64.of_int since_ms) ]
           ()
       in
       let sql, params =
         if count <= points
         then
           ( recent_raw_sql
           , [ 1, Sqlite3.Data.TEXT code
             ; 2, Sqlite3.Data.INT (Int64.of_int since_ms)
             ; 3, Sqlite3.Data.INT (Int64.of_int points)
             ] )
         else
           ( recent_thinned_sql
           , [ 1, Sqlite3.Data.TEXT code
             ; 2, Sqlite3.Data.INT (Int64.of_int since_ms)
             ; 3, Sqlite3.Data.INT (Int64.of_int min_t)
             ; 4, Sqlite3.Data.INT (Int64.of_int (bucket_ms ~min_t ~max_t ~points))
             ] )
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
               }
             in
             loop (sample :: acc)
           | rc ->
             check_rc t.db rc;
             acc
         in
         bind_all t stmt params;
         loop []
       in
       ignore (Sqlite3.finalize stmt);
       result))
    "Store.recent"
    code
    String.sexp_of_t
;;

type kline =
  { symbol : string
  ; ival : string
  ; open_time : int
  ; close_time : int
  ; o : float
  ; h : float
  ; l : float
  ; c : float
  ; base_volume : float
  ; quote_volume : float
  ; trades : int
  ; taker_buy_base : float
  ; taker_buy_quote : float
  ; closed : bool
  }

let upsert_kline_sql =
  {sql|INSERT INTO binance_klines
  (symbol, ival, open_time, close_time, o, h, l, c,
   base_volume, quote_volume, trades, taker_buy_base, taker_buy_quote,
   closed, updated_at)
  VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
  ON CONFLICT (symbol, ival, open_time) DO UPDATE SET
    close_time = excluded.close_time,
    o = excluded.o, h = excluded.h, l = excluded.l, c = excluded.c,
    base_volume = excluded.base_volume, quote_volume = excluded.quote_volume,
    trades = excluded.trades,
    taker_buy_base = excluded.taker_buy_base,
    taker_buy_quote = excluded.taker_buy_quote,
    closed = excluded.closed, updated_at = excluded.updated_at|sql}
;;

let upsert_klines (t : t) (klines : kline list) ~now_ms : unit Or_error.t =
  Or_error.tag_arg
    (Or_error.try_with (fun () ->
       let stmt = Sqlite3.prepare t.db upsert_kline_sql in
       let result =
         List.iter klines ~f:(fun k ->
           let bind idx (data : Sqlite3.Data.t) =
             check_rc t.db (Sqlite3.bind stmt idx data)
           in
           bind 1 (Sqlite3.Data.TEXT k.symbol);
           bind 2 (Sqlite3.Data.TEXT k.ival);
           bind 3 (Sqlite3.Data.INT (Int64.of_int k.open_time));
           bind 4 (Sqlite3.Data.INT (Int64.of_int k.close_time));
           bind 5 (Sqlite3.Data.FLOAT k.o);
           bind 6 (Sqlite3.Data.FLOAT k.h);
           bind 7 (Sqlite3.Data.FLOAT k.l);
           bind 8 (Sqlite3.Data.FLOAT k.c);
           bind 9 (Sqlite3.Data.FLOAT k.base_volume);
           bind 10 (Sqlite3.Data.FLOAT k.quote_volume);
           bind 11 (Sqlite3.Data.INT (Int64.of_int k.trades));
           bind 12 (Sqlite3.Data.FLOAT k.taker_buy_base);
           bind 13 (Sqlite3.Data.FLOAT k.taker_buy_quote);
           bind 14 (Sqlite3.Data.INT (if k.closed then 1L else 0L));
           bind 15 (Sqlite3.Data.INT (Int64.of_int now_ms));
           check_rc t.db (Sqlite3.step stmt);
           check_rc t.db (Sqlite3.reset stmt))
       in
       ignore (Sqlite3.finalize stmt);
       result))
    "Store.upsert_klines"
    (List.map klines ~f:(fun k -> k.symbol, k.ival, k.open_time))
    [%sexp_of: (string * string * int) list]
;;

let klines_bounds_sql =
  {sql|SELECT COUNT(*), MIN(open_time), MAX(open_time)
  FROM binance_klines WHERE symbol = ? AND ival = ? AND open_time >= ?|sql}
;;

let klines_sql =
  {sql|SELECT symbol, ival, open_time, close_time, o, h, l, c,
          base_volume, quote_volume, trades, taker_buy_base, taker_buy_quote,
          closed
  FROM binance_klines WHERE symbol = ? AND ival = ? AND open_time >= ?
  ORDER BY open_time LIMIT ?|sql}
;;

let klines_thinned_sql =
  {sql|WITH grp AS (
  SELECT MIN(open_time) AS first_t, MAX(open_time) AS last_t,
         MAX(h) AS h, MIN(l) AS l,
         SUM(base_volume) AS bv, SUM(quote_volume) AS qv,
         SUM(trades) AS tr, SUM(taker_buy_base) AS tbb,
         SUM(taker_buy_quote) AS tbq
  FROM binance_klines
  WHERE symbol = ?1 AND ival = ?2 AND open_time >= ?3
  GROUP BY (open_time - ?4) / ?5
)
SELECT ?1, ?2, kf.open_time, kc.close_time,
       kf.o, grp.h, grp.l, kc.c,
       grp.bv, grp.qv, grp.tr, grp.tbb, grp.tbq,
       kc.closed
FROM grp
CROSS JOIN binance_klines kf
  ON kf.open_time = grp.first_t AND kf.symbol = ?1 AND kf.ival = ?2
CROSS JOIN binance_klines kc
  ON kc.open_time = grp.last_t AND kc.symbol = ?1 AND kc.ival = ?2
ORDER BY kf.open_time|sql}
;;

let klines (t : t) ~symbol ~ival ~points ?since () : kline list Or_error.t =
  let points = Int.max 1 points in
  let since_ms = Option.value since ~default:0 in
  Or_error.tag_arg
    (Or_error.try_with (fun () ->
       let count, min_t, max_t =
         scalar3
           t
           klines_bounds_sql
           ~params:
             [ 1, Sqlite3.Data.TEXT symbol
             ; 2, Sqlite3.Data.TEXT ival
             ; 3, Sqlite3.Data.INT (Int64.of_int since_ms)
             ]
           ()
       in
       let sql, params =
         if count <= points
         then
           ( klines_sql
           , [ 1, Sqlite3.Data.TEXT symbol
             ; 2, Sqlite3.Data.TEXT ival
             ; 3, Sqlite3.Data.INT (Int64.of_int since_ms)
             ; 4, Sqlite3.Data.INT (Int64.of_int points)
             ] )
         else
           ( klines_thinned_sql
           , [ 1, Sqlite3.Data.TEXT symbol
             ; 2, Sqlite3.Data.TEXT ival
             ; 3, Sqlite3.Data.INT (Int64.of_int since_ms)
             ; 4, Sqlite3.Data.INT (Int64.of_int min_t)
             ; 5, Sqlite3.Data.INT (Int64.of_int (bucket_ms ~min_t ~max_t ~points))
             ] )
       in
       let stmt = Sqlite3.prepare t.db sql in
       let result =
         let rec loop acc =
           match Sqlite3.step stmt with
           | Sqlite3.Rc.ROW ->
             let kline =
               { symbol = Sqlite3.column_text stmt 0
               ; ival = Sqlite3.column_text stmt 1
               ; open_time = column_int stmt 2
               ; close_time = column_int stmt 3
               ; o = Sqlite3.column_double stmt 4
               ; h = Sqlite3.column_double stmt 5
               ; l = Sqlite3.column_double stmt 6
               ; c = Sqlite3.column_double stmt 7
               ; base_volume = Sqlite3.column_double stmt 8
               ; quote_volume = Sqlite3.column_double stmt 9
               ; trades = column_int stmt 10
               ; taker_buy_base = Sqlite3.column_double stmt 11
               ; taker_buy_quote = Sqlite3.column_double stmt 12
               ; closed = Int.equal (column_int stmt 13) 1
               }
             in
             loop (kline :: acc)
           | rc ->
             check_rc t.db rc;
             List.rev acc
         in
         bind_all t stmt params;
         loop []
       in
       ignore (Sqlite3.finalize stmt);
       result))
    "Store.klines"
    (symbol, ival)
    [%sexp_of: string * string]
;;

let latest_kline_open_time (t : t) ~symbol ~ival () : int option Or_error.t =
  Or_error.tag_arg
    (Or_error.try_with (fun () ->
       let stmt =
         Sqlite3.prepare
           t.db
           "SELECT MAX(open_time) FROM binance_klines WHERE symbol = ? AND ival = ?"
       in
       let result =
         check_rc t.db (Sqlite3.bind_text stmt 1 symbol);
         check_rc t.db (Sqlite3.bind_text stmt 2 ival);
         match Sqlite3.step stmt with
         | Sqlite3.Rc.ROW ->
           if Sqlite3.column_is_null stmt 0 then None else Some (column_int stmt 0)
         | rc ->
           check_rc t.db rc;
           None
       in
       ignore (Sqlite3.finalize stmt);
       result))
    "Store.latest_kline_open_time"
    (symbol, ival)
    [%sexp_of: string * string]
;;

let oldest_unclosed_kline_open_time (t : t) ~symbol ~ival () : int option Or_error.t =
  Or_error.tag_arg
    (Or_error.try_with (fun () ->
       let stmt =
         Sqlite3.prepare
           t.db
           "SELECT MIN(open_time) FROM binance_klines WHERE symbol = ? AND ival = ? AND \
            closed = 0"
       in
       let result =
         check_rc t.db (Sqlite3.bind_text stmt 1 symbol);
         check_rc t.db (Sqlite3.bind_text stmt 2 ival);
         match Sqlite3.step stmt with
         | Sqlite3.Rc.ROW ->
           if Sqlite3.column_is_null stmt 0 then None else Some (column_int stmt 0)
         | rc ->
           check_rc t.db rc;
           None
       in
       ignore (Sqlite3.finalize stmt);
       result))
    "Store.oldest_unclosed_kline_open_time"
    (symbol, ival)
    [%sexp_of: string * string]
;;

let latest_kline_close (t : t) ~symbol ~ival () : float option Or_error.t =
  Or_error.tag_arg
    (Or_error.try_with (fun () ->
       let stmt =
         Sqlite3.prepare
           t.db
           "SELECT c FROM binance_klines WHERE symbol = ? AND ival = ? ORDER BY \
            open_time DESC LIMIT 1"
       in
       let result =
         check_rc t.db (Sqlite3.bind_text stmt 1 symbol);
         check_rc t.db (Sqlite3.bind_text stmt 2 ival);
         match Sqlite3.step stmt with
         | Sqlite3.Rc.ROW -> Some (Sqlite3.column_double stmt 0)
         | rc ->
           check_rc t.db rc;
           None
       in
       ignore (Sqlite3.finalize stmt);
       result))
    "Store.latest_kline_close"
    (symbol, ival)
    [%sexp_of: string * string]
;;

type premium =
  { t : int
  ; xaut : float
  ; spot : float
  ; premium : float
  ; premium_pct : float
  }

let insert_premium_sql =
  {sql|INSERT INTO premium_snapshots (t, xaut, spot, premium, premium_pct)
  VALUES (?, ?, ?, ?, ?)
  ON CONFLICT (t) DO UPDATE SET
    xaut = excluded.xaut, spot = excluded.spot,
    premium = excluded.premium, premium_pct = excluded.premium_pct|sql}
;;

let insert_premium (t : t) (p : premium) : unit Or_error.t =
  Or_error.tag_arg
    (Or_error.try_with (fun () ->
       let stmt = Sqlite3.prepare t.db insert_premium_sql in
       let result =
         check_rc t.db (Sqlite3.bind_int64 stmt 1 (Int64.of_int p.t));
         check_rc t.db (Sqlite3.bind_double stmt 2 p.xaut);
         check_rc t.db (Sqlite3.bind_double stmt 3 p.spot);
         check_rc t.db (Sqlite3.bind_double stmt 4 p.premium);
         check_rc t.db (Sqlite3.bind_double stmt 5 p.premium_pct);
         check_rc t.db (Sqlite3.step stmt)
       in
       ignore (Sqlite3.finalize stmt);
       result))
    "Store.insert_premium"
    p.t
    Int.sexp_of_t
;;

let premiums_bounds_sql =
  {sql|SELECT COUNT(*), MIN(t), MAX(t) FROM premium_snapshots WHERE t >= ?|sql}
;;

let premiums_sql =
  {sql|SELECT t, xaut, spot, premium, premium_pct
  FROM premium_snapshots WHERE t >= ? ORDER BY t DESC LIMIT ?|sql}
;;

let premiums_thinned_sql =
  {sql|SELECT MAX(t), xaut, spot, premium, premium_pct
  FROM premium_snapshots WHERE t >= ?
  GROUP BY (t - ?) / ? ORDER BY 1 DESC|sql}
;;

let premiums (t : t) ~points ?since () : premium list Or_error.t =
  let points = Int.max 1 points in
  let since_ms = Option.value since ~default:0 in
  Or_error.tag_arg
    (Or_error.try_with (fun () ->
       let count, min_t, max_t =
         scalar3
           t
           premiums_bounds_sql
           ~params:[ 1, Sqlite3.Data.INT (Int64.of_int since_ms) ]
           ()
       in
       let sql, params =
         if count <= points
         then
           ( premiums_sql
           , [ 1, Sqlite3.Data.INT (Int64.of_int since_ms)
             ; 2, Sqlite3.Data.INT (Int64.of_int points)
             ] )
         else
           ( premiums_thinned_sql
           , [ 1, Sqlite3.Data.INT (Int64.of_int since_ms)
             ; 2, Sqlite3.Data.INT (Int64.of_int min_t)
             ; 3, Sqlite3.Data.INT (Int64.of_int (bucket_ms ~min_t ~max_t ~points))
             ] )
       in
       let stmt = Sqlite3.prepare t.db sql in
       let result =
         let rec loop acc =
           match Sqlite3.step stmt with
           | Sqlite3.Rc.ROW ->
             let p =
               { t = column_int stmt 0
               ; xaut = Sqlite3.column_double stmt 1
               ; spot = Sqlite3.column_double stmt 2
               ; premium = Sqlite3.column_double stmt 3
               ; premium_pct = Sqlite3.column_double stmt 4
               }
             in
             loop (p :: acc)
           | rc ->
             check_rc t.db rc;
             acc
         in
         bind_all t stmt params;
         loop []
       in
       ignore (Sqlite3.finalize stmt);
       result))
    "Store.premiums"
    points
    Int.sexp_of_t
;;

let latest_spot_price (t : t) () : float option Or_error.t =
  Or_error.tag_arg
    (Or_error.try_with (fun () ->
       let stmt =
         Sqlite3.prepare
           t.db
           "SELECT current_price FROM gold_quotes ORDER BY id DESC LIMIT 1"
       in
       let result =
         match Sqlite3.step stmt with
         | Sqlite3.Rc.ROW ->
           let result = Float.of_string_opt (Sqlite3.column_text stmt 0) in
           ignore (Sqlite3.finalize stmt);
           result
         | rc ->
           check_rc t.db rc;
           ignore (Sqlite3.finalize stmt);
           None
       in
       result))
    "Store.latest_spot_price"
    ()
    (fun () -> Sexp.List [ Atom "latest_spot_price" ])
;;
