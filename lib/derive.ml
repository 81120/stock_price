(** Numerical derivatives of the price viewed as a function of time. *)

open Core

(** A price sample: [t] is milliseconds since the Unix epoch, [p] is the price
    in USD. *)
type pt =
  { t : int
  ; p : float
  }

let minute_ms = 60000.

let dt_minutes ~(later : pt) ~(earlier : pt) : float =
  Float.of_int (later.t - earlier.t) /. minute_ms
;;

(** [velocity ~cur prev] estimates the first derivative at [cur] (USD per
    minute) by a backward first difference against the previous sample
    [prev]. [None] when [prev] is missing or not strictly earlier than
    [cur]. *)
let velocity ~(cur : pt) (prev : pt option) : float option =
  match prev with
  | None -> None
  | Some prev ->
    let dt = dt_minutes ~later:cur ~earlier:prev in
    if Float.(dt <= 0.) then None else Some ((cur.p -. prev.p) /. dt)
;;

(** [acceleration ~cur ~prev1 ~prev2] estimates the second derivative at
    [cur] (USD per minute squared) with the non-uniform backward second
    difference over the samples [prev2], [prev1], [cur] in chronological
    order. [None] when either previous sample is missing or the times do not
    strictly increase. *)
let acceleration ~(cur : pt) ~(prev1 : pt option) ~(prev2 : pt option) : float option =
  match prev1, prev2 with
  | Some p1, Some p2 ->
    let h1 = dt_minutes ~later:p1 ~earlier:p2 in
    let h2 = dt_minutes ~later:cur ~earlier:p1 in
    if Float.(h1 <= 0. || h2 <= 0.)
    then None
    else
      Some
        (2.
         *. ((h2 *. p2.p) -. ((h1 +. h2) *. p1.p) +. (h1 *. cur.p))
         /. (h1 *. h2 *. (h1 +. h2)))
  | _ -> None
;;

let%test_unit _ =
  let pt t p = { t; p } in
  let min1 = 60000 in
  (* linear: price rises 1 USD per minute *)
  let cur = pt (3 * min1) 3903. in
  let prev = pt (2 * min1) 3902. in
  [%test_result: float option] (velocity ~cur (Some prev)) ~expect:(Some 1.);
  [%test_result: float option] (velocity ~cur None) ~expect:None;
  (* not strictly earlier -> no derivative *)
  [%test_result: float option] (velocity ~cur (Some (pt (3 * min1) 3902.))) ~expect:None;
  (* quadratic price p = t^2 (t in minutes): acceleration is 2 USD/min^2 *)
  let p2 = pt min1 1.
  and p1 = pt (2 * min1) 4.
  and cur = pt (3 * min1) 9. in
  [%test_result: float option]
    (acceleration ~cur ~prev1:(Some p1) ~prev2:(Some p2))
    ~expect:(Some 2.);
  (* uniform linear prices: acceleration is 0 *)
  let p2 = pt min1 3903.
  and p1 = pt (2 * min1) 3904.
  and cur = pt (3 * min1) 3905. in
  [%test_result: float option]
    (acceleration ~cur ~prev1:(Some p1) ~prev2:(Some p2))
    ~expect:(Some 0.);
  (* non-uniform spacing still yields the exact quadratic acceleration *)
  let p2 = pt (1 * min1) 1.
  and p1 = pt (3 * min1) 9.
  and cur = pt (6 * min1) 36. in
  [%test_result: float option]
    (acceleration ~cur ~prev1:(Some p1) ~prev2:(Some p2))
    ~expect:(Some 2.);
  (* missing previous samples *)
  [%test_result: float option]
    (acceleration ~cur ~prev1:None ~prev2:(Some p2))
    ~expect:None;
  [%test_result: float option]
    (acceleration ~cur ~prev1:(Some p1) ~prev2:None)
    ~expect:None
;;
