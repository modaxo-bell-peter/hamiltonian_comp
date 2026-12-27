import java.io.{ByteArrayOutputStream, PrintStream}
import java.nio.charset.StandardCharsets.UTF_8
import java.nio.file.{Files, Path, Paths}
import scala.util.Random

/** A dependency-free test runner: `./test.sh`. */
object Tests:
  private var failures = 0
  private var count = 0

  private def test(name: String)(body: => Unit): Unit =
    count += 1
    val begin = System.nanoTime()
    val result =
      try
        body
        "ok  "
      catch
        case e @ (_: Exception | _: AssertionError | _: StackOverflowError) =>
          failures += 1
          println(s"     $e")
          "FAIL"
    println(f"$result $name (${(System.nanoTime() - begin) / 1e6}%.0f ms)")

  private def check(condition: Boolean, clue: => String = "check failed"): Unit =
    if !condition then throw AssertionError(clue)

  private val Threads = Seq(1, 2, 8)

  type Borders = Map[String, Seq[String]]

  private def borders(vertices: Seq[String], edges: Seq[(String, String)]): Borders =
    vertices.map(v => v -> edges.collect { case (`v`, w) => w; case (w, `v`) => w }.distinct).toMap

  private def solve(map: collection.Map[String, Seq[String]], start: String, threads: Int = 1,
      regions: Option[Seq[String]] = None): Option[Vector[String]] =
    val graph = Solver.Graph(map, start, regions).fold(e => throw AssertionError(e), identity)
    Solver.solve(graph, threads)

  private def checkRoute(map: collection.Map[String, Seq[String]], start: String,
      regions: Iterable[String], route: Vector[String]): Unit =
    check(route.head == start, s"starts at ${route.head}, not $start")
    check(route.size == regions.size && route.toSet == regions.toSet, s"wrong regions: $route")
    for Seq(a, b) <- route.sliding(2).filter(_.size == 2) do
      check(map(a).contains(b), s"$a and $b do not share a border")

  /** An independent, unpruned search to check the solver against. */
  private def bruteForce(map: Borders, start: String): Boolean =
    def go(at: String, seen: Set[String]): Boolean =
      seen.size == map.size || map(at).exists(w => !seen(w) && go(w, seen + w))
    go(start, Set(start))

  private def grid(rows: Int, columns: Int): Borders =
    val cells = for r <- 0 until rows; c <- 0 until columns yield (r, c)
    def name(r: Int, c: Int) = s"$r.$c"
    borders(
      cells.map(name),
      cells.flatMap { (r, c) =>
        Option.when(r + 1 < rows)(name(r, c) -> name(r + 1, c)).toList ++
          Option.when(c + 1 < columns)(name(r, c) -> name(r, c + 1))
      }
    )

  private def cli(args: String*): (Int, Vector[String], String) =
    val out = ByteArrayOutputStream()
    val err = ByteArrayOutputStream()
    val status = Cli.run(args.toList, PrintStream(out, true, UTF_8), PrintStream(err, true, UTF_8))
    (status, out.toString(UTF_8).linesIterator.toVector, err.toString(UTF_8))

  private def rejects(json: String, expected: String): Unit =
    try
      Loader.parse(json)
      check(false, s"accepted $json")
    catch case e: Loader.InvalidMap => check(e.getMessage.contains(expected), e.getMessage)

  def run(): Int =
    val data: Path = Paths.get("states.json")
    val map = Loader.load(data).borders

    test("data has the 48 contiguous states and DC") {
      check(map.size == 49, map.size.toString)
    }

    for t <- Threads do
      test(s"finds a route from DC with $t thread(s)") {
        val route = solve(map, "wdc", t).getOrElse(throw AssertionError("no route"))
        checkRoute(map, "wdc", map.keys, route)
      }

    test("every start region gives a valid route or none, the same for any thread count") {
      for start <- map.keys do
        val results = Threads.map(solve(map, start, _))
        results.flatten.foreach(checkRoute(map, start, map.keys, _))
        check(results.map(_.isDefined).distinct.size == 1, s"disagreement from $start")
    }

    test("Maine is a dead end, so it can start a route; New York is a cut vertex, so it cannot") {
      check(solve(map, "me").isDefined)
      check(solve(map, "ny").isEmpty)
    }

    test("a list of regions of interest restricts the route") {
      val regions = Seq("wdc", "md", "va", "wv", "pa", "de", "nj", "ny")
      for t <- Threads do
        checkRoute(map, "wdc", regions, solve(map, "wdc", t, Some(regions)).get)
      check(solve(map, "wdc", regions = Some(Seq("wdc", "md", "me"))).isEmpty, "disconnected")
      check(solve(map, "wdc", regions = Some(Seq("wdc"))).contains(Vector("wdc")), "single")
    }

    test("unknown regions and a start outside the list are errors") {
      check(Solver.Graph(map, "xx").isLeft)
      check(Solver.Graph(map, "wdc", Some(Seq("wdc", "xx"))).isLeft)
      check(Solver.Graph(map, "wdc", Some(Seq("md", "va"))).isLeft)
    }

    test("agrees with brute force on random maps") {
      val random = Random(1)
      for trial <- 1 to 3000 do
        val names = (0 until 1 + random.nextInt(9)).map(_.toString)
        val density = random.nextDouble()
        val edges = names.combinations(2).collect {
          case Seq(a, b) if random.nextDouble() < density => a -> b
        }.toSeq
        val graph = borders(names, edges)
        val threads = if trial % 10 == 0 then 4 else 1
        val route = solve(graph, "0", threads)
        check(route.isDefined == bruteForce(graph, "0"), s"trial $trial: $graph gave $route")
        route.foreach(checkRoute(graph, "0", names, _))
    }

    test("handles more than 64 regions") {
      val big = grid(12, 12)
      for t <- Threads do checkRoute(big, "0.0", big.keys, solve(big, "0.0", t).get)
    }

    test("a very long chain does not overflow the stack") {
      val names = (0 until 3000).map(_.toString)
      val chain = borders(names, names.zip(names.tail))
      checkRoute(chain, "0", names, solve(chain, "0").get)
    }

    test("exhausts a search with no answer, for any thread count") {
      // Both ends of an odd-sided grid are the majority colour, so a minority start fails.
      val odd = grid(5, 5)
      for t <- Threads do check(solve(odd, "0.1", t).isEmpty)
    }

    test("loader rejects bad data") {
      rejects("{", "invalid JSON")
      rejects("[]", "states")
      rejects("""{"states":{"a":1}}""", "not an object")
      rejects("""{"states":{"a":{"borders":[]}}}""", "name")
      rejects("""{"states":{"a":{"name":"A"}}}""", "borders array")
      rejects("""{"states":{"a":{"name":"A","borders":[1]}}}""", "not a string")
      rejects("""{"states":{"a":{"name":"A","borders":["a"]}}}""", "itself")
      rejects("""{"states":{"a":{"name":"A","borders":["b"]}}}""", "unknown")
      rejects("""{"states":{"a":{"name":"A","borders":["b"]},"b":{"name":"B","borders":[]}}}""",
        "mutual")
    }

    test("options are parsed and checked") {
      check(Cli.parse(Nil).exists(o => o.threads == 1 && o.start == "wdc"))
      check(Cli.parse(List("--threads", "4")).exists(_.threads == 4))
      for bad <- Seq(List("--threads"), List("--threads", "0"), List("--threads", "x"), List("-z"))
      do check(Cli.parse(bad).isLeft, bad.toString)
    }

    test("output is the route followed by the median time") {
      val (status, lines, _) = cli("--file", data.toString, "--threads", "2")
      check(status == 0 && lines.size == 2, lines.toString)
      checkRoute(map, "wdc", map.keys, lines.head.split("->").toVector)
      check(lines.last.matches("""Median time: \d+\.\d\d ms"""), lines.last)
    }

    test("reports when no route exists") {
      val (status, lines, _) = cli("--file", data.toString, "--start", "ny")
      check(status == 0 && lines.head == "No route exists", lines.toString)
      check(lines.last.startsWith("Median time: "))
    }

    test("reads the map from the file it is given") {
      val file = Files.createTempFile("map", ".json")
      try
        Files.writeString(file, """{"states":{"x":{"name":"X","borders":["y"]},
          "y":{"name":"Y","borders":["x"]}}}""")
        check(cli("--file", file.toString, "--start", "y")._2.head == "y->x")
      finally Files.delete(file)
      val (status, lines, err) = cli("--file", file.toString)
      check(status == 1 && lines.isEmpty && err.contains("cannot read"), err)
    }

    test("median") {
      check(Cli.median(Seq(3.0, 1.0, 2.0)) == 2.0)
      check(Cli.median(Seq(4.0, 1.0, 3.0, 2.0)) == 2.5)
    }

    println(s"${count - failures} of $count tests passed")
    failures

@main def runTests(): Unit =
  if Tests.run() != 0 then sys.exit(1)
