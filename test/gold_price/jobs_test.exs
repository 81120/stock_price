defmodule GoldPrice.JobsTest do
  use ExUnit.Case, async: true

  alias GoldPrice.Jobs

  test "build_premium computes premium and percentage" do
    premium = Jobs.build_premium(3000.0, 2940.0, 123)

    assert premium.t == 123
    assert premium.xaut == 3000.0
    assert premium.spot == 2940.0
    assert premium.premium == 60.0
    assert_in_delta premium.premium_pct, 60.0 / 2940.0 * 100.0, 1.0e-9
  end

  test "build_premium guards zero spot" do
    premium = Jobs.build_premium(3000.0, 0.0, 123)

    assert premium.premium == 3000.0
    assert premium.premium_pct == 0.0
  end
end
