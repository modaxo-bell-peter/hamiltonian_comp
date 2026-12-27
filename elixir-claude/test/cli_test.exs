defmodule Hamiltonian.CLITest do
  use ExUnit.Case, async: true

  alias Hamiltonian.CLI

  @median ~r/\AMedian time: \d+\.\d\d ms\z/

  defp run(args), do: CLI.run(["--file", Support.states_file() | args])

  defp lines(args) do
    assert {:ok, output} = run(args)
    String.split(output, "\n")
  end

  test "prints the route then the median time" do
    assert [route, time] = lines([])
    assert String.starts_with?(route, "wdc->")
    assert Support.valid_route?(Support.usa(), "wdc", String.split(route, "->"))
    assert time =~ @median
  end

  test "accepts a start region and a list of regions" do
    assert [route, _] = lines(["--start", "md", "--regions", "wdc,md,va", "--threads", "2"])
    assert route in ["md->wdc->va", "md->va->wdc"]
  end

  test "says when there is no route" do
    assert ["No route exists", time] = lines(["--start", "ny"])
    assert time =~ @median
  end

  test "rejects bad arguments" do
    for args <- [
          ["--threads", "0"],
          ["--threads", "x"],
          ["--bogus"],
          ["--start", "zz"],
          ["extra"]
        ] do
      assert {:error, _} = run(args)
    end
  end

  # End to end, from a clean build, through run.sh from another directory.
  @tag timeout: 120_000
  test "run.sh builds and runs" do
    script = Path.expand("../run.sh", __DIR__)

    for threads <- ["1", "4"] do
      {out, 0} = System.cmd(script, ["--threads", threads], cd: System.tmp_dir!())
      assert [route, time] = String.split(out, "\n", trim: true)
      assert String.starts_with?(route, "wdc->")
      assert time =~ @median
    end
  end
end
