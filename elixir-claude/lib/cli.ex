defmodule Hamiltonian.CLI do
  @moduledoc "Command line handling, timing and output."

  alias Hamiltonian.{Finder, Loader}

  @runs 10
  @usage """
  usage: run.sh [--threads N] [--start CODE] [--regions CODE,CODE,...] [--file PATH]
    --threads N     number of cores to use (default 1)
    --start CODE    region to start from (default wdc)
    --regions LIST  comma-separated regions to tour (default: all in the file)
    --file PATH     states file (default: states.json next to run.sh)\
  """

  def main(argv) do
    case run(argv) do
      {:ok, output} ->
        IO.puts(output)

      {:error, message} ->
        IO.puts(:stderr, "error: #{message}")
        System.halt(1)
    end
  end

  @doc "Does everything but print: returns the program's output or an error."
  def run(argv) do
    with {:ok, opts} <- parse_args(argv),
         {:ok, graph} <- Loader.load(opts[:file]),
         {:ok, graph} <- select(graph, opts[:regions]),
         :ok <- check_start(graph, opts[:start]) do
      threads = min(opts[:threads], System.schedulers_online())
      {result, median} = measure(graph, opts[:start], threads)

      line =
        case result do
          {:ok, route} -> Enum.join(route, "->")
          :none -> "No route exists"
        end

      {:ok, "#{line}\nMedian time: #{:erlang.float_to_binary(median, decimals: 2)} ms"}
    end
  end

  def parse_args(argv) do
    strict = [threads: :integer, start: :string, regions: :string, file: :string]

    case OptionParser.parse(argv, strict: strict) do
      {opts, [], []} ->
        defaults = [
          threads: 1,
          start: "wdc",
          regions: nil,
          file: System.get_env("STATES_FILE", "states.json")
        ]

        opts = Keyword.merge(defaults, opts)

        if opts[:threads] >= 1,
          do: {:ok, opts},
          else: {:error, "--threads must be at least 1\n#{@usage}"}

      _ ->
        {:error, "bad arguments\n#{@usage}"}
    end
  end

  defp select(graph, nil), do: {:ok, graph}

  defp select(graph, list),
    do: Loader.restrict(graph, String.split(list, [",", " "], trim: true))

  defp check_start(graph, start) do
    if Map.has_key?(graph, start),
      do: :ok,
      else: {:error, "start region #{start} is not among the regions (see --start)"}
  end

  # Times the route finder alone; returns its (last) result and the median in ms.
  defp measure(graph, start, threads) do
    samples =
      for _ <- 1..@runs do
        begin = System.monotonic_time()
        result = Finder.find(graph, start, threads)
        elapsed = System.monotonic_time() - begin
        {System.convert_time_unit(elapsed, :native, :nanosecond) / 1.0e6, result}
      end

    times = samples |> Enum.map(&elem(&1, 0)) |> Enum.sort()
    median = (Enum.at(times, div(@runs, 2) - 1) + Enum.at(times, div(@runs, 2))) / 2
    {samples |> List.last() |> elem(1), median}
  end
end
