using System.Numerics;

namespace Tour;

/// <summary>Finds a Hamiltonian path from a given region.</summary>
public static class Solver
{
    /// <returns>The regions in the order visited, or null if there is no route.</returns>
    public static int[]? FindRoute(RegionMap map, int start, int threads = 1)
    {
        ArgumentOutOfRangeException.ThrowIfLessThan(threads, 1);
        ArgumentOutOfRangeException.ThrowIfNegative(start);
        ArgumentOutOfRangeException.ThrowIfGreaterThanOrEqual(start, map.Count);

        // A set of regions is a bit mask. The JIT compiles a separate, specialised
        // copy of the search for each of these value types.
        return map.Count switch
        {
            <= 64 => new Search<ulong>(map).Run(start, threads),
            <= 128 => new Search<UInt128>(map).Run(start, threads),
            _ => new Search<BigInteger>(map).Run(start, threads),
        };
    }
}

internal sealed class Search<TMask> where TMask : IBinaryInteger<TMask>
{
    private const int TasksPerThread = 32;

    private readonly int _count;
    private readonly TMask[] _borders;
    private volatile bool _stop;

    public Search(RegionMap map)
    {
        _count = map.Count;
        _borders = new TMask[_count];
        for (int i = 0; i < _count; i++)
        {
            _borders[i] = TMask.Zero;
            foreach (int j in map.Borders[i]) _borders[i] |= Bit(j);
        }
    }

    private static TMask Bit(int i) => TMask.One << i;

    private static int Lowest(TMask mask) => int.CreateTruncating(TMask.TrailingZeroCount(mask));

    public int[]? Run(int start, int threads)
    {
        TMask unvisited = TMask.Zero;
        for (int i = 0; i < _count; i++)
            if (i != start) unvisited |= Bit(i);

        var worker = new Worker(this);
        worker.Path[0] = start;
        if (!worker.CanFinish(start, unvisited)) return null;
        if (threads == 1) return worker.Extend(1, unvisited) ? worker.Path : null;
        return RunParallel(start, unvisited, threads);
    }

    private int[]? RunParallel(int start, TMask unvisited, int threads)
    {
        // Grow the search tree breadth first until there is plenty of independent work.
        var tasks = new List<(int[] Prefix, TMask Unvisited)> { ([start], unvisited) };
        var scout = new Worker(this);
        Span<int> moves = new int[_count];
        for (int length = 1; length < _count && tasks.Count > 0 && tasks.Count < threads * TasksPerThread; length++)
        {
            var next = new List<(int[], TMask)>();
            foreach (var (prefix, open) in tasks)
            {
                int found = scout.Moves(prefix[^1], open, moves);
                for (int k = 0; k < found; k++)
                {
                    TMask rest = open & ~Bit(moves[k]);
                    if (scout.CanFinish(moves[k], rest)) next.Add(([.. prefix, moves[k]], rest));
                }
            }
            tasks = next;
        }

        int[]? answer = null;
        int taken = -1;

        // One loop body per thread, each taking tasks until none are left. The pool's
        // threads already exist, which matters when a whole search takes microseconds.
        var options = new ParallelOptions { MaxDegreeOfParallelism = threads };
        Parallel.For(0, Math.Min(threads, tasks.Count), options, _ =>
        {
            var worker = new Worker(this);
            int i;
            while (!_stop && (i = Interlocked.Increment(ref taken)) < tasks.Count)
            {
                var (prefix, open) = tasks[i];
                prefix.CopyTo(worker.Path, 0);
                if (worker.Extend(prefix.Length, open))
                {
                    Interlocked.CompareExchange(ref answer, worker.Path, null);
                    _stop = true;
                }
            }
        });
        return answer;
    }

    /// <summary>The mutable state of one depth-first search.</summary>
    private sealed class Worker(Search<TMask> search)
    {
        public readonly int[] Path = new int[search._count];

        private readonly int[] _order = new int[search._count];
        private readonly int[] _low = new int[search._count];
        private TMask _open = TMask.Zero;
        private TMask _seen = TMask.Zero;
        private int _clock;
        private int _blocks;
        private int _ends;

        /// <summary>Completes a path whose first <paramref name="length"/> entries are set.</summary>
        public bool Extend(int length, TMask unvisited)
        {
            if (length == search._count) return true;
            if (search._stop) return false;

            Span<int> moves = stackalloc int[int.CreateTruncating(TMask.PopCount(search._borders[Path[length - 1]] & unvisited))];
            int found = Moves(Path[length - 1], unvisited, moves);
            for (int k = 0; k < found; k++)
            {
                int next = moves[k];
                TMask rest = unvisited & ~Bit(next);
                if (!CanFinish(next, rest)) continue;
                Path[length] = next;
                if (Extend(length + 1, rest)) return true;
            }
            return false;
        }

        /// <summary>
        /// The unvisited neighbours, those with the fewest ways onward first
        /// (Warnsdorff's rule).
        /// </summary>
        public int Moves(int from, TMask unvisited, Span<int> moves)
        {
            Span<int> onward = stackalloc int[moves.Length];
            int found = 0;
            for (TMask left = search._borders[from] & unvisited; left != TMask.Zero; left &= left - TMask.One)
            {
                int next = Lowest(left);
                int ways = int.CreateTruncating(TMask.PopCount(search._borders[next] & unvisited));
                int at = found++;
                for (; at > 0 && onward[at - 1] > ways; at--)
                {
                    onward[at] = onward[at - 1];
                    moves[at] = moves[at - 1];
                }
                onward[at] = ways;
                moves[at] = next;
            }
            return found;
        }

        /// <summary>
        /// Necessary condition for a path from <paramref name="current"/> through all of
        /// <paramref name="unvisited"/>: the remaining graph is connected, and its blocks
        /// (biconnected components) form a single chain with <paramref name="current"/> at
        /// one end. A path cannot return through a cut vertex, so a second dead-end
        /// block can never be covered.
        /// </summary>
        public bool CanFinish(int current, TMask unvisited)
        {
            if (unvisited == TMask.Zero) return true;
            _open = unvisited | Bit(current);
            _seen = TMask.Zero;
            _clock = _blocks = _ends = 0;
            return Visit(current) && _seen == _open;
        }

        // Tarjan's articulation point search. A block closes below `v` when a child's
        // subtree cannot reach above `v`; it is an end of the chain if no other block
        // closed inside that subtree. Two ends (not counting `current`) is one too many.
        private bool Visit(int v)
        {
            _seen |= Bit(v);
            _order[v] = _low[v] = _clock++;
            for (TMask left = search._borders[v] & _open; left != TMask.Zero; left &= left - TMask.One)
            {
                int next = Lowest(left);
                if ((_seen & Bit(next)) != TMask.Zero)
                {
                    _low[v] = Math.Min(_low[v], _order[next]);
                    continue;
                }
                int blocksBefore = _blocks;
                if (!Visit(next)) return false;
                _low[v] = Math.Min(_low[v], _low[next]);
                if (_low[next] >= _order[v])
                {
                    if (_blocks == blocksBefore && ++_ends > 1) return false;
                    _blocks++;
                }
            }
            return true;
        }
    }
}
