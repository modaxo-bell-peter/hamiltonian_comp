defmodule Tour.CLITest do
  use ExUnit.Case

  import Tour.TestHelper
  alias Tour.CLI

  defp run(args) do
    case CLI.run(["--file", states_file() | args]) do
      {:ok, output} -> {:ok, IO.iodata_to_binary(output)}
      error -> error
    end
  end

  defp lines(args) do
    {:ok, output} = run(args)
    String.split(output, "\n", trim: true)
  end

  test "prints a route from wdc, then the median time" do
    assert [route, time] = lines([])
    assert valid_route?(us(), "wdc", String.split(route, "->"))
    assert time =~ ~r/^Median time: \d+\.\d\d ms$/
  end

  test "accepts another start and list of regions" do
    assert ["de->md->wdc", _] = lines(["--start", "de", "--regions", "wdc,md,de"])
  end

  test "says when there is no route" do
    assert ["No route exists", "Median time: " <> _] = lines(["--regions", "wdc,me"])
  end

  test "reads whatever map it is given" do
    path = Path.join(System.tmp_dir!(), "tour-#{System.unique_integer([:positive])}.json")

    File.write!(path, ~s({"states": {"x": {"name": "X", "borders": ["y"]},
                                     "y": {"name": "Y", "borders": ["x"]}}}))

    on_exit(fn -> File.rm(path) end)

    assert {:ok, output} = CLI.run(["--file", path, "--start", "y"])
    assert IO.iodata_to_binary(output) =~ "y->x\n"
  end

  test "reports errors" do
    assert {:error, "start region zz" <> _} = run(["--start", "zz"])
    assert {:error, "start region wdc" <> _} = run(["--regions", "md,va"])
    assert {:error, "unknown region" <> _} = run(["--regions", "wdc,zz"])
    assert {:error, "bad arguments" <> _} = run(["--nope"])
    assert {:error, "bad arguments" <> _} = run(["extra"])
  end

  @tag timeout: 120_000
  test "run.sh builds and runs from another directory" do
    script = Path.expand("../run.sh", __DIR__)

    {output, 0} =
      System.cmd(script, ["--start", "me"], cd: System.tmp_dir!(), env: [{"MIX_ENV", nil}])

    assert [route, "Median time: " <> _] = String.split(output, "\n", trim: true)
    assert valid_route?(us(), "me", String.split(route, "->"))
  end
end
