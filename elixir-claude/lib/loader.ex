defmodule Tour.Loader do
  @moduledoc """
  Reads and validates the region map.

  A map is returned as `%{code => [neighbouring codes]}`.
  """

  @type graph :: %{String.t() => [String.t()]}

  @spec load(Path.t()) :: {:ok, graph} | {:error, String.t()}
  def load(path) do
    case File.read(path) do
      {:ok, text} -> parse(text)
      {:error, reason} -> {:error, "cannot read #{path}: #{:file.format_error(reason)}"}
    end
  end

  @spec parse(binary) :: {:ok, graph} | {:error, String.t()}
  def parse(text) do
    case JSON.decode(text) do
      {:ok, %{"states" => states}} when is_map(states) -> build(states)
      {:ok, _} -> {:error, ~s(expected an object with a "states" object)}
      {:error, reason} -> {:error, "invalid JSON: #{inspect(reason)}"}
    end
  end

  @doc "Keeps only the given regions, and the borders between them."
  @spec restrict(graph, [String.t()]) :: {:ok, graph} | {:error, String.t()}
  def restrict(graph, codes) do
    case Enum.reject(codes, &Map.has_key?(graph, &1)) do
      [] ->
        keep = MapSet.new(codes)

        {:ok,
         Map.new(keep, fn code ->
           {code, Enum.filter(graph[code], &MapSet.member?(keep, &1))}
         end)}

      unknown ->
        {:error, "unknown region(s): #{Enum.join(unknown, ", ")}"}
    end
  end

  defp build(states) do
    with :ok <- each(states, &check_region/1),
         graph = Map.new(states, fn {code, %{"borders" => b}} -> {code, b} end),
         :ok <- each(graph, &check_borders(&1, graph)) do
      {:ok, graph}
    end
  end

  # Applies `check` to every item, stopping at the first error.
  defp each(items, check) do
    Enum.reduce_while(items, :ok, fn item, :ok ->
      case check.(item) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp check_region({code, %{"name" => name, "borders" => borders}})
       when is_binary(name) and is_list(borders) do
    cond do
      code == "" -> {:error, "empty region code"}
      not Enum.all?(borders, &is_binary/1) -> {:error, "#{code}: borders must be strings"}
      true -> :ok
    end
  end

  defp check_region({code, _}),
    do: {:error, ~s(#{code}: needs a string "name" and a list "borders")}

  defp check_borders({code, borders}, graph) do
    cond do
      code in borders ->
        {:error, "#{code} borders itself"}

      Enum.uniq(borders) != borders ->
        {:error, "#{code} lists a border twice"}

      true ->
        each(borders, fn other ->
          cond do
            not Map.has_key?(graph, other) -> {:error, "#{code} borders unknown region #{other}"}
            code not in graph[other] -> {:error, "border #{code}-#{other} is not mutual"}
            true -> :ok
          end
        end)
    end
  end
end
