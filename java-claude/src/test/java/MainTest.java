import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.PrintStream;
import java.nio.file.Files;
import java.nio.file.Path;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

class MainTest {
    private record Result(int status, String out, String err) {}

    private static Result run(String... args) {
        var out = new ByteArrayOutputStream();
        var err = new ByteArrayOutputStream();
        int status = Main.run(args, new PrintStream(out), new PrintStream(err));
        return new Result(status, out.toString(), err.toString());
    }

    @Test
    void printsTheRouteThenTheMedianTime() {
        var result = run("--threads", "3");
        assertEquals(0, result.status());
        var lines = result.out().lines().toList();
        assertEquals(2, lines.size());
        assertTrue(lines.get(0).matches("wdc(->[a-z]+){48}"), lines.get(0));
        assertTrue(lines.get(1).matches("Median time: \\d+\\.\\d{2} ms"), lines.get(1));
    }

    @Test
    void acceptsAStartAndRegions() {
        var result = run("--start", "me", "--regions", "me,nh");
        assertEquals("me->nh", result.out().lines().findFirst().orElseThrow());
    }

    @Test
    void reportsThatNoRouteExists() {
        var result = run("--start", "ny");
        assertEquals("No route exists", result.out().lines().findFirst().orElseThrow());
    }

    @Test
    void readsTheMapAtRunTime(@TempDir Path dir) throws IOException {
        var file = Files.writeString(dir.resolve("map.json"), """
                {"states": {"x": {"name": "X", "borders": ["y"]},
                            "y": {"name": "Y", "borders": ["x"]}}}""");
        var result = run("--file", file.toString(), "--start", "y");
        assertEquals("y->x", result.out().lines().findFirst().orElseThrow());
    }

    @ParameterizedTest
    @ValueSource(strings = {"--threads", "--threads 0", "--threads two", "--colour red",
        "--start zz", "--file no-such-file"})
    void rejectsBadArguments(String line) {
        var result = run(line.split(" "));
        assertEquals(1, result.status());
        assertEquals("", result.out());
        assertTrue(result.err().startsWith("error: "), result.err());
    }

    @Test
    void takesTheMedianOfAnEvenNumberOfTimes() {
        assertEquals(2.5, Main.median(new long[] {4, 1, 3, 2}));
    }
}
