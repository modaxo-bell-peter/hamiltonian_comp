import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.io.IOException;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Random;
import java.util.Set;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.Timeout;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

@Timeout(60)
class RouteFinderTest {
    private static Map<String, List<String>> usa;

    @BeforeAll
    static void load() throws IOException {
        usa = Loader.load(Path.of("states.json"));
    }

    @ParameterizedTest
    @ValueSource(ints = {1, 2, 8})
    void findsTheTourFromWashingtonDc(int threads) {
        try (var finder = new RouteFinder(threads)) {
            var route = finder.find(usa, "wdc", usa.keySet()).orElseThrow();
            assertValid(usa, "wdc", usa.keySet(), route);
        }
    }

    @ParameterizedTest
    @ValueSource(ints = {1, 4})
    void answersForEveryStartRegion(int threads) {
        // New England hangs off New York, so a route starting at one of these cannot
        // cover both sides; Georgia is the only way into Florida and South Carolina.
        var impossible = Set.of("ny", "nh", "vt", "ma", "ct", "ri", "ga");
        try (var finder = new RouteFinder(threads)) {
            for (String start : usa.keySet()) {
                var route = finder.find(usa, start, usa.keySet());
                assertEquals(!impossible.contains(start), route.isPresent(), start);
                route.ifPresent(r -> assertValid(usa, start, usa.keySet(), r));
            }
        }
    }

    @Test
    void visitsOnlyTheRegionsOfInterest() {
        var west = List.of("wa", "or", "ca", "nv", "id");
        try (var finder = new RouteFinder(1)) {
            assertValid(usa, "wa", west, finder.find(usa, "wa", west).orElseThrow());
            assertEquals(Optional.of(List.of("me")), finder.find(usa, "me", List.of("me")));
            assertEquals(Optional.empty(), finder.find(usa, "wa", List.of("wa", "me")));
        }
    }

    @Test
    void rejectsBadRequests() {
        try (var finder = new RouteFinder(1)) {
            assertThrows(IllegalArgumentException.class,
                    () -> finder.find(usa, "xx", usa.keySet()));
            assertThrows(IllegalArgumentException.class,
                    () -> finder.find(usa, "wdc", List.of("md", "va")));
            assertThrows(IllegalArgumentException.class,
                    () -> finder.find(usa, "md", List.of("md", "xx")));
        }
        assertThrows(IllegalArgumentException.class, () -> new RouteFinder(0));
    }

    /** Compares the pruned search with exhaustive search on small random maps. */
    @ParameterizedTest
    @ValueSource(ints = {1, 4})
    void agreesWithBruteForce(int threads) {
        var random = new Random(1);
        try (var finder = new RouteFinder(threads)) {
            for (int trial = 0; trial < 3000; trial++) {
                var map = randomMap(random, 1 + random.nextInt(threads == 1 ? 9 : 15),
                        0.15 + 0.35 * random.nextDouble());
                boolean expected = bruteForce(map, "0", new HashSet<>(Set.of("0")));
                var route = finder.find(map, "0", map.keySet());
                assertEquals(expected, route.isPresent(), map.toString());
                route.ifPresent(r -> assertValid(map, "0", map.keySet(), r));
            }
        }
    }

    private static Map<String, List<String>> randomMap(Random random, int size, double density) {
        var map = new LinkedHashMap<String, List<String>>();
        for (int i = 0; i < size; i++) {
            map.put(Integer.toString(i), new ArrayList<>());
        }
        for (int i = 0; i < size; i++) {
            for (int j = i + 1; j < size; j++) {
                if (random.nextDouble() < density) {
                    map.get(Integer.toString(i)).add(Integer.toString(j));
                    map.get(Integer.toString(j)).add(Integer.toString(i));
                }
            }
        }
        return map;
    }

    private static boolean bruteForce(Map<String, List<String>> map, String here, Set<String> seen) {
        if (seen.size() == map.size()) {
            return true;
        }
        for (String next : map.get(here)) {
            if (seen.add(next)) {
                boolean done = bruteForce(map, next, seen);
                seen.remove(next);
                if (done) {
                    return true;
                }
            }
        }
        return false;
    }

    private static void assertValid(Map<String, List<String>> borders, String start,
                                    java.util.Collection<String> regions, List<String> route) {
        assertEquals(start, route.getFirst());
        assertEquals(regions.size(), route.size());
        assertEquals(new HashSet<>(regions), new HashSet<>(route));
        for (int i = 1; i < route.size(); i++) {
            assertTrue(borders.get(route.get(i - 1)).contains(route.get(i)),
                    route.get(i - 1) + " does not border " + route.get(i));
        }
    }
}
