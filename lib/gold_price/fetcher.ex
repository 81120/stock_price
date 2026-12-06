defmodule GoldPrice.Fetcher do
  @moduledoc """
  Fetches spot gold quotes from the upstream quote API used by cngold.org.
  """

  alias GoldPrice.Quote

  @referer "https://www.cngold.org/"
  @host "api.jijinhao.com"
  @path "/quoteCenter/realTime.htm"

  def fetch_quote(code) when is_binary(code) do
    case Req.get("http://#{@host}#{@path}",
           params: [
             codes: code,
             isClc: "true",
             _: System.system_time(:millisecond)
           ],
           headers: [{"referer", @referer}]
         ) do
      {:ok, %Req.Response{status: 200, body: body}} when is_binary(body) ->
        {:ok, Quote.from_body(body, code)}

      {:ok, %Req.Response{status: status}} ->
        {:error, {:http, status}}

      {:error, reason} ->
        {:error, reason}
    end
  end
end
