defmodule GoldPrice.QuoteTest do
  use ExUnit.Case, async: true

  alias GoldPrice.Quote

  @body """
  var quote_json = {"JO_92233":{"showName":"伦敦金","unit":"美元/盎司","time":1762310400000,"q1":"2930.12","q2":"2925.5","q3":"2940.0","q4":"2910.0","q5":"2935.1","q70":"9.6","q80":"0.33"}};
  """

  test "unwrap strips the jsonp wrapper" do
    assert Quote.unwrap(@body) ==
             "{\"JO_92233\":{\"showName\":\"伦敦金\",\"unit\":\"美元/盎司\",\"time\":1762310400000,\"q1\":\"2930.12\",\"q2\":\"2925.5\",\"q3\":\"2940.0\",\"q4\":\"2910.0\",\"q5\":\"2935.1\",\"q70\":\"9.6\",\"q80\":\"0.33\"}}"
  end

  test "from_body parses a wrapped body" do
    quote = Quote.from_body(@body, "JO_92233")

    assert quote.code == "JO_92233"
    assert quote.show_name == "伦敦金"
    assert quote.unit == "美元/盎司"
    assert quote.time == 1_762_310_400_000
    assert quote.open_today == "2930.12"
    assert quote.close_yesterday == "2925.5"
    assert quote.current_price == "2935.1"
    assert quote.price_delta == "9.6"
    assert quote.price_delta_ratio == "0.33"
  end

  test "from_body accepts numeric fields" do
    body = """
    var quote_json = {"X":{"showName":"gold","unit":"u","time":123,"q1":1,"q2":2,"q3":3,"q4":4,"q5":5.5,"q70":6,"q80":7}};
    """

    quote = Quote.from_body(body, "X")

    assert quote.time == 123
    assert quote.open_today == "1"
    assert quote.current_price == "5.5"
  end

  test "from_body raises for unknown code" do
    body = """
    var quote_json = {"X":{"showName":"gold"}};
    """

    assert_raise KeyError, fn -> Quote.from_body(body, "Y") end
  end
end
