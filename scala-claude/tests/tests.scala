/** Tests, written as a plain program because Scala ships without a test framework. */
package tour

import java.nio.file.Path
import scala.collection.immutable.ListMap
import scala.util.{Random, Try}

private val data = sys.env.getOrElse("TOUR_DATA", "states.json")

private var failures = 0

private def test(name: String)(body: => Unit): Unit =
  Try(body).fold(
    e =>
      failures += 1
      println(s"FAIL $name: $e"),
    _ => println(s"ok   $name")
  )

private def usMap: RegionMap = Loader.load(Path.of(data)).fold(sys.error, identity)

/** Independent check of the four conditions of the task. */
private def assertRoute(map: RegionMap, start: String, route: Vector[String]): Unit =
  assert(route.head == start, s"starts at ${route.head}, not $start")
  assert(route.sorted == map.codes.sorted, "does not visit every region exactly once")
  route.zip(route.tail).foreach((a, b) => assert(map.borders(a).contains(b), s"$a-$b is no border"))

private def graph(vertices: Int, edges: Seq[(Int, Int)]): RegionMap =
  def code(i: Int) = s"${('a' + i / 26).toChar}${('a' + i % 26).toChar}"
  RegionMap(ListMap.from((0 until vertices).map { v =>
    val next = edges.collect { case (`v`, w) => w; case (w, `v`) => w }.distinct
    code(v) -> next.map(code).toVector
  }))

private def bruteForce(map: RegionMap, at: String, seen: Set[String]): Boolean =
  seen.size == map.codes.size ||
    map.borders(at).exists(n => !seen(n) && bruteForce(map, n, seen + n))

private def grid(rows: Int, columns: Int): RegionMap =
  val cells = for r <- 0 until rows; c <- 0 until columns yield (r, c)
  graph(
    rows * columns,
    cells.flatMap { (r, c) =>
      val here = r * columns + c
      Option.when(c + 1 < columns)(here -> (here + 1)) ++
        Option.when(r + 1 < rows)(here -> (here + columns))
    }
  )

private def checkFound(map: RegionMap, start: String): Unit =
  val route = Finder.findRoute(map, start)
  assert(route.isDefined, s"no route from $start")
  assertRoute(map, start, route.get)

private def lines(args: String*): Vector[String] =
  Cli.run(args.toList, data).fold(sys.error, identity)

@main def runTests(): Unit =
  test("the data loads as 49 regions") {
    assert(usMap.codes.size == 49)
  }

  test("a route from wdc meets all four conditions") {
    checkFound(usMap, "wdc")
  }

  test("every start region gives a valid route or none, within 10 s") {
    val map = usMap
    val (_, millis) = Cli.timed(1) {
      map.codes.foreach(s => Finder.findRoute(map, s).foreach(assertRoute(map, s, _)))
    }
    assert(millis.head < 10_000, s"took ${millis.head} ms")
  }

  test("a dead end beside the start means no route (nh, because of me)") {
    assert(Finder.findRoute(usMap, "nh").isEmpty)
  }

  test("a subset of regions is toured without leaving it") {
    val map = usMap.restrict(Seq("wdc", "md", "va", "wv", "pa", "de", "nj", "ny")).toOption.get
    checkFound(map, "wdc")
    checkFound(map, "ny")
  }

  test("a disconnected subset has no route; a single region has a trivial one") {
    val apart = usMap.restrict(Seq("wdc", "ca")).toOption.get
    assert(Finder.findRoute(apart, "wdc").isEmpty)
    val alone = usMap.restrict(Seq("me")).toOption.get
    assert(Finder.findRoute(alone, "me").contains(Vector("me")))
  }

  test("agrees with brute force on 3000 random graphs") {
    val random = Random(1)
    for _ <- 1 to 3000 do
      val n = 1 + random.nextInt(9)
      val density = random.nextDouble()
      val map = graph(n, for a <- 0 until n; b <- a + 1 until n if random.nextDouble() < density yield a -> b)
      val start = map.codes(random.nextInt(n))
      val route = Finder.findRoute(map, start)
      assert(route.isDefined == bruteForce(map, start, Set(start)), s"$start in ${map.borders}")
      route.foreach(assertRoute(map, start, _))
  }

  test("handles more than 64 regions, with and without a route") {
    checkFound(grid(10, 12), "aa")
    // On a grid with an odd number of cells, the wrong colour of start has no route.
    assert(Finder.findRoute(grid(9, 9), "ab").isEmpty)
  }

  test("the loader rejects bad input") {
    val bad = Seq(
      "not json",
      "[]",
      "{}",
      """{"states":{}}""",
      """{"states":{"A":{"name":"A","borders":[]}}}""",
      """{"states":{"aa":{"borders":[]}}}""",
      """{"states":{"aa":{"name":"A"}}}""",
      """{"states":{"aa":{"name":"A","borders":[1]}}}""",
      """{"states":{"aa":{"name":"A","borders":["aa"]}}}""",
      """{"states":{"aa":{"name":"A","borders":["bb"]}}}""",
      """{"states":{"aa":{"name":"A","borders":["bb"]},"bb":{"name":"B","borders":[]}}}""",
      """{"states":{"aa":{"name":"A","borders":["bb","bb"]},"bb":{"name":"B","borders":["aa"]}}}"""
    )
    bad.foreach(text => assert(Loader.parse(text).isLeft, s"accepted $text"))
    assert(Loader.load(Path.of("no-such-file.json")).isLeft)
  }

  test("output is the route then the median time") {
    val Vector(route, time) = lines(): @unchecked
    assertRoute(usMap, "wdc", route.split("->").toVector)
    assert(time.matches("""Median time: \d+\.\d\d ms"""), time)
  }

  test("--start, --regions and --file are honoured") {
    assert(lines("--start", "me").head.startsWith("me->"))
    assert(lines("--regions", "wdc,md,va").head.split("->").length == 3)
    assert(lines("--start", "nh").head == "No route exists")
    assert(lines("--file", data).head.startsWith("wdc->"))
  }

  test("bad arguments are errors") {
    val bad = Seq(
      List("--start", "zz"),
      List("--regions", "wdc,zz"),
      List("--regions", "md,va"), // leaves out the start
      List("--regions", ","),
      List("--file", "no-such-file.json"),
      List("--start"),
      List("surprise")
    )
    bad.foreach(args => assert(Cli.run(args, data).isLeft, s"accepted $args"))
  }

  test("median of even and odd counts") {
    assert(Cli.median(Vector(4.0, 1.0, 3.0, 2.0)) == 2.5)
    assert(Cli.median(Vector(3.0, 1.0, 2.0)) == 2.0)
  }

  if failures > 0 then
    println(s"$failures test(s) failed")
    sys.exit(1)
