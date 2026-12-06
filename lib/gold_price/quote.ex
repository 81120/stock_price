defmodule GoldPrice.Quote do
  @enforce_keys [
    :code,
    :show_name,
    :unit,
    :time,
    :open_today,
    :close_yesterday,
    :highest_today,
    :lowest_today,
    :current_price,
    :price_delta,
    :price_delta_ratio
  ]

  defstruct @enforce_keys

  @type t :: %__MODULE__{
          code: String.t(),
          show_name: String.t(),
          unit: String.t(),
          time: integer(),
          open_today: String.t(),
          close_yesterday: String.t(),
          highest_today: String.t(),
          lowest_today: String.t(),
          current_price: String.t(),
          price_delta: String.t(),
          price_delta_ratio: String.t()
        }

  @wrapper "var quote_json = "

  def unwrap(body) do
    body = String.trim(body)

    body =
      if String.starts_with?(body, @wrapper) do
        body |> String.slice(String.length(@wrapper)..-1//1) |> String.trim()
      else
        body
      end

    if String.ends_with?(body, ";") do
      String.slice(body, 0..-2//1) |> String.trim()
    else
      body
    end
  end

  def from_body(body, code) when is_binary(body) and is_binary(code) do
    body |> unwrap() |> Jason.decode!() |> from_json(code)
  end

  defp from_json(json, code) when is_map(json) do
    inner = Map.fetch!(json, code)

    %__MODULE__{
      code: code,
      show_name: string_field(inner, "showName"),
      unit: string_field(inner, "unit"),
      time: int_field(inner, "time"),
      open_today: string_field(inner, "q1"),
      close_yesterday: string_field(inner, "q2"),
      highest_today: string_field(inner, "q3"),
      lowest_today: string_field(inner, "q4"),
      current_price: string_field(inner, "q5"),
      price_delta: string_field(inner, "q70"),
      price_delta_ratio: string_field(inner, "q80")
    }
  end

  defp string_field(inner, key) do
    case Map.fetch!(inner, key) do
      value when is_binary(value) -> value
      value when is_integer(value) -> Integer.to_string(value)
      value when is_float(value) -> Float.to_string(value)
    end
  end

  defp int_field(inner, key) do
    case Map.fetch!(inner, key) do
      value when is_integer(value) -> value
      value when is_float(value) -> trunc(value)
      value when is_binary(value) -> String.to_integer(value)
    end
  end
end
