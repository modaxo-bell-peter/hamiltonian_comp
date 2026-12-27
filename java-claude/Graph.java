import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** An undirected graph of regions. Vertices are indices into {@code codes}. */
record Graph(List<String> codes, int[][] adj) {

    int size() {
        return codes.size();
    }

    /** Index of a region code, or -1 if the region is not part of this graph. */
    int indexOf(String code) {
        return codes.indexOf(code);
    }

    /** The graph made of only the given regions and the borders between them. */
    Graph restrict(List<String> wanted) {
        Map<Integer, Integer> newIndex = new HashMap<>();
        List<String> kept = new ArrayList<>();
        for (String code : wanted) {
            int old = indexOf(code);
            if (old < 0) {
                throw new IllegalArgumentException("unknown region: " + code);
            }
            if (newIndex.putIfAbsent(old, kept.size()) != null) {
                throw new IllegalArgumentException("region listed twice: " + code);
            }
            kept.add(code);
        }
        int[][] result = new int[kept.size()][];
        newIndex.forEach((old, now) -> {
            List<Integer> neighbours = new ArrayList<>();
            for (int neighbour : adj[old]) {
                Integer mapped = newIndex.get(neighbour);
                if (mapped != null) {
                    neighbours.add(mapped);
                }
            }
            result[now] = neighbours.stream().mapToInt(Integer::intValue).toArray();
        });
        return new Graph(List.copyOf(kept), result);
    }
}
