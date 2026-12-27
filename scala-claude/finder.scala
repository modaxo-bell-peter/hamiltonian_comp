/** Finding a route that visits every region exactly once (a Hamiltonian path from a given start).
  *
  * A depth-first search that
  *   - tries the neighbour with the fewest onward moves first (Warnsdorff's rule);
  *   - abandons a partial route as soon as what is left provably cannot be walked (`Search.viable`);
  *   - remembers the dead ends it has already explored.
  * It is exhaustive, so `None` means that there really is no route.
  *
  * The public interface is immutable; the search itself uses arrays, which the JIT compiles well.
  */
package tour

import java.util.BitSet
import scala.collection.mutable

object Finder:
  def findRoute(map: RegionMap, start: String): Option[Vector[String]] =
    val codes = map.codes
    val index = codes.zipWithIndex.toMap
    require(index.contains(start), s"start region $start is not in the map")
    val adjacent = codes.map(code => map.borders(code).map(index).toArray).toArray
    Search(adjacent).from(index(start)).map(_.map(codes))

  /** Bounds the memory spent on remembering dead ends. */
  private val MaxRemembered = 1_000_000

  private final class Search(adjacent: Array[Array[Int]]):
    private val size = adjacent.length
    private val visited = BitSet(size)
    private val path = new Array[Int](size)
    private val deadEnds = mutable.HashSet.empty[(BitSet, Int)]

    // Work space for `viable`, allocated once and reused for every call.
    private val order = new Array[Int](size) // order of discovery, 0 if not reached
    private val low = new Array[Int](size)
    private val colour = new Array[Int](size)
    private val stack = new Array[Int](size)
    private val isCut = new Array[Boolean](size)

    def from(start: Int): Option[Vector[Int]] =
      visited.set(start)
      path(0) = start
      Option.when(viable(start, size - 1) && extend(start, 1))(path.toVector)

    private def extend(current: Int, length: Int): Boolean =
      length == size || {
        val key = (visited.clone().asInstanceOf[BitSet], current)
        !deadEnds.contains(key) && {
          val found = candidates(current).exists { next =>
            visited.set(next)
            path(length) = next
            val ok = viable(next, size - length - 1) && extend(next, length + 1)
            if !ok then visited.clear(next)
            ok
          }
          if !found && deadEnds.size < MaxRemembered then deadEnds += key
          found
        }
      }

    private def candidates(current: Int): Array[Int] =
      adjacent(current).filterNot(visited.get).sortBy(n => adjacent(n).count(m => !visited.get(m)))

    /** Could a route starting at `current` still cover all `remaining` unvisited regions?
      * These conditions are necessary, not sufficient. Consider the graph of `current` and the
      * unvisited regions, split into biconnected blocks. A route through it from `current` needs:
      *   - the graph to be connected;
      *   - the blocks to form a single chain with `current` in an end block, since a route that
      *     leaves a block through a cut region can never come back;
      *   - if the graph is two-colourable, colours that can alternate along the route.
      * One pass of Tarjan's algorithm checks all three.
      */
    private def viable(current: Int, remaining: Int): Boolean =
      java.util.Arrays.fill(order, 0)
      java.util.Arrays.fill(isCut, false)
      var reached = 0
      var depth = 0 // height of `stack`
      var chain = true
      var twoColourable = true
      var balance = 0 // regions coloured unlike `current`, minus those coloured like it

      def explore(v: Int, parent: Int): Unit =
        reached += 1
        order(v) = reached
        low(v) = reached
        stack(depth) = v
        depth += 1
        var blocksBelow = 0
        val next = adjacent(v)
        var i = 0
        while chain && i < next.length do
          val w = next(i)
          if w == current || !visited.get(w) then
            if order(w) == 0 then
              colour(w) = 1 - colour(v)
              balance += (if colour(w) == 1 then 1 else -1)
              explore(w, v)
              low(v) = low(v) min low(w)
              if low(w) >= order(v) then // v and everything stacked from w upwards form a block
                blocksBelow += 1
                var cuts = 0
                var popped = -1
                while popped != w do
                  depth -= 1
                  popped = stack(depth)
                  if isCut(popped) then cuts += 1
                // v separates this block from its parent's; the start must not separate anything.
                if v != current then isCut(v) = true
                if cuts > 1 || blocksBelow > 1 then chain = false
            else
              if colour(w) == colour(v) then twoColourable = false
              if w != parent then low(v) = low(v) min order(w)
          i += 1

      colour(current) = 0
      explore(current, -1)
      chain && reached == remaining + 1 && (!twoColourable || balance == 0 || balance == 1)
