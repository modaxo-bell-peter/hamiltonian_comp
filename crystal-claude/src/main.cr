require "./cli"

# The binary lives in bin/, one level below the states file.
data = Process.executable_path.try do |exe|
  File.join(File.dirname(exe), "..", CLI::DEFAULT_DATA)
end

exit CLI.run(ARGV, STDOUT, STDERR, data || CLI::DEFAULT_DATA)
