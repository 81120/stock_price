(** Numerical derivatives of the price viewed as a function of time. *)

open! Core

(** A price sample: [t] is milliseconds since the Unix epoch, [p] is the price
    in USD. *)
type pt =
  { t : int
  ; p : float
  }

(** [velocity ~cur prev] estimates the first derivative at [cur] (USD per
    minute) by a backward first difference against the previous sample
    [prev]. [None] when [prev] is missing or not strictly earlier than
    [cur]. *)
val velocity : cur:pt -> pt option -> float option

(** [acceleration ~cur ~prev1 ~prev2] estimates the second derivative at
    [cur] (USD per minute squared) with the non-uniform backward second
    difference over the samples [prev2], [prev1], [cur] in chronological
    order. [None] when either previous sample is missing or the times do not
    strictly increase. *)
val acceleration : cur:pt -> prev1:pt option -> prev2:pt option -> float option
