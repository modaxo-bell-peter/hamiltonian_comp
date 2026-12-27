import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

import java.io.IOException;
import java.nio.file.Path;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

class LoaderTest {
    @Test
    void readsTheSuppliedMap() throws IOException {
        var borders = Loader.load(Path.of("states.json"));
        assertEquals(49, borders.size());
        assertEquals(java.util.List.of("md", "va"), borders.get("wdc"));
    }

    @ParameterizedTest
    @ValueSource(strings = {
        "",
        "{}",
        "{\"states\": {}}",
        "{\"states\": []}",
        "{\"states\": {\"a\": {\"borders\": []}}}",
        "{\"states\": {\"a\": {\"name\": \"A\"}}}",
        "{\"states\": {\"a\": {\"name\": \"A\", \"borders\": [1]}}}",
        "{\"states\": {\"a\": {\"name\": \"A\", \"borders\": [\"a\"]}}}",
        "{\"states\": {\"a\": {\"name\": \"A\", \"borders\": [\"z\"]}}}",
        "{\"states\": {\"a\": {\"name\": \"A\", \"borders\": [\"b\"]},"
                + "\"b\": {\"name\": \"B\", \"borders\": []}}}",
        "{\"states\": {\"a\": {\"name\": \"A\", \"borders\": [\"b\", \"b\"]},"
                + "\"b\": {\"name\": \"B\", \"borders\": [\"a\"]}}}",
    })
    void rejectsInvalidMaps(String text) {
        assertThrows(IllegalArgumentException.class, () -> Loader.parse(text));
    }

    @ParameterizedTest
    @ValueSource(strings = {
        "{\"states\": ",
        "{\"states\": {\"a\": {\"name\": \"A\", \"borders\": []}}} extra",
        "{\"states\": {\"a\": {\"name\": \"A\", \"borders\": []},"
                + "\"a\": {\"name\": \"A\", \"borders\": []}}}",
    })
    void rejectsMalformedJson(String text) {
        assertThrows(IOException.class, () -> Loader.parse(text));
    }
}
