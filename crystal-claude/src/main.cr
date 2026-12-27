require "./cli"

# The binary is built into bin/, one level below the map file.
default_file = Path[Process.executable_path || PROGRAM_NAME].parent.parent.join("states.json").to_s

exit CLI.run(ARGV, default_file, out: STDOUT, err: STDERR)
