defmodule GoldPrice.Application do
  use Application

  @impl true
  def start(_type, _args) do
    children =
      if Application.get_env(:gold_price, :start_children, true) do
        [
          {GoldPrice.Store,
           [db_path: Application.get_env(:gold_price, :db_path)]},
          GoldPrice.BinanceWS,
          GoldPrice.Scheduler,
          {Bandit,
           plug: GoldPrice.Web,
           scheme: :http,
           ip: {127, 0, 0, 1},
           port: Application.get_env(:gold_price, :port, 8080)}
        ]
      else
        []
      end

    Supervisor.start_link(children,
      strategy: :one_for_one,
      name: GoldPrice.Supervisor
    )
  end
end
