defmodule Hamiltonian.Loader do
  @moduledoc """
  Reads and validates a states file, producing an adjacency map
  `%{code => [neighbouring codes]}`. Knows nothing about route finding.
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
      {:ok, %{"states" => states}} when is_map(states) -> validate(states)
      {:ok, _} -> {:error, ~s(expected a top-level "states" object)}
      {:error, reason} -> {:error, "invalid JSON: #{inspect(reason)}"}
    end
  end

  @doc """
  Restricts the graph to `regions`. Borders leading outside the list are dropped.
  """
  @spec restrict(graph, [String.t()]) :: {:ok, graph} | {:error, String.t()}
  def restrict(graph, regions) do
    case Enum.reject(regions, &Map.has_key?(graph, &1)) do
      [] ->
        keep = MapSet.new(regions)

        {:ok,
         Map.new(keep, fn code -> {code, Enum.filter(graph[code], &MapSet.member?(keep, &1))} end)}

      unknown ->
        {:error, "unknown region(s): #{Enum.join(unknown, ", ")}"}
    end
  end

  defp validate(states) do
    with :ok <- each(states, &check_shape/1),
         :ok <- each(states, &check_borders(&1, states)) do
      {:ok, Map.new(states, fn {code, %{"borders" => b}} -> {code, Enum.uniq(b)} end)}
    end
  end

  defp each(states, check) do
    Enum.find_value(states, :ok, fn entry ->
      case check.(entry) do
        :ok -> nil
        error -> error
      end
    end)
  end

  defp check_shape({code, %{"name" => name, "borders" => borders}})
       when is_binary(name) and is_list(borders) do
    if Enum.all?(borders, &is_binary/1),
      do: :ok,
      else: {:error, "region #{code}: borders must be strings"}
  end

  defp check_shape({code, _}),
    do: {:error, ~s(region #{code}: needs a string "name" and a list "borders")}

  defp check_borders({code, %{"borders" => borders}}, states) do
    Enum.find_value(borders, :ok, fn other ->
      cond do
        other == code -> {:error, "region #{code} borders itself"}
        not Map.has_key?(states, other) -> {:error, "region #{code}: unknown border #{other}"}
        code not in states[other]["borders"] -> {:error, "border #{code}-#{other} is not mutual"}
        true -> nil
      end
    end)
  end
end
