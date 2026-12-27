defmodule Tour.CLI do
  @moduledoc "Command line interface."

  alias Tour.{Finder, Loader}

  @runs 10
  @usage """
  usage: run.sh [--start CODE] [--regions CODE,CODE,...] [--file PATH]

    --start    region to start from (default: wdc)
    --regions  visit only these regions (default: all); must include the start
    --file     map to read (default: states.json beside the program)
  """

  def main(args) do
    case run(args) do
      {:ok, output} ->
        IO.write(output)

      {:error, message} ->
        IO.puts(:stderr, "error: #{message}")
        System.halt(1)
    end
  end

  @doc "Does everything except printing and exiting."
  @spec run([String.t()]) :: {:ok, iodata} | {:error, String.t()}
  def run(args) do
    switches = [start: :string, regions: :string, file: :string, help: :boolean]

    case OptionParser.parse(args, strict: switches) do
      {opts, [], []} ->
        if opts[:help], do: {:ok, @usage}, else: solve(opts)

      _ ->
        {:error, "bad arguments\n" <> @usage}
    end
  end

  defp solve(opts) do
    start = Keyword.get(opts, :start, "wdc")

    with {:ok, graph} <- Loader.load(opts[:file] || default_file()),
         {:ok, graph} <- select(graph, opts[:regions]),
         :ok <- check_start(graph, start) do
      {result, median} = timed(fn -> Finder.find(graph, start) end)

      route =
        case result do
          {:ok, path} -> Enum.join(path, "->")
          :none -> "No route exists"
        end

      {:ok, [route, "\nMedian time: ", :erlang.float_to_binary(median, decimals: 2), " ms\n"]}
    end
  end

  defp select(graph, nil), do: {:ok, graph}

  defp select(graph, list),
    do: Loader.restrict(graph, String.split(list, [",", " "], trim: true))

  defp check_start(graph, start) do
    if Map.has_key?(graph, start),
      do: :ok,
      else: {:error, "start region #{start} is not among the regions"}
  end

  # Runs `fun` several times; returns the last result and the median time in ms.
  defp timed(fun) do
    runs = for _ <- 1..@runs, do: :timer.tc(fun, :microsecond)
    times = runs |> Enum.map(&elem(&1, 0)) |> Enum.sort()
    # With an even number of runs, the median is the mean of the middle two.
    [a, b] = Enum.slice(times, div(@runs, 2) - 1, 2)
    {_, result} = List.last(runs)
    {result, (a + b) / 2000}
  end

  # The escript is built in the project directory, next to states.json.
  defp default_file do
    :escript.script_name() |> to_string() |> Path.dirname() |> Path.join("states.json")
  end
end
