import java.util.concurrent.{ExecutorCompletionService, Executors, TimeUnit}
import java.util.concurrent.atomic.AtomicBoolean
import scala.collection.mutable.ArrayBuffer

/** Finds Hamiltonian paths: routes visiting every region exactly once from a given start. */
object Solver:

  /** Regions as the integers 0 until size, each with the indices of its neighbours. */
  final class Graph private (val codes: Vector[String], val adjacent: Array[Array[Int]], val start: Int):
    def size: Int = codes.size

  object Graph:
    /** The part of the map induced by `regions`; borders leading elsewhere are ignored. */
    def apply(
        borders: collection.Map[String, Seq[String]],
        start: String,
        regions: Option[Seq[String]] = None
    ): Either[String, Graph] =
      val codes = regions.fold(borders.keys.toVector)(_.toVector.distinct)
      val index = codes.zipWithIndex.toMap
      codes.find(!borders.contains(_)) match
        case Some(unknown) => Left(s"unknown region '$unknown'")
        case None =>
          index.get(start).toRight(s"start region '$start' is not among the regions").map { s =>
            val adjacent = codes.map(c => borders(c).flatMap(index.get).toArray).toArray
            new Graph(codes, adjacent, s)
          }

  /** The route as region codes, or None if there is none. */
  def solve(graph: Graph, threads: Int = 1): Option[Vector[String]] =
    require(threads >= 1, "threads must be at least 1")
    val path =
      if threads == 1 then Search(graph, AtomicBoolean(false)).from(Array(graph.start))
      else parallel(graph, threads)
    path.map(_.iterator.map(graph.codes).toVector)

  private val TasksPerThread = 32

  /** Splits the top of the search tree into many partial routes and searches them on a pool.
    * The first route found cancels the rest.
    */
  private def parallel(graph: Graph, threads: Int): Option[Array[Int]] =
    split(graph, threads * TasksPerThread) match
      case Left(route) => Some(route)
      case Right(prefixes) if prefixes.isEmpty => None
      case Right(prefixes) =>
        val found = AtomicBoolean(false)
        val pool = Executors.newFixedThreadPool(threads)
        try
          val results = ExecutorCompletionService[Option[Array[Int]]](pool)
          for prefix <- prefixes do
            results.submit { () =>
              val route = Search(graph, found).from(prefix)
              if route.isDefined then found.set(true)
              route
            }
          // get() rethrows anything a worker threw, so a failure is never read as "no route".
          Iterator
            .fill(prefixes.size)(results.take().get())
            .collectFirst { case Some(route) => route }
        finally
          found.set(true)
          pool.shutdown()
          pool.awaitTermination(Long.MaxValue, TimeUnit.NANOSECONDS): Unit

  /** Extends partial routes breadth first until there are at least `wanted` of them.
    * Left is a complete route met on the way; Right is the partial routes, best first.
    */
  private def split(graph: Graph, wanted: Int): Either[Array[Int], Vector[Array[Int]]] =
    var prefixes = Vector(Array(graph.start))
    var length = 1
    while length < graph.size && prefixes.nonEmpty && prefixes.size < wanted do
      prefixes = prefixes.flatMap { prefix =>
        Search(graph, AtomicBoolean(false)).extensions(prefix).map(prefix :+ _)
      }
      length += 1
    if length == graph.size then prefixes.headOption.toLeft(Vector.empty)
    else Right(prefixes)

  /** A depth-first search with its own mutable state, so each thread needs its own instance.
    *
    * It keeps an explicit stack, so very large maps cannot overflow the call stack.
    */
  private final class Search(graph: Graph, cancelled: AtomicBoolean):
    private val n = graph.size
    private val adjacent = graph.adjacent
    private val visited = new Array[Boolean](n)
    private val path = new Array[Int](n)
    private var length = 0

    // Scratch space for `feasible`, allocated once.
    private val discovered = new Array[Int](n)
    private val low = new Array[Int](n)
    private val parent = new Array[Int](n)
    private val nextEdge = new Array[Int](n)
    private val stack = new Array[Int](n)
    private val separates = new Array[Boolean](n)

    private def push(v: Int): Unit =
      visited(v) = true
      path(length) = v
      length += 1

    private def pop(): Unit =
      length -= 1
      visited(path(length)) = false

    /** A complete route beginning with `prefix`, if there is one. */
    def from(prefix: Array[Int]): Option[Array[Int]] =
      prefix.foreach(push)
      if !feasible(path(length - 1)) then None
      else if length == n then Some(path.clone())
      else
        // choices(d) holds the untried moves from the prefix extended by d moves.
        val choices = ArrayBuffer(moves(path(length - 1)))
        val tried = ArrayBuffer(0)
        while choices.nonEmpty && !cancelled.get() do
          val depth = choices.size - 1
          val options = choices(depth)
          val i = tried(depth)
          if i == options.length then
            choices.remove(depth)
            tried.remove(depth)
            if depth > 0 then pop()
          else
            tried(depth) = i + 1
            val next = options(i)
            push(next)
            if length == n then return Some(path.clone())
            else if feasible(next) then
              choices += moves(next)
              tried += 0
            else pop()
        None

    /** The moves worth trying after `prefix`, in the order they should be tried. */
    def extensions(prefix: Array[Int]): Vector[Int] =
      prefix.foreach(push)
      if feasible(path(length - 1)) then moves(path(length - 1)).toVector else Vector.empty

    /** Unvisited neighbours, those with the fewest onward moves first (Warnsdorff's rule). */
    private def moves(head: Int): Array[Int] =
      val around = adjacent(head)
      val keys = new Array[Long](around.length)
      var count = 0
      var i = 0
      while i < around.length do
        val v = around(i)
        if !visited(v) then
          var onward = 0
          var j = 0
          while j < adjacent(v).length do
            if !visited(adjacent(v)(j)) then onward += 1
            j += 1
          keys(count) = (onward.toLong << 32) | v
          count += 1
        i += 1
      java.util.Arrays.sort(keys, 0, count)
      val result = new Array[Int](count)
      i = 0
      while i < count do
        result(i) = keys(i).toInt
        i += 1
      result

    /** Can the unvisited regions still be toured from `head`?
      *
      * Consider the map of `head` plus the unvisited regions. A tour of it starting at `head` can
      * only exist if it is connected and its biconnected blocks form a single chain with `head`
      * in the first one: a tour that crosses a cut vertex can never come back. One run of
      * Tarjan's algorithm from `head` checks all of this. A block which does not contain its
      * parent's edge "separates"; the blocks form a chain exactly when `head` has one child and
      * no vertex has two child subtrees that each contain a separation.
      */
    private def feasible(head: Int): Boolean =
      val remaining = n - length
      if remaining == 0 then return true
      java.util.Arrays.fill(discovered, 0)
      discovered(head) = 1
      low(head) = 1
      parent(head) = -1
      nextEdge(head) = 0
      separates(head) = false
      stack(0) = head
      var top = 0
      var time = 1
      var headChildren = 0
      while top >= 0 do
        val v = stack(top)
        if nextEdge(v) < adjacent(v).length then
          val w = adjacent(v)(nextEdge(v))
          nextEdge(v) += 1
          if w != head && visited(w) then ()
          else if discovered(w) == 0 then
            if v == head then
              headChildren += 1
              if headChildren > 1 then return false
            time += 1
            discovered(w) = time
            low(w) = time
            parent(w) = v
            nextEdge(w) = 0
            separates(w) = false
            top += 1
            stack(top) = w
          else if w != parent(v) then low(v) = math.min(low(v), discovered(w))
        else
          top -= 1
          val p = parent(v)
          if p >= 0 then
            low(p) = math.min(low(p), low(v))
            if separates(v) || (p != head && low(v) >= discovered(p)) then
              if separates(p) then return false
              separates(p) = true
      time == remaining + 1
