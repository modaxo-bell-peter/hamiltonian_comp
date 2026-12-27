using System.Numerics;

namespace Tour;

/// <summary>Finds a path that starts at a given vertex and visits every vertex exactly once.</summary>
public static class RouteFinder
{
    /// <param name="neighbours">Symmetric adjacency lists.</param>
    /// <returns>The vertices in the order visited, or null if there is no such path.</returns>
    public static int[]? Find(int[][] neighbours, int start)
    {
        ArgumentOutOfRangeException.ThrowIfNegative(start);
        ArgumentOutOfRangeException.ThrowIfGreaterThanOrEqual(start, neighbours.Length);

        // A set of vertices is a bit mask. The JIT compiles a specialised copy of the search for
        // each value type, so maps of up to 64 regions run on plain machine words.
        return neighbours.Length switch
        {
            <= 64 => new Search<ulong>(neighbours).Run(start),
            <= 128 => new Search<UInt128>(neighbours).Run(start),
            _ => new Search<BigInteger>(neighbours).Run(start),
        };
    }

    private sealed class Search<TSet> where TSet : IBinaryInteger<TSet>
    {
        // Bounds the memory used to remember dead ends; the search stays correct beyond it.
        private const int MaxDeadEnds = 1 << 20;

        private readonly int _count;
        private readonly TSet[] _bit;
        private readonly TSet[] _adjacent;
        private readonly int[] _path;
        private readonly HashSet<(TSet Remaining, int At)> _deadEnds = [];

        // Scratch space for the depth-first walk in IsChain.
        private readonly int[] _order;
        private readonly int[] _low;
        private readonly int[] _stack;
        private readonly TSet[] _blocks;
        private int _time, _stackSize, _blockCount;
        private TSet _allowed = TSet.Zero, _seen = TSet.Zero, _cuts = TSet.Zero;

        public Search(int[][] neighbours)
        {
            _count = neighbours.Length;
            _bit = new TSet[_count];
            for (int i = 0; i < _count; i++) _bit[i] = TSet.One << i;
            _adjacent = new TSet[_count];
            for (int i = 0; i < _count; i++)
            {
                _adjacent[i] = TSet.Zero;
                foreach (int j in neighbours[i]) _adjacent[i] |= _bit[j];
            }
            _path = new int[_count];
            _order = new int[_count];
            _low = new int[_count];
            _stack = new int[_count];
            _blocks = new TSet[_count];
        }

        public int[]? Run(int start)
        {
            TSet remaining = TSet.Zero;
            for (int i = 0; i < _count; i++)
                if (i != start) remaining |= _bit[i];
            return Extend(start, remaining, 0) ? _path : null;
        }

        private bool Extend(int at, TSet remaining, int depth)
        {
            _path[depth] = at;
            if (TSet.IsZero(remaining)) return true;
            if (_deadEnds.Contains((remaining, at))) return false;

            if (IsChain(at, remaining) && TryMoves(at, remaining, depth)) return true;

            if (_deadEnds.Count < MaxDeadEnds) _deadEnds.Add((remaining, at));
            return false;
        }

        private bool TryMoves(int at, TSet remaining, int depth)
        {
            TSet moves = _adjacent[at] & remaining;
            int n = int.CreateTruncating(TSet.PopCount(moves));
            Span<(int Onward, int Vertex)> ordered = n <= 32 ? stackalloc (int, int)[n] : new (int, int)[n];
            for (int i = 0; i < n; i++, moves &= moves - TSet.One)
            {
                int v = Lowest(moves);
                ordered[i] = (int.CreateTruncating(TSet.PopCount(_adjacent[v] & remaining)), v);
            }
            ordered.Sort(); // Most constrained neighbour first.

            foreach (var (_, v) in ordered)
                if (Extend(v, remaining & ~_bit[v], depth + 1))
                    return true;
            return false;
        }

        private static int Lowest(TSet set) => int.CreateTruncating(TSet.TrailingZeroCount(set));

        /// <summary>
        /// A path from <paramref name="at"/> through all of <paramref name="remaining"/> can only
        /// exist if the biconnected blocks of that subgraph form a single chain with
        /// <paramref name="at"/> in an end block. This also rejects a disconnected subgraph and
        /// one with more than one dead end.
        /// </summary>
        private bool IsChain(int at, TSet remaining)
        {
            _allowed = remaining | _bit[at];
            _seen = TSet.Zero;
            _cuts = TSet.Zero;
            _time = _stackSize = _blockCount = 0;

            if (!Visit(at, isRoot: true) || _seen != _allowed) return false;

            for (int i = 0; i < _blockCount; i++)
            {
                int cuts = int.CreateTruncating(TSet.PopCount(_blocks[i] & _cuts));
                if (cuts > (TSet.IsZero(_blocks[i] & _bit[at]) ? 2 : 1)) return false;
            }
            return true;
        }

        // Tarjan's block-finding walk. Returns false as soon as a vertex splits the chain.
        private bool Visit(int v, bool isRoot)
        {
            _seen |= _bit[v];
            _order[v] = _low[v] = _time++;
            _stack[_stackSize++] = v;
            int children = 0, separated = 0;

            for (TSet rest = _adjacent[v] & _allowed; !TSet.IsZero(rest); rest &= rest - TSet.One)
            {
                int w = Lowest(rest);
                if (!TSet.IsZero(_seen & _bit[w]))
                {
                    _low[v] = Math.Min(_low[v], _order[w]);
                    continue;
                }

                // The path leaves its first vertex once, so that vertex must not separate others.
                if (isRoot && ++children > 1) return false;
                if (!Visit(w, isRoot: false)) return false;
                _low[v] = Math.Min(_low[v], _low[w]);
                if (_low[w] < _order[v]) continue;

                // The subtree at w, plus v, is a block.
                TSet block = _bit[v];
                int popped;
                do
                {
                    popped = _stack[--_stackSize];
                    block |= _bit[popped];
                } while (popped != w);
                _blocks[_blockCount++] = block;

                if (!isRoot)
                {
                    if (++separated > 1) return false;
                    _cuts |= _bit[v];
                }
            }
            return true;
        }
    }
}
