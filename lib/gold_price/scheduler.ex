defmodule GoldPrice.Scheduler do
  @moduledoc """
  Cron scheduler (Quantum) that triggers the jobs in `GoldPrice.Jobs`
  on the schedules configured under `config :gold_price, GoldPrice.Scheduler`.
  """

  use Quantum, otp_app: :gold_price
end
