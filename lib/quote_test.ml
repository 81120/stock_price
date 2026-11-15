(** Unit tests for {!Quote} parsing. *)

open Core

let%test_unit _ =
  let body =
    {|var quote_json = {"JO_92233":{"showName":"现货黄金","unit":"元/克","time":1738000000000,"q1":"580.00","q2":"578.50","q3":"585.00","q4":"577.00","q5":"582.30","q70":"3.80","q80":"0.66"}};|}
  in
  match Quote.of_body ~code:"JO_92233" body with
  | Error error -> failwith (Error.to_string_hum error)
  | Ok t ->
    assert (String.equal t.Quote.show_name "现货黄金");
    assert (String.equal t.Quote.unit_ "元/克");
    assert (Int.equal t.Quote.time 1738000000000);
    assert (String.equal t.Quote.open_today "580.00");
    assert (String.equal t.Quote.close_yesterday "578.50");
    assert (String.equal t.Quote.highest_today "585.00");
    assert (String.equal t.Quote.lowest_today "577.00");
    assert (String.equal t.Quote.current_price "582.30");
    assert (String.equal t.Quote.price_delta "3.80");
    assert (String.equal t.Quote.price_delta_ratio "0.66")
;;

(* Bare JSON numbers are accepted where the API usually sends strings. *)
let%test_unit _ =
  let body =
    {|var quote_json = {"JO_92233":{"showName":"Gold","unit":"USD/oz","time":1738000000000,"q1":"1","q2":"2","q3":"3","q4":"4","q5":582.3,"q70":"5","q80":"6"}};|}
  in
  match Quote.of_body ~code:"JO_92233" body with
  | Error error -> failwith (Error.to_string_hum error)
  | Ok t -> assert (String.equal t.Quote.current_price "582.3")
;;

let%test _ = Result.is_error (Quote.of_body ~code:"JO_92233" "not json")

let%test _ =
  Result.is_error
    (Quote.of_body ~code:"NO_SUCH_CODE" {|var quote_json = {"JO_92233":{}}|})
;;

let%test _ =
  Result.is_error
    (Quote.of_body ~code:"JO_92233" {|var quote_json = {"JO_92233":{"showName":"Gold"}}|})
;;
