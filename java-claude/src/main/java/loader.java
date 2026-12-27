import com.fasterxml.jackson.core.StreamReadFeature;
import com.fasterxml.jackson.databind.DeserializationFeature;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.json.JsonMapper;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;

/** Reads and validates the map file. */
final class Loader {
    private static final JsonMapper JSON = JsonMapper.builder()
            .enable(StreamReadFeature.STRICT_DUPLICATE_DETECTION)
            .enable(DeserializationFeature.FAIL_ON_TRAILING_TOKENS)
            .build();

    private Loader() {}

    /** Returns each region code with the codes it borders, in file order. */
    static Map<String, List<String>> load(Path file) throws IOException {
        return parse(Files.readString(file));
    }

    /** @throws IllegalArgumentException if the document is not a valid map */
    static Map<String, List<String>> parse(String text) throws IOException {
        JsonNode states = JSON.readTree(text).path("states");
        require(states.isObject() && !states.isEmpty(), "\"states\" must be a non-empty object");

        var map = new LinkedHashMap<String, List<String>>();
        for (var entry : states.properties()) {
            String code = entry.getKey();
            JsonNode region = entry.getValue();
            require(region.path("name").isTextual(), code + ": \"name\" must be a string");
            JsonNode borders = region.path("borders");
            require(borders.isArray(), code + ": \"borders\" must be an array");

            var neighbours = new LinkedHashSet<String>();
            for (JsonNode border : borders) {
                require(border.isTextual(), code + ": border codes must be strings");
                String other = border.textValue();
                require(!other.equals(code), code + ": borders itself");
                require(states.has(other), code + ": unknown border " + other);
                require(neighbours.add(other), code + ": repeated border " + other);
            }
            map.put(code, List.copyOf(new ArrayList<>(neighbours)));
        }

        map.forEach((code, neighbours) -> neighbours.forEach(other ->
                require(map.get(other).contains(code),
                        "border " + code + "-" + other + " is not mutual")));
        return Collections.unmodifiableMap(map);
    }

    private static void require(boolean condition, String message) {
        if (!condition) {
            throw new IllegalArgumentException(message);
        }
    }
}
